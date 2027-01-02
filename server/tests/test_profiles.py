import pytest

from journal import media
from tests.people import alone, couple, join


@pytest.fixture
def deleted(monkeypatch):
    refs = []

    async def delete(photos):
        refs.extend(photos)
        return True

    monkeypatch.setattr(media, "delete_photos", delete)
    return refs


async def _me(client, headers):
    return (await client.get("/couples/me", headers=headers)).json()


async def _ref(client, headers, n):
    return f"twofold/{(await _me(client, headers))['couple']['id']}/{n:032x}"


async def _save(client, headers, **body):
    return await client.patch(
        "/couples/me/profile", json={"name": "Alice", **body}, headers=headers
    )


async def test_both_see_the_photo_and_what_was_written(client):
    alice, ben = await couple(client)
    ref = await _ref(client, alice, 1)
    resp = await _save(client, alice, photo_ref=ref, about="  Coffee first.\n")
    assert resp.status_code == 200
    assert (resp.json()["user"]["photo_ref"], resp.json()["user"]["about"]) == (
        ref,
        "Coffee first.",
    )
    partner = (await _me(client, ben))["partner"]
    assert (partner["photo_ref"], partner["about"]) == (ref, "Coffee first.")
    assert (await _me(client, ben))["user"]["photo_ref"] is None


async def test_older_apps_do_not_erase_them(client, deleted):
    alice, _ = await couple(client)
    ref = await _ref(client, alice, 1)
    await _save(client, alice, photo_ref=ref, about="Hi")
    user = (await _save(client, alice, favorite_color="#ff8a80")).json()["user"]
    assert (user["photo_ref"], user["about"], user["favorite_color"]) == (ref, "Hi", "#ff8a80")
    assert deleted == []


async def test_a_replaced_or_removed_photo_is_deleted(client, deleted):
    alice, _ = await couple(client)
    first, second = await _ref(client, alice, 1), await _ref(client, alice, 2)
    await _save(client, alice, photo_ref=first)
    await _save(client, alice, photo_ref=first)
    assert deleted == []
    await _save(client, alice, photo_ref=second)
    assert deleted == [first]
    user = (await _save(client, alice, photo_ref=None, about=" ")).json()["user"]
    assert (user["photo_ref"], user["about"]) == (None, None)
    assert deleted == [first, second]


async def test_only_their_own_unused_photos(client, deleted):
    alice, ben = await couple(client)
    carol = await alone(client, "Carol")
    theirs = await _ref(client, carol, 1)
    sent, hung, worn = [await _ref(client, alice, n) for n in (2, 3, 4)]
    await client.post("/journal/entries", json={"text": "", "image_urls": [sent]}, headers=alice)
    await client.post("/wallpapers", json={"pictures": [{"ref": hung}]}, headers=alice)
    await _save(client, ben, photo_ref=worn)
    for ref in (theirs, sent, hung, worn, "https://example.com/a.jpg"):
        assert (await _save(client, alice, photo_ref=ref)).status_code == 422, ref
    resp = await client.post("/wallpapers", json={"pictures": [{"ref": worn}]}, headers=alice)
    assert resp.status_code == 422
    assert deleted == []


async def test_the_photo_goes_with_who_leaves(client, deleted):
    alice, ben = await couple(client)
    ref = await _ref(client, alice, 1)
    await _save(client, alice, photo_ref=ref, about="Hi")
    await client.delete("/couples/me", headers=alice)
    assert deleted == [ref]
    await join(client, ben, "Dora")
    partner = (await _me(client, ben))["partner"]
    assert (partner["photo_ref"], partner["about"]) == (None, None)


async def test_without_a_couple_there_is_no_profile(client):
    resp = await client.post(
        "/auth/register", json={"email": "zoe@x.com", "password": "password123"}
    )
    headers = {"Authorization": f"Bearer {resp.json()['access_token']}"}
    assert (await _save(client, headers)).status_code == 404
