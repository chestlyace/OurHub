from auth.security import hash_password, verify_password
from auth.security import create_access_token, create_refresh_token, decode_token
import pytest
from jose import JWTError


def test_hash_password_returns_different_string():
    hashed = hash_password("mysecretpassword")
    assert hashed != "mysecretpassword"


def test_verify_password_correct():
    hashed = hash_password("mysecretpassword")
    assert verify_password("mysecretpassword", hashed) is True


def test_verify_password_wrong():
    hashed = hash_password("mysecretpassword")
    assert verify_password("wrongpassword", hashed) is False


def test_create_and_decode_access_token():
    token = create_access_token(42)
    payload = decode_token(token)
    assert payload["sub"] == "42"


def test_create_and_decode_refresh_token():
    token = create_refresh_token(42)
    payload = decode_token(token)
    assert payload["sub"] == "42"


def test_decode_invalid_token():
    with pytest.raises(JWTError):
        decode_token("invalid.token.here")
