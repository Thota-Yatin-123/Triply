import secrets
from datetime import datetime, timezone
from typing import Annotated, Any, Literal

import httpx
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from app.core.auth import get_current_user
from app.core.config import settings

router = APIRouter(prefix="/support", tags=["support"])

CurrentUser = Annotated[dict[str, Any], Depends(get_current_user)]

Category = Literal["account", "booking", "payments", "technical", "other"]


class CreateTicketRequest(BaseModel):
    subject: str = Field(min_length=3, max_length=120)
    category: Category
    description: str = Field(min_length=10, max_length=5000)


class SendMessageRequest(BaseModel):
    message: str = Field(min_length=1, max_length=5000)


def _request(method: str, path: str, *, params=None, payload=None):
    key = settings.supabase_service_role_key
    if not key:
        raise HTTPException(
            503, detail="Support service is not configured on the server."
        )

    try:
        response = httpx.request(
            method,
            f"{settings.supabase_url.rstrip('/')}/{path.lstrip('/')}",
            params=params,
            json=payload,
            headers={
                "apikey": key,
                "Authorization": f"Bearer {key}",
                "Content-Type": "application/json",
                "Prefer": "return=representation",
            },
            timeout=15,
        )
        response.raise_for_status()
        return response
    except httpx.TimeoutException as error:
        raise HTTPException(503, detail="Support service timed out.") from error
    except httpx.RequestError as error:
        raise HTTPException(503, detail="Support service is unavailable.") from error
    except httpx.HTTPStatusError as error:
        raise HTTPException(
            502, detail="Support request could not be completed."
        ) from error


def _user_id(user: dict[str, Any]) -> str:
    user_id = user.get("id")
    if not user_id:
        raise HTTPException(401, detail="Invalid user.")
    return str(user_id)


@router.post("/tickets", status_code=201)
def create_ticket(body: CreateTicketRequest, user: CurrentUser):
    user_id = _user_id(user)
    reference = f"TRP-{datetime.now(timezone.utc):%Y%m%d}-{secrets.token_hex(3).upper()}"

    response = _request(
        "POST",
        "rest/v1/support_tickets",
        payload={
            "user_id": user_id,
            "reference": reference,
            "subject": body.subject.strip(),
            "category": body.category,
            "description": body.description.strip(),
        },
    )
    rows = response.json()
    if not rows:
        raise HTTPException(502, detail="Ticket could not be created.")
    return rows[0]


@router.get("/tickets")
def list_tickets(user: CurrentUser):
    user_id = _user_id(user)
    response = _request(
        "GET",
        "rest/v1/support_tickets",
        params={
            "select": "*",
            "user_id": f"eq.{user_id}",
            "order": "created_at.desc",
        },
    )
    return response.json()


@router.get("/tickets/{ticket_id}")
def get_ticket(ticket_id: str, user: CurrentUser):
    user_id = _user_id(user)

    response = _request(
        "GET",
        "rest/v1/support_tickets",
        params={
            "select": "*",
            "id": f"eq.{ticket_id}",
            "user_id": f"eq.{user_id}",
            "limit": "1",
        },
    )
    rows = response.json()
    if not rows:
        raise HTTPException(404, detail="Support ticket not found.")

    messages = _request(
        "GET",
        "rest/v1/support_ticket_messages",
        params={
            "select": "*",
            "ticket_id": f"eq.{ticket_id}",
            "order": "created_at.asc",
        },
    ).json()

    return {"ticket": rows[0], "messages": messages}


@router.post("/tickets/{ticket_id}/messages", status_code=201)
def send_message(
    ticket_id: str,
    body: SendMessageRequest,
    user: CurrentUser,
):
    user_id = _user_id(user)

    ticket_response = _request(
        "GET",
        "rest/v1/support_tickets",
        params={
            "select": "id,status",
            "id": f"eq.{ticket_id}",
            "user_id": f"eq.{user_id}",
            "limit": "1",
        },
    )
    tickets = ticket_response.json()
    if not tickets:
        raise HTTPException(404, detail="Support ticket not found.")
    if tickets[0]["status"] == "closed":
        raise HTTPException(409, detail="This support ticket is closed.")

    response = _request(
        "POST",
        "rest/v1/support_ticket_messages",
        payload={
            "ticket_id": ticket_id,
            "sender_id": user_id,
            "sender_type": "user",
            "message": body.message.strip(),
        },
    )

    _request(
        "PATCH",
        "rest/v1/support_tickets",
        params={"id": f"eq.{ticket_id}", "user_id": f"eq.{user_id}"},
        payload={
            "updated_at": datetime.now(timezone.utc).isoformat(),
            "status": "open",
        },
    )

    rows = response.json()
    if not rows:
        raise HTTPException(502, detail="Message could not be sent.")
    return rows[0]
