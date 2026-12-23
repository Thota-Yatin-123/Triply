BEGIN;

ALTER TABLE public.trips
    ADD COLUMN IF NOT EXISTS reservation_status TEXT;

COMMIT;
