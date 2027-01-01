from auth.security import hash_password, verify_password
from auth.security import create_access_token, create_refresh_token, decode_token
import jwt
import pytest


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
    assert decode_token(create_access_token(42), "access") == 42


def test_create_and_decode_refresh_token():
    assert decode_token(create_refresh_token(42), "refresh") == 42


def test_decode_invalid_token():
    with pytest.raises(jwt.InvalidTokenError):
        decode_token("invalid.token.here", "access")


@pytest.mark.parametrize(
    "token, expected",
    [(create_refresh_token(42), "access"), (create_access_token(42), "refresh")],
)
def test_a_token_only_works_for_its_own_purpose(token, expected):
    with pytest.raises(jwt.InvalidTokenError):
        decode_token(token, expected)
