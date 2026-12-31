from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    database_url: str
    jwt_secret: str
    access_token_expire_minutes: int = 30
    refresh_token_expire_days: int = 7
    cloudinary_api_key: str = ""
    cloudinary_api_secret: str = ""
    cloudinary_cloud_name: str = ""
    cloudinary_upload_preset: str = ""
    # Web push reminders are off until both are set.
    vapid_private_key: str = ""
    vapid_subject: str = ""  # "mailto:..." or "https://...", for push services to reach you
    model_config = SettingsConfigDict(env_file=".env")

    @property
    def push_enabled(self) -> bool:
        return bool(self.vapid_private_key and self.vapid_subject)


settings = Settings()
