from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, Query

from app.api.book_upload import BookUploadRoute
from app.api.dependencies.auth import Auth, CurrentUser
from app.api.dependencies.session import Session
from app.domain.book_status import BookStatus
from app.repositories.recommendations import RecommendationRepository
from app.schemas.common import ErrorResponse, Page, Pagination
from app.schemas.recommendations import (
    FileSource, LibrarySource, RecommendationInfo, RecommendationResult,
)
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


answer_errors = {code: {"model": ErrorResponse} for code in (404, 409)}


@router.post("/{recommendation_id}/start", responses=answer_errors)
async def start(
    recommendation_id: UUID, user: CurrentUser, recommendations: Recommendations
) -> RecommendationResult:
    return await recommendations.accept(user, recommendation_id, BookStatus.READING)


@router.post("/{recommendation_id}/postpone", responses=answer_errors)
async def postpone(
    recommendation_id: UUID, user: CurrentUser, recommendations: Recommendations
) -> RecommendationResult:
    return await recommendations.accept(user, recommendation_id, BookStatus.POSTPONED)


@router.post("/{recommendation_id}/reject", responses=answer_errors)
async def reject(
    recommendation_id: UUID, user: CurrentUser, recommendations: Recommendations
) -> RecommendationInfo:
    return await recommendations.reject(user, recommendation_id)
