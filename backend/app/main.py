from typing import Annotated, Any

from fastapi import Depends, FastAPI

from app.account import router as account_router
from app.core.auth import get_current_user
from app.core.config import settings
from app.tickets import router as tickets_router

app = FastAPI(title=settings.app_name)
app.include_router(tickets_router)
app.include_router(account_router)


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/auth/me")
def read_current_user(
    user: Annotated[dict[str, Any], Depends(get_current_user)],
) -> dict[str, Any]:
    return user
