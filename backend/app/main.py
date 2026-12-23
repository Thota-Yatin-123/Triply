from typing import Annotated, Any

from fastapi import Depends, FastAPI

from app.account import router as account_router
from app.core.auth import get_current_user
from app.core.config import settings
from app.flights import router as flights_router
from app.notifications import router as notifications_router
from app.support import router as support_router
from app.trip_lifecycle import router as trip_lifecycle_router
from app.tickets import router as tickets_router
from app.trains import router as trains_router

app = FastAPI(title=settings.app_name)
app.include_router(tickets_router)
app.include_router(trains_router)
app.include_router(flights_router)
app.include_router(account_router)
app.include_router(notifications_router)
app.include_router(support_router)
app.include_router(trip_lifecycle_router)


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/auth/me")
def read_current_user(
    user: Annotated[dict[str, Any], Depends(get_current_user)],
) -> dict[str, Any]:
    return user
