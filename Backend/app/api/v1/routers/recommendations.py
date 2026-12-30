from typing import Annotated

from fastapi import APIRouter, Depends, Query

from app.api.book_upload import BookUploadRoute
from app.api.dependencies.auth import Auth, CurrentUser
from app.api.dependencies.session import Session
from app.repositories.recommendations import RecommendationRepository
from app.schemas.common import ErrorResponse, Page, Pagination
from app.schemas.recommendations import FileSource, LibrarySource, RecommendationInfo
from app.services.recommendations import RecommendationService

router = APIRouter(
    prefix="/recommendations", tags=["recommendations"], route_class=BookUploadRoute,
    responses={code: {"model": ErrorResponse} for code in (401, 422)},
)


async def service(session: Session, auth: Auth) -> RecommendationService:
    return RecommendationService(RecommendationRepository(session), auth)


Recommendations = Annotated[RecommendationService, Depends(service)]


@router.post(
    "", status_code=201,
    responses={code: {"model": ErrorResponse} for code in (403, 404, 409, 413)},
)
async def send(
    user: CurrentUser, recommendations: Recommendations, body: LibrarySource | FileSource
) -> RecommendationInfo:
    return await recommendations.send(user, body)


@router.get("/incoming")
async def incoming(
    user: CurrentUser, recommendations: Recommendations,
    query: Annotated[Pagination, Query()],
) -> Page[RecommendationInfo]:
    return await recommendations.incoming(user, query.limit, query.offset)
