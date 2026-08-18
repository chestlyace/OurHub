from datetime import datetime

from pydantic import BaseModel, EmailStr, Field


class RegisterRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8)


class LoginRequest(BaseModel):
    email: EmailStr
    password: str


class RefreshRequest(BaseModel):
    refresh_token: str


class TokenResponse(BaseModel):
    user_id: int
    access_token: str
    refresh_token: str


class RefreshTokenResponse(BaseModel):
    access_token: str
    refresh_token: str


class CreateCoupleRequest(BaseModel):
    name: str
    accent_color: str
    pin_hash: str


class JoinCoupleRequest(BaseModel):
    invite_code: str
    name: str


class CoupleResponse(BaseModel):
    id: int
    invite_code: str
    accent_color: str
    pin_hash: str
    created_at: datetime


class UserResponse(BaseModel):
    id: int
    name: str
    role: str
    favorite_color: str | None


class CoupleWithUserResponse(BaseModel):
    couple: CoupleResponse
    user: UserResponse
