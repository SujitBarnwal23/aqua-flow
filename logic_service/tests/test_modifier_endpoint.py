from pathlib import Path

from fastapi.testclient import TestClient

from app.main import app
from app.persistence.audit import AuditRepository
from app.service import LevelGenerationService


def _payload() -> dict:
    return {
        "seed": 24680,
        "player_level": 180,
        "schema_version": "1.0",
        "difficulty": {
            "bottle_count": 10,
            "color_count": 7,
            "entropy_target": 0.71,
            "modifier_weights": {
                "hidden": 0.2,
                "oil": 0.2,
                "frozen": 0.2,
                "chameleon": 0.2,
                "overflow": 0.2,
            },
        },
        "modifier_policy": {
            "allow_mixing": True,
            "max_modifiers": 3,
        },
        "constraints": {"max_solver_ms": 1200},
    }


def test_generate_level_with_modifiers_contract(tmp_path: Path) -> None:
    import app.main as main_module

    main_module.service = LevelGenerationService(
        AuditRepository(db_path=str(tmp_path / "audit.db"))
    )
    client = TestClient(app)

    response = client.post("/logic/v1/generate-level-with-modifiers", json=_payload())

    assert response.status_code == 200
    body = response.json()
    assert body["seed"] == 24680
    assert body["solver"]["used"] in {"BFS", "IDASTAR"}
    assert len(body["state_checksum"]) == 64
    assert len(body["modifiers_selected"]) <= 3
    assert "modifier_metadata" in body["level"]


def test_generate_level_with_modifiers_rejects_unknown_modifier_field() -> None:
    client = TestClient(app)
    payload = _payload()
    payload["modifier_policy"]["unknown"] = True

    response = client.post("/logic/v1/generate-level-with-modifiers", json=payload)

    assert response.status_code == 422
    assert response.json()["error_code"] == "INVALID_REQUEST_SCHEMA"
