from datetime import datetime
from typing import List, Optional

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


class UpdateProfileRequest(BaseModel):
    name: str
    favorite_color: str | None = None


class UpdateCoupleRequest(BaseModel):
    accent_color: str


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
    partner: UserResponse | None


class CreateJournalEntryRequest(BaseModel):
    text: str
    mood: Optional[str] = None
    voice_url: Optional[str] = None
    image_urls: List[str] = []


class JournalEntryResponse(BaseModel):
    id: int
    couple_id: int
    author_id: int
    author_name: Optional[str] = None
    author_favorite_color: Optional[str] = None
    text: str
    mood: Optional[str] = None
    voice_url: Optional[str] = None
    image_urls: List[str] = []
    created_at: datetime


class JournalListResponse(BaseModel):
    entries: List[JournalEntryResponse]
    total: int
    page: int
    has_more: bool


class JournalStreakResponse(BaseModel):
    current_streak: int
    longest_streak: int


class MediaConfigResponse(BaseModel):
    cloud_name: str
    upload_preset: str


class StreakCalendarDay(BaseModel):
    date: str
    authors: List[int]
    is_complete: bool


class StreakCalendarResponse(BaseModel):
    days: List[StreakCalendarDay]
    current_streak: int
    longest_streak: int
    total_complete_days: int
    partners: List[dict]
