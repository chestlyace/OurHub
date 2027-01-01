from urllib.parse import unquote

import cloudinary.uploader
import httpx
import pytest
from cloudinary.utils import api_sign_request

import database
from config import settings
from journal import media
from tests.test_chat import _couple, _send

OLD_PHOTO = "https://res.cloudinary.com/demo/image/upload/v1700000000/folder/old.jpg"


@pytest.fixture
def cloudinary_set_up(monkeypatch):
    monkeypatch.setattr(settings, "cloudinary_cloud_name", "demo")
    monkeypatch.setattr(settings, "cloudinary_api_key", "key")
    monkeypatch.setattr(settings, "cloudinary_api_secret", "secret")


@pytest.fixture
def upstream(monkeypatch, cloudinary_set_up):
    """Stands in for Cloudinary. Requested addresses are recorded."""
    requests = []

    def answer(request):
        requests.append(unquote(str(request.url)))
        if "missing" in requests[-1] or "f" * 32 in requests[-1]:
            return httpx.Response(404)
        return httpx.Response(200, content=b"bytes", headers={"content-type": "image/jpeg"})

    monkeypatch.setattr(media, "client", httpx.AsyncClient(transport=httpx.MockTransport(answer)))
    return requests


async def _sign(client, headers, kind="image"):
    return await client.post("/journal/media/sign", json={"kind": kind}, headers=headers)


async def test_uploads_are_signed_private_and_named_by_the_server(client, cloudinary_set_up):
    alice, _ = await _couple(client)
    signed = (await _sign(client, alice, "audio")).json()
    fields = signed["fields"]
    assert signed["url"] == "https://api.cloudinary.com/v1_1/demo/video/upload"
    assert fields["type"] == "authenticated"
    assert fields["public_id"] == signed["ref"]
    signature = fields.pop("signature")
    assert fields.pop("api_key") == "key"
    assert signature == api_sign_request(fields, "secret")
    assert "secret" not in str(signed)


async def test_signing_without_cloudinary_says_so(client, monkeypatch):
    monkeypatch.setattr(settings, "cloudinary_api_secret", "")
    alice, _ = await _couple(client)
    assert (await _sign(client, alice)).status_code == 501


async def test_only_the_couple_can_open_a_file(client, upstream):
    alice, bob = await _couple(client)
    carol, _ = await _couple(client, "carol", "dan")
    ref = (await _sign(client, alice)).json()["ref"]
    assert (await _send(client, alice, "", image_urls=[ref]))["image_urls"] == [ref]
    url = f"/journal/media/{ref.removeprefix('twofold/')}"
    seen = await client.get(url, headers=bob)
    assert seen.content == b"bytes" and seen.headers["cache-control"].startswith("private")
    assert (await client.get(url, headers=carol)).status_code == 404
    assert (await client.get(url)).status_code == 401
    assert len(upstream) == 1
    assert "/image/authenticated/s--" in upstream[0]

    theirs = {"text": "", "image_urls": [ref]}
    assert (await client.post("/journal/entries", json=theirs, headers=carol)).status_code == 422


async def test_variants_and_missing_files(client, upstream):
    alice, _ = await _couple(client)
    ref = (await _sign(client, alice)).json()["ref"]
    url = f"/journal/media/{ref.removeprefix('twofold/')}"
    await client.get(url, params={"variant": "preview"}, headers=alice)
    await client.get(url, params={"variant": "audio"}, headers=alice)
    assert "w_640" in upstream[0]
    assert "/video/authenticated/" in upstream[1] and upstream[1].endswith(".m4a")
    couple = ref.split("/")[1]
    for name in ("f" * 32, "..%2F1", "x"):
        resp = await client.get(f"/journal/media/{couple}/{name}", headers=alice)
        assert resp.status_code == 404


async def test_deleting_a_message_deletes_its_files(client, db, monkeypatch, cloudinary_set_up):
    alice, _ = await _couple(client)
    ref = (await _sign(client, alice)).json()["ref"]
    voice = (await _sign(client, alice, "audio")).json()["ref"]
    entry = await _send(client, alice, "", image_urls=[ref], voice_url=voice)
    kept = await _send(client, alice, "", image_urls=[(await _sign(client, alice)).json()["ref"]])
    await db.execute(
        "UPDATE journal_entries SET image_urls = image_urls || $2::text WHERE id = $1",
        entry["id"], OLD_PHOTO,
    )
    destroyed, failing = [], True

    def destroy(public_id, **options):
        if failing:
            raise ConnectionError
        destroyed.append((public_id, options["resource_type"], options["type"]))
        return {"result": "ok"}

    monkeypatch.setattr(cloudinary.uploader, "destroy", destroy)
    await client.delete(f"/journal/entries/{entry['id']}", headers=alice)
    await media.purge_deleted(database.pool)
    failing = False
    await media.purge_deleted(database.pool)
    await media.purge_deleted(database.pool)
    assert destroyed == [
        (ref, "image", "authenticated"),
        ("folder/old", "image", "upload"),
        (voice, "video", "authenticated"),
    ]
    assert (await client.get(f"/journal/entries/{kept['id']}", headers=alice)).json()["image_urls"]


async def test_the_last_to_leave_takes_the_files_along(client, monkeypatch, cloudinary_set_up):
    alice, bob = await _couple(client)
    ref = (await _sign(client, alice)).json()["ref"]
    await _send(client, alice, "", image_urls=[ref])
    destroyed = []

    def destroy(public_id, **_):
        destroyed.append(public_id)
        return {"result": "ok"}

    monkeypatch.setattr(cloudinary.uploader, "destroy", destroy)
    await client.delete("/couples/me", headers=alice)
    assert destroyed == []
    await client.delete("/couples/me", headers=bob)
    assert destroyed == [ref]
