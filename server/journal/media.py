import asyncio
import logging
import re
import time
from collections.abc import AsyncIterator, Mapping
from typing import Literal
from uuid import uuid4

import asyncpg
import cloudinary.uploader
import httpx
from cloudinary.utils import api_sign_request, cloudinary_url
from fastapi import HTTPException

from config import settings
from models import SignUploadResponse

logger = logging.getLogger(__name__)

FOLDER = "twofold"
PURGE_INTERVAL = 60

Variant = Literal["original", "preview", "audio"]

_REF = re.compile(rf"{FOLDER}/(\d+)/[0-9a-f]{{32}}")
# Files from before uploads were private.
_PUBLIC_URL = re.compile(
    r"https://res\.cloudinary\.com/([^/]+)/(image|video)/upload/(?:v\d+/)?(.+)\.\w+"
)
_FORMATS = {"image": "jpg,png,webp,gif,heic,heif,avif", "audio": "m4a,mp4,aac,webm,ogg,mp3,wav"}
_VARIANTS = {
    "original": {"format": "jpg", "width": 2048, "crop": "limit", "quality": "auto"},
    "preview": {"format": "jpg", "width": 640, "crop": "limit", "quality": "auto:low"},
    # Browsers may record WebM, which some Apple devices cannot play.
    "audio": {"format": "m4a", "resource_type": "video"},
}

client = httpx.AsyncClient(timeout=30)


def belongs_to(ref: str, couple_id: int) -> bool:
    match = _REF.fullmatch(ref)
    return match is not None and int(match[1]) == couple_id


async def can_be_taken(db: asyncpg.Connection, couple_id: int, refs: list[str]) -> bool:
    """Whether these are the couple's own photos, and not part of a message or profile.

    What they are taken for deletes them in the end.
    """
    return all(belongs_to(ref, couple_id) for ref in refs) and not await db.fetchval(
        "SELECT EXISTS (SELECT 1 FROM journal_entries "
        "WHERE couple_id = $1 AND image_urls && $2::text[]) "
        "OR EXISTS (SELECT 1 FROM couple_members WHERE couple_id = $1 AND photo_ref = ANY($2))",
        couple_id,
        refs,
    )


def _credentials() -> dict[str, str]:
    return {
        "cloud_name": settings.cloudinary_cloud_name,
        "api_key": settings.cloudinary_api_key,
        "api_secret": settings.cloudinary_api_secret,
    }


def _require_setup() -> None:
    if not settings.media_enabled:
        raise HTTPException(
            status_code=501, detail="Photos and voice notes are not set up on this server"
        )


def sign_upload(couple_id: int, kind: Literal["image", "audio"]) -> SignUploadResponse:
    """Lets the app upload one file straight to Cloudinary, readable only with our key."""
    _require_setup()
    ref = f"{FOLDER}/{couple_id}/{uuid4().hex}"
    fields = {
        "allowed_formats": _FORMATS[kind],
        "public_id": ref,
        "timestamp": str(int(time.time())),
        "type": "authenticated",
    }
    fields["signature"] = api_sign_request(fields, settings.cloudinary_api_secret)
    fields["api_key"] = settings.cloudinary_api_key
    resource = "image" if kind == "image" else "video"
    return SignUploadResponse(
        url=f"https://api.cloudinary.com/v1_1/{settings.cloudinary_cloud_name}/{resource}/upload",
        fields=fields,
        ref=ref,
    )


async def open_file(ref: str, variant: Variant) -> tuple[AsyncIterator[bytes], str]:
    """Fetched by the server, so the address that opens the file never leaves it."""
    _require_setup()
    if not _REF.fullmatch(ref):
        raise HTTPException(status_code=404, detail="File not found")
    url, _ = cloudinary_url(
        ref, type="authenticated", sign_url=True, secure=True, **_VARIANTS[variant], **_credentials()
    )
    try:
        response = await client.send(client.build_request("GET", url), stream=True)
    except httpx.HTTPError as e:
        logger.warning("Could not reach Cloudinary: %s", type(e).__name__)
        raise HTTPException(status_code=502, detail="The file could not be loaded")
    if response.status_code != 200:
        await response.aclose()
        if response.status_code == 404:
            raise HTTPException(status_code=404, detail="File not found")
        logger.warning("Cloudinary refused a file (status %s)", response.status_code)
        raise HTTPException(status_code=502, detail="The file could not be loaded")

    async def content() -> AsyncIterator[bytes]:
        try:
            async for chunk in response.aiter_bytes():
                yield chunk
        finally:
            await response.aclose()

    return content(), response.headers.get("content-type", "application/octet-stream")


def _destroy(ref: str, resource_type: str) -> None:
    public_id, delivery = ref, "authenticated"
    if not _REF.fullmatch(ref):
        match = _PUBLIC_URL.fullmatch(ref)
        if not match or match[1] != settings.cloudinary_cloud_name:
            return
        resource_type, public_id, delivery = match[2], match[3], "upload"
    result = cloudinary.uploader.destroy(
        public_id, resource_type=resource_type, type=delivery, invalidate=True, **_credentials()
    )
    if result.get("result") not in ("ok", "not found"):
        raise RuntimeError(f"Cloudinary answered {result.get('result')}")


async def purge_deleted(pool: asyncpg.Pool) -> None:
    """Removes the files of deleted entries. Whatever fails is tried again next time."""
    rows = await pool.fetch(
        "SELECT id, voice_url, image_urls FROM journal_entries WHERE deleted_at IS NOT NULL "
        "AND (voice_url IS NOT NULL OR image_urls IS NOT NULL) ORDER BY deleted_at LIMIT 50"
    )
    for row in rows:
        if await _delete_files(row):
            await pool.execute(
                "UPDATE journal_entries SET voice_url = NULL, image_urls = NULL WHERE id = $1",
                row["id"],
            )


async def delete_files_of(entries: list[asyncpg.Record]) -> None:
    """For a couple that is deleted, entries and all."""
    if settings.media_enabled:
        for entry in entries:
            await _delete_files(entry)


async def delete_photos(refs: list[str]) -> bool:
    return not settings.media_enabled or await _delete_files(
        {"id": "of notes", "image_urls": refs, "voice_url": None}
    )


async def _delete_files(entry: Mapping) -> bool:
    files = [(ref, "image") for ref in entry["image_urls"] or []]
    if entry["voice_url"]:
        files.append((entry["voice_url"], "video"))
    all_gone = True
    for ref, kind in files:
        try:
            await asyncio.to_thread(_destroy, ref, kind)
        except Exception as e:
            logger.warning("Could not delete files %s: %s", entry["id"], type(e).__name__)
            all_gone = False
    return all_gone


async def run_purge(pool: asyncpg.Pool) -> None:
    while True:
        try:
            await purge_deleted(pool)
        except Exception:
            logger.exception("Removing deleted files failed")
        await asyncio.sleep(PURGE_INTERVAL)
