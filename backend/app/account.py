from typing import Annotated, Any
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from fastapi import APIRouter, Depends, HTTPException

from app.core.auth import get_current_user
from app.core.config import settings

router = APIRouter(prefix="/account", tags=["account"])


CurrentUser = Annotated[dict[str, Any], Depends(get_current_user)]


@router.delete("/me")
def delete_account(user: CurrentUser) -> dict[str, str]:
    service_key = settings.supabase_service_role_key
    if not service_key:
        raise HTTPException(
            status_code=503,
            detail="Account deletion is not configured on the server.",
        )

    user_id = user.get("id")
    if not user_id:
        raise HTTPException(status_code=401, detail="Invalid user.")

    url = (
        f"{settings.supabase_url.rstrip('/')}"
        f"/auth/v1/admin/users/{user_id}"
    )
    request = Request(
        url,
        headers={
            "apikey": service_key,
            "Authorization": f"Bearer {service_key}",
            "Content-Type": "application/json",
        },
        method="DELETE",
    )

    try:
        with urlopen(request, timeout=15):
            pass
    except HTTPError as error:
        raise HTTPException(
            status_code=502,
            detail="The account could not be deleted. Please try again.",
        ) from error
    except (URLError, TimeoutError, OSError) as error:
        raise HTTPException(
            status_code=503,
            detail="Account deletion service is unavailable.",
        ) from error

    return {"status": "deleted"}
