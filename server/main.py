# Minimal main.py stub for testing
from fastapi import FastAPI

from auth.router import auth_router
from couples.router import couples_router

app = FastAPI()
app.include_router(auth_router)
app.include_router(couples_router)
