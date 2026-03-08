from __future__ import annotations

import logging
import time

from app.domain.checksum import deterministic_checksum
from app.domain.guardrail import GuardrailValidator
from app.domain.generator import GenerationError, GenerationParams, generate_candidate
from app.domain.modifier_rollout import ModifierConfigError, ModifierRolloutConfig
from app.domain.modifiers import ModifierEngine
from app.domain.solver import SolverTimeoutError, solve_with_gate
from app.persistence.audit import AuditRecord, AuditRepository
from app.schemas import (
    GenerateLevelRequest,
    GenerateLevelResponse,
    GenerateLevelWithModifiersRequest,
    GenerateLevelWithModifiersResponse,
    SUPPORTED_SCHEMA_VERSION,
)

logger = logging.getLogger("aquaflow.logic")


class ServiceError(RuntimeError):
    def __init__(self, code: str, message: str) -> None:
        super().__init__(message)
        self.code = code
        self.message = message


class LevelGenerationService:
    def __init__(self, audit_repo: AuditRepository | None = None) -> None:
        self.audit_repo = audit_repo or AuditRepository()
        self.guardrail = GuardrailValidator()

    def generate_level(self, request: GenerateLevelRequest) -> GenerateLevelResponse:
        request_id = str(request.request_id)
        if request.schema_version != SUPPORTED_SCHEMA_VERSION:
            raise ServiceError("SCHEMA_VERSION_UNSUPPORTED", "Unsupported schema_version")

        started = time.perf_counter()
        logger.info(
            "level_generation_started",
            extra={
                "request_id": request_id,
                "seed": request.seed,
                "schema_version": request.schema_version,
            },
        )

        params_dict = {
            "bottle_count": request.difficulty.bottle_count,
            "color_count": request.difficulty.color_count,
            "entropy_target": request.difficulty.entropy_target,
            "modifier_weights": request.difficulty.modifier_weights.model_dump(),
        }
        params = GenerationParams(
            bottle_count=request.difficulty.bottle_count,
            color_count=request.difficulty.color_count,
            entropy_target=request.difficulty.entropy_target,
        )

        max_attempts = 3
        last_error: Exception | None = None

        for attempt in range(max_attempts):
            try:
                candidate = generate_candidate(
                    seed=request.seed,
                    params=params,
                    schema_version=request.schema_version,
                    max_retries=2,
                )

                solver_result = solve_with_gate(
                    candidate.state,
                    max_solver_ms=request.constraints.max_solver_ms,
                )

                checksum = deterministic_checksum(
                    seed=request.seed,
                    schema_version=request.schema_version,
                    state=candidate.state,
                    parameters=params_dict,
                )

                generation_ms = int((time.perf_counter() - started) * 1000)
                self.audit_repo.write_with_retry(
                    AuditRecord(
                        request_id=request_id,
                        seed=request.seed,
                        schema_version=request.schema_version,
                        parameters_json=params_dict,
                        state_checksum=checksum,
                        solver_used=solver_result.used,
                        solved=True,
                        generation_ms=generation_ms,
                    )
                )

                logger.info(
                    "level_generation_completed",
                    extra={
                        "request_id": request_id,
                        "seed": request.seed,
                        "solver_used": solver_result.used,
                        "nodes_expanded": solver_result.nodes_expanded,
                        "solve_ms": solver_result.solve_ms,
                        "generation_ms": generation_ms,
                    },
                )

                state_data = candidate.state.canonical_data()
                return GenerateLevelResponse(
                    request_id=request.request_id,
                    seed=request.seed,
                    schema_version=request.schema_version,
                    state_checksum=checksum,
                    solver={
                        "used": solver_result.used,
                        "solution_length": len(solver_result.moves),
                        "solve_ms": solver_result.solve_ms,
                    },
                    level=state_data,
                )
            except SolverTimeoutError as exc:
                last_error = exc
                logger.error(
                    "solver_timeout",
                    extra={
                        "request_id": request_id,
                        "seed": request.seed,
                        "attempt": attempt,
                    },
                )
                break
            except GenerationError as exc:
                last_error = exc
                logger.warning(
                    "level_generation_retry",
                    extra={
                        "request_id": request_id,
                        "seed": request.seed,
                        "attempt": attempt,
                        "error": str(exc),
                    },
                )
                continue

        generation_ms = int((time.perf_counter() - started) * 1000)
        checksum = ""

        try:
            self.audit_repo.write_with_retry(
                AuditRecord(
                    request_id=request_id,
                    seed=request.seed,
                    schema_version=request.schema_version,
                    parameters_json=params_dict,
                    state_checksum=checksum,
                    solver_used="NONE",
                    solved=False,
                    generation_ms=generation_ms,
                )
            )
        except Exception:
            logger.exception(
                "audit_write_failed",
                extra={
                    "request_id": request_id,
                    "seed": request.seed,
                    "retry_attempt": 1,
                },
            )

        logger.error(
            "level_generation_failed",
            extra={
                "request_id": request_id,
                "seed": request.seed,
                "generation_ms": generation_ms,
                "error": str(last_error) if last_error else "UNKNOWN_ERROR",
            },
        )

        if isinstance(last_error, SolverTimeoutError):
            raise ServiceError("SOLVER_TIMEOUT", "Solver exceeded max_solver_ms")
        raise ServiceError("GENERATION_FAILED", "Unable to generate solvable level")

    def generate_level_with_modifiers(
        self,
        request: GenerateLevelWithModifiersRequest,
    ) -> GenerateLevelWithModifiersResponse:
        if request.schema_version != SUPPORTED_SCHEMA_VERSION:
            raise ServiceError("SCHEMA_VERSION_UNSUPPORTED", "Unsupported schema_version")

        try:
            rollout = ModifierRolloutConfig.load(request.schema_version)
        except ModifierConfigError as exc:
            raise ServiceError("MODIFIER_CONFIG_INVALID", str(exc)) from exc

        engine = ModifierEngine(rollout)
        selection = engine.select_modifiers(
            seed=request.seed,
            player_level=request.player_level,
            allow_mixing=request.modifier_policy.allow_mixing,
            max_modifiers=request.modifier_policy.max_modifiers,
        )

        params_dict = {
            "bottle_count": request.difficulty.bottle_count,
            "color_count": request.difficulty.color_count,
            "entropy_target": request.difficulty.entropy_target,
            "modifier_weights": request.difficulty.modifier_weights.model_dump(),
            "selected_modifiers": list(selection.selected),
        }
        params = GenerationParams(
            bottle_count=request.difficulty.bottle_count,
            color_count=request.difficulty.color_count,
            entropy_target=request.difficulty.entropy_target,
        )

        started = time.perf_counter()
        last_error: Exception | None = None
        max_attempts = 3

        for attempt in range(max_attempts):
            try:
                candidate = generate_candidate(
                    seed=request.seed,
                    params=params,
                    schema_version=request.schema_version,
                    max_retries=2,
                )
                applied = engine.apply_modifiers(
                    state=candidate.state,
                    selected=selection.selected,
                    seed=request.seed,
                )

                solver_result = solve_with_gate(
                    applied.state,
                    max_solver_ms=request.constraints.max_solver_ms,
                )

                checksum = deterministic_checksum(
                    seed=request.seed,
                    schema_version=request.schema_version,
                    state=applied.state,
                    parameters=params_dict,
                )

                generation_ms = int((time.perf_counter() - started) * 1000)
                request_id = f"modifier-{request.seed}-{request.player_level}"
                self.audit_repo.write_with_retry(
                    AuditRecord(
                        request_id=request_id,
                        seed=request.seed,
                        schema_version=request.schema_version,
                        parameters_json=params_dict,
                        state_checksum=checksum,
                        solver_used=solver_result.used,
                        solved=True,
                        generation_ms=generation_ms,
                    )
                )

                logger.info(
                    "modifier.mix_selected",
                    extra={
                        "seed": request.seed,
                        "player_level": request.player_level,
                        "selected": list(selection.selected),
                        "rejected": [
                            {"modifier": name, "reason": reason}
                            for name, reason in selection.rejected
                        ],
                    },
                )

                state_data = applied.state.canonical_data()
                state_data["modifier_metadata"] = applied.metadata
                return GenerateLevelWithModifiersResponse(
                    seed=request.seed,
                    schema_version=request.schema_version,
                    modifiers_selected=list(selection.selected),
                    level=state_data,
                    state_checksum=checksum,
                    solver={
                        "used": solver_result.used,
                        "solution_length": len(solver_result.moves),
                        "solve_ms": solver_result.solve_ms,
                    },
                )
            except (GenerationError, SolverTimeoutError) as exc:
                last_error = exc
                logger.warning(
                    "modifier_generation_retry",
                    extra={
                        "seed": request.seed,
                        "player_level": request.player_level,
                        "attempt": attempt,
                        "error": str(exc),
                    },
                )
                continue

        if isinstance(last_error, SolverTimeoutError):
            raise ServiceError("SOLVER_TIMEOUT", "Solver exceeded max_solver_ms")
        raise ServiceError("GENERATION_FAILED", "Unable to generate solvable modifier level")

    def validate_guardrail(self, suggested: dict) -> dict:
        result = self.guardrail.validate(suggested)
        return {
            "status": result.status,
            "safe_params": result.safe_params,
            "violations": result.violations,
        }
