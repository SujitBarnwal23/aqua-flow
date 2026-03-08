from __future__ import annotations

from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator


SUPPORTED_SCHEMA_VERSION = "1.0"


class ModifierWeights(BaseModel):
    model_config = ConfigDict(extra="forbid")

    hidden: float = Field(ge=0, le=1)
    oil: float = Field(ge=0, le=1)
    frozen: float = Field(ge=0, le=1)
    chameleon: float = Field(ge=0, le=1)
    overflow: float = Field(ge=0, le=1)


class DifficultyRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    bottle_count: int = Field(ge=4, le=20)
    color_count: int = Field(ge=2, le=18)
    entropy_target: float = Field(ge=0, le=1)
    modifier_weights: ModifierWeights

    @field_validator("color_count")
    @classmethod
    def validate_color_count(cls, value: int) -> int:
        if value <= 0:
            raise ValueError("color_count must be > 0")
        return value


class ConstraintRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    max_solver_ms: int = Field(ge=100, le=5000)


class GenerateLevelRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    request_id: UUID
    seed: int = Field(ge=0, le=9223372036854775807)
    schema_version: str
    difficulty: DifficultyRequest
    constraints: ConstraintRequest


class SolverResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    used: str
    solution_length: int
    solve_ms: int


class BottleFlagsResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    locked: bool


class BottleResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id: str
    layers: list[str]
    flags: BottleFlagsResponse


class LevelResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    bottle_capacity: int
    bottles: list[BottleResponse]
    modifiers: list[str]
    modifier_metadata: dict[str, dict] = {}


class GenerateLevelResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    request_id: UUID
    seed: int
    schema_version: str
    state_checksum: str
    solver: SolverResponse
    level: LevelResponse


class ErrorResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    error_code: str
    message: str


class ModifierPolicyRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    allow_mixing: bool = True
    max_modifiers: int = Field(ge=1, le=3)


class GenerateLevelWithModifiersRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    seed: int = Field(ge=0, le=9223372036854775807)
    player_level: int = Field(ge=1, le=100000)
    schema_version: str = SUPPORTED_SCHEMA_VERSION
    difficulty: DifficultyRequest
    modifier_policy: ModifierPolicyRequest
    constraints: ConstraintRequest = ConstraintRequest(max_solver_ms=1200)


class ModifierSelectionResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    modifiers_selected: list[str]
    rejected: list[dict[str, str]] = []


class GenerateLevelWithModifiersResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    seed: int
    schema_version: str
    modifiers_selected: list[str]
    level: LevelResponse
    state_checksum: str
    solver: SolverResponse


class GuardrailValidateRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    suggested: dict


class GuardrailViolationResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    field: str
    reason: str


class GuardrailValidateResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    status: str
    safe_params: dict
    violations: list[GuardrailViolationResponse]
