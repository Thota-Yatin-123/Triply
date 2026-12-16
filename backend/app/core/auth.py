import json
from typing import Annotated, Any
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.config import settings

bearer_scheme = HTTPBearer(auto_error=False)

issuer = f"{settings.supabase_url.rstrip('/')}/auth/v1"

jwks_client = jwt.PyJWKClient(
    f"{issuer}/.well-known/jwks.json",
    cache_keys=True,
    timeout=5,
)


def _unauthorized() -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid or expired authentication token.",
        headers={"WWW-Authenticate": "Bearer"},
    )


def _verify_legacy_token(token: str) -> dict[str, Any]:
    request = Request(
        f"{issuer}/user",
        headers={
            "apikey": settings.supabase_publishable_key,
            "Authorization": f"Bearer {token}",
        },
    )

    try:
        with urlopen(request, timeout=5) as response:
            user = json.loads(response.read())
    except HTTPError as error:
        if error.code in (400, 401, 403):
            raise _unauthorized() from error
        raise HTTPException(
            status_code=503,
            detail="Authentication service unavailable.",
        ) from error
    except (URLError, TimeoutError, OSError) as error:
        raise HTTPException(
            status_code=503,
            detail="Authentication service unavailable.",
        ) from error

    if not isinstance(user, dict) or not user.get("id"):
        raise _unauthorized()

    return {
        "id": user["id"],
        "email": user.get("email"),
        "user_metadata": user.get("user_metadata") or {},
    }


def get_current_user(
    credentials: Annotated[
        HTTPAuthorizationCredentials | None,
        Depends(bearer_scheme),
    ],
) -> dict[str, Any]:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise _unauthorized()

    token = credentials.credentials

    try:
        header = jwt.get_unverified_header(token)
        algorithm = header.get("alg")

        if algorithm == "HS256":
            return _verify_legacy_token(token)

        if algorithm not in {"ES256", "RS256"}:
            raise _unauthorized()

        signing_key = jwks_client.get_signing_key_from_jwt(token)

        claims = jwt.decode(
            token,
            signing_key.key,
            algorithms=[algorithm],
            audience="authenticated",
            issuer=issuer,
            options={"require": ["exp", "sub"]},
        )

        if claims.get("role") != "authenticated":
            raise _unauthorized()

        return {
            "id": claims["sub"],
            "email": claims.get("email"),
            "user_metadata": claims.get("user_metadata") or {},
        }

    except HTTPException:
        raise
    except jwt.PyJWTError as error:
        raise _unauthorized() from error
    except Exception as error:
        raise HTTPException(
            status_code=503,
            detail="Could not verify authentication token.",
        ) from error
