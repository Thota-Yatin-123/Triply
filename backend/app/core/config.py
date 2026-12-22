from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    app_name: str = "Triply API"
    database_url: str | None = None
    supabase_url: str
    supabase_publishable_key: str
    supabase_service_role_key: str | None = None
    railradar_api_key: str | None = None
    oag_flight_info_api_key: str | None = None
    firebase_service_account_path: str | None = None
    google_cloud_vision_api_key: str | None = None
    ocr_space_api_key: str | None = None
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )


settings = Settings()
