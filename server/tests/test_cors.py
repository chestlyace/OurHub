async def test_other_sites_may_not_send_credentials(client):
    resp = await client.get("/auth/none", headers={"Origin": "https://evil.example"})
    assert "access-control-allow-credentials" not in resp.headers
    assert resp.headers["access-control-allow-origin"] == "*"
