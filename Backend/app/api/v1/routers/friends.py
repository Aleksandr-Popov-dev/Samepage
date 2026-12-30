from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Query, Response

from app.api.dependencies.auth import CurrentUser
from app.api.dependencies.friends import Friends
from app.schemas.common import ErrorResponse, Page, Pagination
from app.schemas.friends import FriendInfo, Invitation, RequestInfo, RequestQuery

router = APIRouter(prefix="/friends", tags=["friends"])
errors = {code: {"model": ErrorResponse} for code in (401, 404, 409, 422)}


@router.get("/requests", responses={code: errors[code] for code in (401, 422)})
async def requests(
    user: CurrentUser, friends: Friends, query: Annotated[RequestQuery, Query()]
) -> Page[RequestInfo]:
    return await friends.requests(user, query)


@router.post("/requests", responses={
    **errors, 201: {"model": RequestInfo}, 400: {"model": ErrorResponse}
})
async def send(
    user: CurrentUser, friends: Friends, body: Invitation, response: Response
) -> RequestInfo:
    result = await friends.send(user, body.username)
    if result.status == "pending":
        response.status_code = 201
    return result


@router.post("/requests/{request_id}/accept", responses=errors)
async def accept(request_id: UUID, user: CurrentUser, friends: Friends) -> RequestInfo:
    return await friends.respond(user, request_id, True)


@router.post("/requests/{request_id}/reject", responses=errors)
async def reject(request_id: UUID, user: CurrentUser, friends: Friends) -> RequestInfo:
    return await friends.respond(user, request_id, False)


@router.get("", responses={code: errors[code] for code in (401, 422)})
async def friends_list(
    user: CurrentUser, friends: Friends, query: Annotated[Pagination, Query()]
) -> Page[FriendInfo]:
    return await friends.friends(user, query.limit, query.offset)


@router.delete(
    "/{user_id}", status_code=204,
    responses={code: errors[code] for code in (401, 404, 422)},
)
async def remove(user_id: UUID, user: CurrentUser, friends: Friends) -> Response:
    await friends.remove(user, user_id)
    return Response(status_code=204)
