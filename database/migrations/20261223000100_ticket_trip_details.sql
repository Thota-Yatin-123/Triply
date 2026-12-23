BEGIN;

ALTER TABLE public.trips
    ADD COLUMN IF NOT EXISTS arrival_time TEXT,
    ADD COLUMN IF NOT EXISTS boarding_time TEXT,
    ADD COLUMN IF NOT EXISTS travel_class TEXT;

COMMIT;
