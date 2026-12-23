BEGIN;

ALTER TABLE public.trips
    ADD COLUMN IF NOT EXISTS actual_arrival_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_trips_pending_actual_arrival
    ON public.trips (actual_arrival_at)
    WHERE actual_arrival_at IS NOT NULL
      AND status <> 'completed';

COMMIT;
