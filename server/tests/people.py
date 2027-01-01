def auth(token):
    return {"Authorization": f"Bearer {token}"}


async def register(client, email, password="password123"):
    resp = await client.post("/auth/register", json={"email": email, "password": password})
    assert resp.status_code == 201, resp.text
    return resp.json()


async def alone(client, name="Alice", timezone="Africa/Lagos"):
    """Someone who made a couple and waits for their partner."""
    person = await register(client, f"{name.lower()}@x.com")
    headers = auth(person["access_token"])
    await client.post(
        "/couples",
        json={"name": name, "accent_color": "#adc6ff", "pin_hash": "a" * 64, "timezone": timezone},
        headers=headers,
    )
    return headers


async def join(client, partner, name="Ben"):
    code = (await client.get("/couples/me", headers=partner)).json()["couple"]["invite_code"]
    headers = auth((await register(client, f"{name.lower()}@x.com"))["access_token"])
    await client.post("/couples/join", json={"invite_code": code, "name": name}, headers=headers)
    return headers


async def couple(client, a="Alice", b="Ben", **options):
    alice = await alone(client, a, **options)
    return alice, await join(client, alice, b)


async def my_id(client, headers):
    return (await client.get("/couples/me", headers=headers)).json()["user"]["id"]
