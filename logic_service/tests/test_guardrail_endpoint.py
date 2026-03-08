from fastapi.testclient import TestClient

from app.main import app


client = TestClient(app)


def test_guardrail_validate_clamps_out_of_range_values() -> None:
    response = client.post(
        "/logic/v1/guardrail/validate",
        json={
            "suggested": {
                "bottle_count": 25,
                "color_count": 30,
                "entropy_target": 1.9,
                "modifier_weights": {
                    "hidden": 1.5,
                    "oil": -0.5,
                    "frozen": 0.1,
                },
            }
        },
    )

    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "CLAMPED"
    assert body["safe_params"]["bottle_count"] == 20
    assert body["safe_params"]["color_count"] == 18
    assert body["safe_params"]["entropy_target"] == 1.0
    assert body["safe_params"]["modifier_weights"]["hidden"] == 1.0
    assert body["safe_params"]["modifier_weights"]["oil"] == 0.0


def test_guardrail_validate_rejects_too_many_modifiers() -> None:
    response = client.post(
        "/logic/v1/guardrail/validate",
        json={
            "suggested": {
                "bottle_count": 10,
                "color_count": 8,
                "entropy_target": 0.6,
                "modifier_weights": {
                    "hidden": 0.2,
                    "oil": 0.2,
                    "frozen": 0.2,
                    "chameleon": 0.2,
                },
            }
        },
    )

    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "REJECTED"
    assert body["safe_params"] == {}
    assert body["violations"][0]["reason"] == "TOO_MANY_ENABLED_MODIFIERS"
