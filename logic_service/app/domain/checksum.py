from __future__ import annotations

import hashlib
import json

from app.domain.state import GameState


def deterministic_checksum(
    *,
    seed: int,
    schema_version: str,
    state: GameState,
    parameters: dict,
) -> str:
    payload = {
        "seed": seed,
        "schema_version": schema_version,
        "parameters": parameters,
        "state": state.canonical_data(),
    }
    canonical = json.dumps(payload, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(canonical.encode("utf-8")).hexdigest()
