from pathlib import Path

from fastapi.testclient import TestClient

from app.main import app
from app.persistence.audit import AuditRepository
from app.service import LevelGenerationService


def _payload() -> dict:
    return {
        "request_id": "6c4ea6db-cce0-4d19-9f9d-6f8a6f9f6ad9",
        "seed": 123456789,
        "schema_version": "1.0",
        "difficulty": {
            "bottle_count": 8,
            "color_count": 6,
            "entropy_target": 0.62,
            "modifier_weights": {
                "hidden": 0,
                "oil": 0,
                "frozen": 0,
                "chameleon": 0,
                "overflow": 0,
            },
        },
        "constraints": {
            "max_solver_ms": 1200,
        },
    }


def test_generate_level_contract_success(tmp_path: Path) -> None:
    import app.main as main_module

    main_module.service = LevelGenerationService(
        AuditRepository(db_path=str(tmp_path / "audit.db"))
    )
    client = TestClient(app)

    response = client.post("/logic/v1/generate-level", json=_payload())

    assert response.status_code == 200
    body = response.json()
    assert body["request_id"] == "6c4ea6db-cce0-4d19-9f9d-6f8a6f9f6ad9"
    assert body["solver"]["used"] in {"BFS", "IDASTAR"}
    assert isinstance(body["state_checksum"], str)
    assert len(body["state_checksum"]) == 64
    assert "level" in body
    assert isinstance(body["level"]["bottles"], list)


def test_generate_level_rejects_unknown_modifier_key() -> None:
    client = TestClient(app)
    payload = _payload()
    payload["difficulty"]["modifier_weights"]["unknown"] = 0.1

    response = client.post("/logic/v1/generate-level", json=payload)

    assert response.status_code == 422
    assert response.json()["error_code"] == "INVALID_REQUEST_SCHEMA"


def test_generate_level_rejects_schema_version() -> None:
    client = TestClient(app)
    payload = _payload()
    payload["schema_version"] = "9.9"

    response = client.post("/logic/v1/generate-level", json=payload)

    assert response.status_code == 400
    assert response.json()["error_code"] == "SCHEMA_VERSION_UNSUPPORTED"
