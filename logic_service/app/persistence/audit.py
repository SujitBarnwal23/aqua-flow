from __future__ import annotations

from dataclasses import dataclass
import json
import os
import sqlite3
import time
import uuid


@dataclass(frozen=True)
class AuditRecord:
    request_id: str
    seed: int
    schema_version: str
    parameters_json: dict
    state_checksum: str
    solver_used: str
    solved: bool
    generation_ms: int


class AuditRepository:
    def __init__(self, db_path: str | None = None) -> None:
        resolved = db_path or os.getenv(
            "AQUAFLOW_AUDIT_DB",
            os.path.join(os.getcwd(), "data", "generated_level_audit.db"),
        )
        self.db_path = resolved
        os.makedirs(os.path.dirname(self.db_path), exist_ok=True)
        self._init_table()

    def _connect(self) -> sqlite3.Connection:
        return sqlite3.connect(self.db_path)

    def _init_table(self) -> None:
        with self._connect() as conn:
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS generated_level_audit (
                    id TEXT PRIMARY KEY,
                    request_id TEXT NOT NULL,
                    seed INTEGER NOT NULL,
                    schema_version TEXT NOT NULL,
                    parameters_json TEXT NOT NULL,
                    state_checksum TEXT NOT NULL,
                    solver_used TEXT NOT NULL CHECK (solver_used IN ('BFS', 'IDASTAR', 'NONE')),
                    solved INTEGER NOT NULL,
                    generation_ms INTEGER NOT NULL,
                    created_at TEXT NOT NULL DEFAULT (datetime('now'))
                );
                """
            )
            conn.execute(
                "CREATE INDEX IF NOT EXISTS idx_generated_level_audit_seed ON generated_level_audit(seed);"
            )

    def write(self, record: AuditRecord) -> None:
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO generated_level_audit (
                    id,
                    request_id,
                    seed,
                    schema_version,
                    parameters_json,
                    state_checksum,
                    solver_used,
                    solved,
                    generation_ms
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    str(uuid.uuid4()),
                    record.request_id,
                    record.seed,
                    record.schema_version,
                    json.dumps(record.parameters_json, sort_keys=True),
                    record.state_checksum,
                    record.solver_used,
                    1 if record.solved else 0,
                    record.generation_ms,
                ),
            )

    def write_with_retry(self, record: AuditRecord, retries: int = 1) -> None:
        attempt = 0
        while True:
            try:
                self.write(record)
                return
            except sqlite3.Error:
                if attempt >= retries:
                    raise
                time.sleep(0.01 * (attempt + 1))
                attempt += 1
