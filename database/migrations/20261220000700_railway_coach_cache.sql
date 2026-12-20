CREATE TABLE IF NOT EXISTS public.railway_coach_cache (
    train_number TEXT NOT NULL,
    station_code TEXT NOT NULL,
    payload JSONB NOT NULL,
    fetched_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (train_number, station_code)
);

CREATE INDEX IF NOT EXISTS railway_coach_cache_expires_at_idx
ON public.railway_coach_cache (expires_at);
