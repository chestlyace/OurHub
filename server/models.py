from datetime import date, datetime, time, timezone
from typing import Annotated, List, Literal, Optional
from urllib.parse import urlsplit
from uuid import UUID
from zoneinfo import available_timezones

from pydantic import AfterValidator, BaseModel, EmailStr, Field, field_validator, model_validator


def _known_timezone(name: str) -> str:
    if name not in available_timezones():
        raise ValueError("unknown timezone")
    return name


# Used by couples created before the app sent its own.
DEFAULT_TIMEZONE = "Africa/Lagos"
TimeZoneName = Annotated[str, Field(max_length=100), AfterValidator(_known_timezone)]

UtcDatetime = Annotated[
    datetime, AfterValidator(lambda v: v if v.tzinfo else v.replace(tzinfo=timezone.utc))
]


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
    timezone: TimeZoneName = DEFAULT_TIMEZONE


class VerifyPinRequest(BaseModel):
    pin_hash: str


class ChangePinRequest(BaseModel):
    current_pin_hash: str
    new_pin_hash: str = Field(pattern=r"^[0-9a-f]{64}$")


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


JournalText = Annotated[str, Field(max_length=20_000)]


class ImageInfo(BaseModel):
    width: int = Field(ge=1, le=20_000)
    height: int = Field(ge=1, le=20_000)


class VoiceInfo(BaseModel):
    duration_ms: int = Field(ge=0, le=86_400_000)
    waveform: List[Annotated[int, Field(ge=0, le=100)]] = Field([], max_length=100)


class JournalMediaInfo(BaseModel):
    images: List[ImageInfo] = Field([], max_length=10)
    voice: Optional[VoiceInfo] = None


class CreateJournalEntryRequest(BaseModel):
    client_id: Optional[UUID] = None
    text: JournalText = ""
    mood: Optional[str] = Field(None, max_length=50)
    voice_url: Optional[str] = Field(None, max_length=200)
    image_urls: List[Annotated[str, Field(max_length=200)]] = Field([], max_length=10)
    media: Optional[JournalMediaInfo] = None
    reply_to_id: Optional[int] = None

    @model_validator(mode="after")
    def _not_empty(self):
        if not (self.text.strip() or self.mood or self.voice_url or self.image_urls):
            raise ValueError("A message cannot be empty")
        return self


class EditJournalEntryRequest(BaseModel):
    text: JournalText


class ReactionRequest(BaseModel):
    emoji: str = Field(min_length=1, max_length=16)


class JournalReaction(BaseModel):
    user_id: int
    emoji: str


class JournalEntryResponse(BaseModel):
    id: int
    client_id: Optional[UUID] = None
    rev: int
    couple_id: int
    author_id: int
    author_name: Optional[str] = None
    author_favorite_color: Optional[str] = None
    text: str
    mood: Optional[str] = None
    voice_url: Optional[str] = None
    image_urls: List[str] = []
    media: Optional[JournalMediaInfo] = None
    reply_to_id: Optional[int] = None
    reactions: List[JournalReaction] = []
    created_at: datetime
    edited_at: Optional[datetime] = None
    deleted: bool = False


class JournalReceipt(BaseModel):
    """Every message up to these IDs has reached, or been read by, this person."""

    user_id: int
    delivered_id: int
    read_id: int


class UpdateReceiptRequest(BaseModel):
    delivered_id: int = Field(0, ge=0)
    read_id: int = Field(0, ge=0)


class JournalPageResponse(BaseModel):
    entries: List[JournalEntryResponse]
    has_more: bool
    rev: int
    receipts: List[JournalReceipt]


class StreakResponse(BaseModel):
    current_streak: int
    longest_streak: int


class SignUploadRequest(BaseModel):
    kind: Literal["image", "audio"]


class SignUploadResponse(BaseModel):
    """Where to upload one private file, and what to store in the entry for it."""

    url: str
    fields: dict[str, str]
    ref: str


class StreakCalendarDay(BaseModel):
    date: str
    authors: List[int]
    is_complete: bool


class StreakCalendarPartner(BaseModel):
    user_id: int
    name: str
    favorite_color: str | None = None


class StreakCalendarResponse(BaseModel):
    days: List[StreakCalendarDay]
    current_streak: int
    longest_streak: int
    total_complete_days: int
    partners: List[StreakCalendarPartner]


class CreateGoalRequest(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    description: str | None = None
    owner_type: Literal["mine", "joint"]
    period: Literal["weekly", "monthly", "yearly"] = "monthly"
    deadline: date | None = None


class UpdateGoalRequest(BaseModel):
    title: str | None = Field(None, min_length=1, max_length=200)
    description: str | None = None
    period: Literal["weekly", "monthly", "yearly"] | None = None
    deadline: date | None = None
    reminder_cadence: Literal["daily", "weekly", "monthly"] | None = None
    reminder_hour: int | None = Field(None, ge=0, le=23)
    reminder_minute: int | None = Field(None, ge=0, le=59)


class GoalTaskResponse(BaseModel):
    id: int
    goal_id: int
    title: str
    done: bool
    sort_order: int


class GoalResponse(BaseModel):
    id: int
    couple_id: int
    owner_id: int | None
    owner_type: Literal["mine", "his", "joint"]
    title: str
    description: str | None
    period: str
    deadline: date | None
    reminder_cadence: str | None
    reminder_hour: int | None
    reminder_minute: int | None
    progress_pct: int
    done_count: int
    total_count: int
    created_at: datetime


class GoalDetailResponse(GoalResponse):
    tasks: List[GoalTaskResponse] = []


class GoalListResponse(BaseModel):
    goals: List[GoalResponse]
    total: int


class TaskCreateRequest(BaseModel):
    title: str = Field(min_length=1, max_length=200)


class TaskUpdateRequest(BaseModel):
    title: str | None = Field(None, min_length=1, max_length=200)
    done: bool | None = None


class CreateCalendarEventRequest(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    start_at: UtcDatetime
    end_at: UtcDatetime | None = None
    all_day: bool = False
    location: str | None = Field(None, max_length=300)
    is_major: bool = False
    reminder_lead_minutes: int | None = Field(None, ge=0, le=43200)

    @model_validator(mode="after")
    def _ends_after_start(self):
        if self.end_at and self.end_at < self.start_at:
            raise ValueError("end_at must not be before start_at")
        return self


class UpdateCalendarEventRequest(BaseModel):
    title: str | None = Field(None, min_length=1, max_length=200)
    start_at: UtcDatetime | None = None
    end_at: UtcDatetime | None = None
    all_day: bool | None = None
    location: str | None = Field(None, max_length=300)
    is_major: bool | None = None
    reminder_lead_minutes: int | None = Field(None, ge=0, le=43200)


class CalendarEventResponse(BaseModel):
    id: int
    couple_id: int
    created_by: int
    title: str
    start_at: datetime
    end_at: datetime | None
    all_day: bool
    location: str | None
    is_major: bool
    reminder_lead_minutes: int | None
    google_event_id: str | None


class CalendarEventListResponse(BaseModel):
    events: List[CalendarEventResponse]
    total: int


class GoogleExportRequest(BaseModel):
    google_event_id: str = Field(min_length=1, max_length=255)


# ---- Spiritual Life: Prayer ----
Slot = Literal["a", "b"]  # which of a_done and b_done is the caller's


class PrayerPointCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    note: str | None = None


class PrayerPointUpdate(BaseModel):
    title: str | None = Field(None, min_length=1, max_length=200)
    note: str | None = None
    done: bool | None = None


class PrayerPointResponse(BaseModel):
    id: int
    couple_id: int
    author_id: int
    author_name: str | None = None
    title: str
    note: str | None = None
    done: bool  # computed: a_done AND b_done
    a_done: bool
    b_done: bool
    my_slot: Slot
    done_at: datetime | None = None
    created_at: datetime


class PrayerScheduleCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    weekdays: List[Annotated[int, Field(ge=0, le=6)]] = Field(min_length=1)
    time: str  # "HH:MM"
    grace_minutes: int = Field(60, ge=0, le=1440)

    @field_validator("time")
    @classmethod
    def _parse_time(cls, v: str) -> time:
        try:
            return time.fromisoformat(v)
        except ValueError:
            raise ValueError("time must be in HH:MM format")


class PrayerScheduleResponse(BaseModel):
    id: int
    couple_id: int
    created_by: int
    title: str
    weekdays: List[int]
    time: str
    grace_minutes: int
    reminder_enabled: bool


class PrayerOccurrenceResponse(BaseModel):
    occurrence_date: str  # "YYYY-MM-DD"
    due_at: str  # ISO datetime
    effective_due_at: str
    status: str  # pending | done | missed | rescheduled
    a_done: bool
    b_done: bool
    my_slot: Slot
    rescheduled: bool


class PrayerRescheduleRequest(BaseModel):
    to: UtcDatetime


class ReminderToggleRequest(BaseModel):
    enabled: bool


# ---- Spiritual Life: Reading ----
class ReadingPlanCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    source_type: Literal["bible", "book"]
    total_chapters: int = Field(ge=1, le=1500)
    start_date: date
    end_date: date

    @model_validator(mode="after")
    def _ends_after_start(self):
        if self.end_date < self.start_date:
            raise ValueError("end_date must be on or after start_date")
        return self


class ReadingPlanUpdate(BaseModel):
    title: str | None = Field(None, min_length=1, max_length=200)
    source_type: Literal["bible", "book"] | None = None
    total_chapters: int | None = Field(None, ge=1, le=1500)
    start_date: date | None = None
    end_date: date | None = None


class ReadingPlanResponse(BaseModel):
    id: int
    couple_id: int
    created_by: int
    title: str
    source_type: str
    total_chapters: int
    start_date: date
    end_date: date
    reminder_enabled: bool
    done_chapters: int
    progress_pct: int


class ReadingChapterResponse(BaseModel):
    chapter_number: int
    due_date: date
    effective_due_date: date
    status: str  # pending | done | missed | rescheduled
    a_done: bool
    b_done: bool
    my_slot: Slot
    rescheduled: bool
    notes: str | None = None


class ReadingNoteUpdate(BaseModel):
    notes: str | None


class ReadingRescheduleRequest(BaseModel):
    to: date  # "YYYY-MM-DD"


# ---- Push notifications ----
# The server posts to the endpoint a browser supplies, so only real push
# services are accepted.
_PUSH_HOSTS = ("fcm.googleapis.com", "jmt17.google.com")  # Chrome uses either
_PUSH_HOST_SUFFIXES = (".push.services.mozilla.com", ".push.apple.com", ".notify.windows.com")


class PushKeyResponse(BaseModel):
    public_key: str | None


class PushSubscriptionCreate(BaseModel):
    endpoint: str = Field(max_length=2000)
    p256dh: str = Field(min_length=1, max_length=200)
    auth: str = Field(min_length=1, max_length=100)
    timezone: TimeZoneName
    show_text: bool = False

    @field_validator("endpoint")
    @classmethod
    def _known_push_service(cls, v: str) -> str:
        url = urlsplit(v)
        host = url.netloc
        if url.scheme != "https" or not (
            host in _PUSH_HOSTS or host.endswith(_PUSH_HOST_SUFFIXES)
        ):
            raise ValueError("endpoint is not a known push service")
        return v


class PushSubscriptionDelete(BaseModel):
    endpoint: str
