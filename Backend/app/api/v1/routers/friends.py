from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response

from app.api.dependencies.auth import Auth, CurrentUser
from app.api.dependencies.session import Session
from app.repositories.friends import FriendsRepository
from app.schemas.common import ErrorResponse, Page
from app.schemas.friends import Invitation, RequestInfo, RequestQuery
from app.services.friends import FriendsService

router = APIRouter(prefix="/friends/requests", tags=["friends"])
errors = {code: {"model": ErrorResponse} for code in (401, 404, 409, 422)}


async def service(session: Session, auth: Auth) -> FriendsService:
    return FriendsService(FriendsRepository(session), auth)


Friends = Annotated[FriendsService, Depends(service)]


@router.get("", responses={code: errors[code] for code in (401, 422)})
async def requests(
    user: CurrentUser, friends: Friends, query: Annotated[RequestQuery, Query()]
) -> Page[RequestInfo]:
    return await friends.requests(user, query)


@router.post("", responses={
    **errors, 201: {"model": RequestInfo}, 400: {"model": ErrorResponse}
})
async def send(
    user: CurrentUser, friends: Friends, body: Invitation, response: Response
) -> RequestInfo:
    result = await friends.send(user, body.username)
    if result.status == "pending":
        response.status_code = 201
    return result


@router.post("/{request_id}/accept", responses=errors)
async def accept(request_id: UUID, user: CurrentUser, friends: Friends) -> RequestInfo:
    return await friends.respond(user, request_id, True)


@router.post("/{request_id}/reject", responses=errors)
async def reject(request_id: UUID, user: CurrentUser, friends: Friends) -> RequestInfo:
    return await friends.respond(user, request_id, False)
