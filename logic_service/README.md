# AquaFlow Logic Service (TASK-001)

Stateless Python FastAPI service that:
- Generates deterministic, solvable water-sort levels from seed and difficulty params
- Validates solvability with BFS, falling back to IDA* when expansion thresholds are exceeded
- Returns canonical state + deterministic checksum
- Persists generation audit records

## Run

```bash
pip install -e .[dev]
uvicorn app.main:app --reload --port 8001
```

## Endpoint

`POST /logic/v1/generate-level`

`POST /logic/v1/generate-level-with-modifiers`

See `TASK.md` for full contract details.

## Notes

- Determinism contract: same `seed + parameters + schema_version` returns identical checksum.
- Request payload is strictly validated (`extra=forbid`).
- Request body limit enforced to 64KB.
- Audit records written to SQLite path from `AQUAFLOW_AUDIT_DB` or default `./data/generated_level_audit.db`.
- Modifier rollout config is loaded from `logic_service/config/modifier_rollout_1.0.json` with optional integrity guard via `MODIFIER_CONFIG_SHA256`.
