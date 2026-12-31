from fastapi import APIRouter

from app.api.v1.routers import auth, books, catalog, friends, library, recommendations, users

router = APIRouter(prefix="/api/v1")
router.include_router(auth.router)
router.include_router(users.router)
router.include_router(library.router)
router.include_router(books.router)
router.include_router(friends.router)
router.include_router(recommendations.router)
router.include_router(catalog.router)
