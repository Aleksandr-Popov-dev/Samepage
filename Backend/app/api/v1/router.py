from fastapi import APIRouter

from app.api.v1.routers import auth, books, library

router = APIRouter(prefix="/api/v1")
router.include_router(auth.router)
router.include_router(library.router)
router.include_router(books.router)
