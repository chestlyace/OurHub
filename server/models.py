from datetime import date, datetime, time, timezone
from typing import Annotated, List, Literal, Optional
from urllib.parse import urlsplit
from uuid import UUID
from zoneinfo import available_timezones

from pydantic import (
    AfterValidator,
    BaseModel,
    BeforeValidator,
    ConfigDict,
    EmailStr,
    Field,
    StringConstraints,
    field_validator,
    model_validator,
)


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


class RecoveryCodeResponse(BaseModel):
    """Only its hash is kept, so this is the one time it can be shown."""

    recovery_code: str


class RecoverableTokenResponse(TokenResponse, RecoveryCodeResponse):
    pass


class PasswordRequest(BaseModel):
    password: str


class ChangePasswordRequest(BaseModel):
    current_password: str
    new_password: str = Field(min_length=8)


class ResetPasswordRequest(BaseModel):
    email: EmailStr
    recovery_code: str = Field(max_length=100)
    new_password: str = Field(min_length=8)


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


class ResetPinRequest(BaseModel):
    password: str
    new_pin_hash: str = Field(pattern=r"^[0-9a-f]{64}$")


class JoinCoupleRequest(BaseModel):
    invite_code: str
    name: str


class UpdateProfileRequest(BaseModel):
    """Without photo_ref or about, as older apps send it, they stay. None removes them."""

    name: str
    favorite_color: str | None = None
    photo_ref: str | None = Field(None, max_length=200)
    # 150 characters in the app, where one emoji can be several of these.
    about: str | None = Field(None, max_length=1500)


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
    photo_ref: str | None
    about: str | None


class CoupleWithUserResponse(BaseModel):
    couple: CoupleResponse
    user: UserResponse
    partner: UserResponse | None
    has_recovery_code: bool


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


class JournalMemoriesResponse(BaseModel):
    entries: List[JournalEntryResponse]


class JournalMood(BaseModel):
    day: date
    user_id: int
    mood: str
    entry_id: int


class JournalMoodsResponse(BaseModel):
    moods: List[JournalMood]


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


# The largest number Postgres can store.
MAX_BIGINT = 2**63 - 1


def _storable(v):
    """Without what can't be stored or sent: zero characters, and halves of emoji."""
    if not isinstance(v, str):
        return v
    return v.replace("\0", "").encode("utf-16", "surrogatepass").decode("utf-16", "ignore")


Storable = Annotated[str, BeforeValidator(_storable)]


class NoteProps(BaseModel):
    """What a page has besides its text. A change names only the fields it sets."""

    model_config = ConfigDict(extra="forbid")

    title: Storable = Field("", max_length=200)
    kind: str = Field("page", pattern=r"^[a-z_]{1,30}$")
    owner_id: int | None = Field(None, le=MAX_BIGINT)
    period: Literal["weekly", "monthly", "yearly"] | None = None
    deadline: date | None = None
    reminder_cadence: Literal["daily", "weekly", "monthly"] | None = None
    reminder_hour: int | None = Field(None, ge=0, le=23)
    reminder_minute: int | None = Field(None, ge=0, le=59)
    is_template: bool = False
    deleted: bool = False


class NoteChangeRequest(BaseModel):
    client_id: UUID
    # The page's number on the device that made the change; 0 for a new page.
    base: int = Field(ge=0)
    delta: str = Field("[]", max_length=500_000)
    props: NoteProps = Field(default_factory=NoteProps)


class NoteChange(BaseModel):
    page_id: UUID
    rev: int
    client_id: UUID
    author_id: int | None
    delta: str
    props: dict
    created_at: datetime


class NotePage(BaseModel):
    id: UUID
    rev: int
    content: str
    props: NoteProps
    created_by: int | None
    created_at: datetime
    updated_by: int | None
    updated_at: datetime


class CreateNoteCommentRequest(BaseModel):
    id: UUID
    page_id: UUID
    parent_id: UUID | None = None
    text: Storable = Field(min_length=1, max_length=5_000)
    # The words it is about, shown when they are no longer in the page.
    quote: Storable = Field("", max_length=500)


class UpdateNoteCommentRequest(BaseModel):
    text: Storable | None = Field(None, min_length=1, max_length=5_000)
    resolved: bool | None = None
    deleted: Literal[True] | None = None


class NoteComment(BaseModel):
    id: UUID
    page_id: UUID
    parent_id: UUID | None
    rev: int
    author_id: int | None
    text: str
    quote: str
    resolved: bool
    deleted: bool
    created_at: datetime
    edited_at: datetime | None


class NotePagesResponse(BaseModel):
    pages: list[NotePage]
    comments: list[NoteComment]
    rev: int


class NoteSyncResponse(BaseModel):
    changes: list[NoteChange]
    comments: list[NoteComment]
    rev: int
    has_more: bool


class NoteVersion(BaseModel):
    """Changes one person made without a long break."""

    rev: int
    author_id: int | None
    started_at: datetime
    ended_at: datetime


class NoteHistoryResponse(BaseModel):
    versions: list[NoteVersion]


class NoteVersionResponse(BaseModel):
    content: str
    # The page as it was before this version.
    previous: str


class NoteAlert(BaseModel):
    """A task given to this person, or a reply to their comment."""

    rev: int
    page_id: UUID
    kind: Literal["task", "reply"]
    page_title: str
    author_name: str | None
    text: str


class NoteAlertsResponse(BaseModel):
    alerts: list[NoteAlert]
    rev: int


Repeat = Literal["daily", "weekly", "monthly", "yearly"]


class CreateCalendarEventRequest(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    start_at: UtcDatetime
    end_at: UtcDatetime | None = None
    all_day: bool = False
    location: str | None = Field(None, max_length=300)
    is_major: bool = False
    reminder_lead_minutes: int | None = Field(None, ge=0, le=43200)
    repeat: Repeat | None = None
    repeat_until: date | None = None  # The last day it may fall on.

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
    repeat: Repeat | None = None
    repeat_until: date | None = None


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
    repeat: Repeat | None
    repeat_until: date | None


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
    done: bool | None = None  # Whether the caller prayed for it today.
    answered: bool | None = None


class PrayerPointResponse(BaseModel):
    id: int
    couple_id: int
    author_id: int
    author_name: str | None = None
    title: str
    note: str | None = None
    done: bool  # a_done and b_done, which are about today
    a_done: bool
    b_done: bool
    my_slot: Slot
    days_prayed: int
    answered_at: datetime | None
    created_at: datetime


def _wall_time(v: str) -> time:
    try:
        return time.fromisoformat(v)
    except ValueError:
        raise ValueError("time must be in HH:MM format")


WallTime = Annotated[str, AfterValidator(_wall_time)]  # "HH:MM"
Weekdays = Annotated[List[Annotated[int, Field(ge=0, le=6)]], Field(min_length=1)]


class PrayerScheduleCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    weekdays: Weekdays
    time: WallTime
    grace_minutes: int = Field(60, ge=0, le=1440)


class PrayerScheduleUpdate(BaseModel):
    title: str | None = Field(None, min_length=1, max_length=200)
    weekdays: Weekdays | None = None
    time: WallTime | None = None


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
BIBLE_CHAPTERS = 1189
# The plan's first chapter, counted from Genesis 1.
FirstChapter = Annotated[int, Field(ge=1, le=BIBLE_CHAPTERS)]


class ReadingPlanCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    source_type: Literal["bible", "book"]
    total_chapters: int = Field(ge=1, le=1500)
    start_date: date
    end_date: date
    first_chapter: FirstChapter | None = None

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
    first_chapter: FirstChapter | None = None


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
    first_chapter: int | None
    today: List[ReadingChapterResponse]
    behind: int  # The caller's own chapters that are overdue.


class ReadingNoteUpdate(BaseModel):
    notes: str | None


class ReadingRescheduleRequest(BaseModel):
    to: date  # "YYYY-MM-DD"


# ---- Question of the day ----
class DailyQuestion(BaseModel):
    day: date
    question: str
    my_answer: str | None
    partner_answer: str | None  # Only once the caller has answered.
    partner_answered: bool


class DailyQuestionsResponse(BaseModel):
    questions: List[DailyQuestion]
    has_more: bool


class AnswerRequest(BaseModel):
    text: Annotated[
        str,
        StringConstraints(strip_whitespace=True, min_length=1, max_length=2000),
        BeforeValidator(_storable),
    ]
    # The day the question was shown on, so an answer sent past midnight isn't given to the next.
    day: date | None = None


# ---- News of what the partner did ----
class NewsItem(BaseModel):
    id: int
    kind: Literal["thinking", "event", "prayer", "reading", "question"]
    text: str
    tag: str
    author_id: int
    author_name: str
    created_at: datetime


class NewsResponse(BaseModel):
    news: List[NewsItem]
    last_id: int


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
    notes: bool = True
    news: bool = True
    prompts: bool = True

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


NeededDim = Annotated[int, Field(ge=40, le=90)]
Focus = Annotated[float, Field(ge=-1, le=1)]


class NewWallpaper(BaseModel):
    ref: str = Field(max_length=200)
    min_dim: NeededDim = 40
    min_dim_light: NeededDim = 40


class AddWallpapersRequest(BaseModel):
    pictures: List[NewWallpaper] = Field(min_length=1, max_length=10)


class UpdateWallpapersRequest(BaseModel):
    """Without current_id it stays; None is the plain background."""

    current_id: int | None = None
    every: Literal["never", "daily", "weekly"] | None = None


class OrderWallpapersRequest(BaseModel):
    ids: List[int] = Field(max_length=100)


class UpdateWallpaperRequest(BaseModel):
    dim: int | None = Field(None, ge=0, le=90)
    focus_x: Focus | None = None
    focus_y: Focus | None = None


class WallpaperResponse(BaseModel):
    id: int
    ref: str
    added_by: int | None
    dim: int
    min_dim: int
    min_dim_light: int
    focus_x: float
    focus_y: float


class WallpapersResponse(BaseModel):
    """[changes] are the times at which the pictures after the current one begin."""

    current_id: int | None
    every: str
    changes: List[datetime]
    pictures: List[WallpaperResponse]
