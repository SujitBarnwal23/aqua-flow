from app.domain.checksum import deterministic_checksum
from app.domain.generator import GenerationParams, generate_candidate
from app.domain.solver import solve_with_gate


def build_params() -> GenerationParams:
    return GenerationParams(
        bottle_count=8,
        color_count=6,
        entropy_target=0.62,
    )


def test_generation_is_deterministic() -> None:
    params = build_params()

    first = generate_candidate(seed=123456789, params=params, schema_version="1.0")
    second = generate_candidate(seed=123456789, params=params, schema_version="1.0")

    first_checksum = deterministic_checksum(
        seed=123456789,
        schema_version="1.0",
        state=first.state,
        parameters={
            "bottle_count": params.bottle_count,
            "color_count": params.color_count,
            "entropy_target": params.entropy_target,
            "modifier_weights": {
                "hidden": 0,
                "oil": 0,
                "frozen": 0,
                "chameleon": 0,
                "overflow": 0,
            },
        },
    )
    second_checksum = deterministic_checksum(
        seed=123456789,
        schema_version="1.0",
        state=second.state,
        parameters={
            "bottle_count": params.bottle_count,
            "color_count": params.color_count,
            "entropy_target": params.entropy_target,
            "modifier_weights": {
                "hidden": 0,
                "oil": 0,
                "frozen": 0,
                "chameleon": 0,
                "overflow": 0,
            },
        },
    )

    assert first_checksum == second_checksum


def test_solver_gate_returns_solution() -> None:
    params = build_params()
    generated = generate_candidate(seed=987654321, params=params, schema_version="1.0")

    solved = solve_with_gate(generated.state, max_solver_ms=1200)

    assert solved.used in {"BFS", "IDASTAR"}
    assert len(solved.moves) > 0
