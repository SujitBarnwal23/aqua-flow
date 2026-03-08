from __future__ import annotations

import logging

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from app.schemas import (
    ErrorResponse,
    GenerateLevelRequest,
    GenerateLevelResponse,
    GenerateLevelWithModifiersRequest,
    GenerateLevelWithModifiersResponse,
    GuardrailValidateRequest,
    GuardrailValidateResponse,
)
from app.service import LevelGenerationService, ServiceError

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(name)s %(message)s",
)

app = FastAPI(title="AquaFlow Logic Service", version="1.0")
service = LevelGenerationService()
MAX_REQUEST_BYTES = 64 * 1024


@app.middleware("http")
async def body_limit_middleware(request: Request, call_next):
    size_header = request.headers.get("content-length")
    if size_header is not None:
        try:
            size = int(size_header)
            if size > MAX_REQUEST_BYTES:
                return JSONResponse(
                    status_code=413,
                    content=ErrorResponse(
                        error_code="REQUEST_TOO_LARGE",
                        message="Request body too large",
                    ).model_dump(),
                )
        except ValueError:
            return JSONResponse(
                status_code=400,
                content=ErrorResponse(
                    error_code="INVALID_CONTENT_LENGTH",
                    message="Invalid Content-Length header",
                ).model_dump(),
            )
    return await call_next(request)


@app.exception_handler(RequestValidationError)
async def validation_exception_handler(_: Request, exc: RequestValidationError):
    return JSONResponse(
        status_code=422,
        content=ErrorResponse(
            error_code="INVALID_REQUEST_SCHEMA",
            message=str(exc),
        ).model_dump(),
    )


@app.exception_handler(ServiceError)
async def service_error_handler(_: Request, exc: ServiceError):
    status = 400
    if exc.code == "SOLVER_TIMEOUT":
        status = 504
    if exc.code == "GENERATION_FAILED":
        status = 500
    return JSONResponse(
        status_code=status,
        content=ErrorResponse(error_code=exc.code, message=exc.message).model_dump(),
    )


@app.get("/healthz")
def healthz() -> dict[str, str]:
    return {"status": "ok"}


@app.post("/logic/v1/generate-level", response_model=GenerateLevelResponse)
def generate_level(payload: GenerateLevelRequest):
    return service.generate_level(payload)


@app.post(
    "/logic/v1/generate-level-with-modifiers",
    response_model=GenerateLevelWithModifiersResponse,
)
def generate_level_with_modifiers(payload: GenerateLevelWithModifiersRequest):
    return service.generate_level_with_modifiers(payload)


@app.post(
    "/logic/v1/guardrail/validate",
    response_model=GuardrailValidateResponse,
)
def guardrail_validate(payload: GuardrailValidateRequest):
    return service.validate_guardrail(payload.suggested)
