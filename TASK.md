# PROJECT EXECUTION TASK BACKLOG

## EXECUTION PROGRESS (ITERATIVE)
- 2026-03-08: TASK-001 completed in `logic_service/` with deterministic generator + BFS/IDA* solver gate + FastAPI contract + audit persistence + tests.
- 2026-03-08: TASK-002 completed in `api_gateway/` with Fastify auth/session gateway, refresh rotation + reuse detection, level orchestration, idempotency/rate limiting middleware, Prisma schema, and automated tests.
- 2026-03-08: TASK-003 completed in `mobile_client/` with deterministic Dart gameplay core (state model + reducer + validator mirror + undo/redo + win resolver + Riverpod controller) and passing tests.
- 2026-03-08: TASK-004 completed in `logic_service/` with modifier rollout config, deterministic mixer, 5 modifier rule handlers, `/logic/v1/generate-level-with-modifiers` endpoint, and passing tests.
- 2026-03-08: TASK-005 completed in `mobile_client/` with modifier rendering adapters, transition profile planner, capability resolver, haptic mapping/dispatcher, Riverpod providers, and passing tests.
- 2026-03-08: TASK-006 baseline completed across `api_gateway/` + `logic_service/` with telemetry batch ingest, profile assignment + DDA suggestion endpoint, strict JSON parse path, privacy validator, and Python guardrail clamp/reject endpoint.
- 2026-03-08: TASK-007 baseline completed in `mobile_client/` with encrypted offline sync queue, retry/dead-letter behavior, read-through cache TTL/schema rules, and conflict resolution tests.
- 2026-03-08: TASK-008 baseline completed in `api_gateway/` with weekly tournament manifest route, deterministic week/seed generation, score submission/ranking, and replay endpoint integration support.
- 2026-03-08: TASK-009 baseline completed in `api_gateway/` with economy spend endpoint, ledger-style idempotent debits, and mock IAP validation + grant flow.
- 2026-03-08: TASK-010 baseline completed in `mobile_client/` with adaptive performance profiles, frame-time degradation/recovery logic, and thermal/battery-aware tier selection.
- 2026-03-08: TASK-011 baseline completed with structured observability artifacts (`observability/`), request trace logging hooks, and local Prometheus/Grafana compose configuration.
- 2026-03-08: TASK-012 baseline completed in `api_gateway/` with telemetry PII rejection, anti-cheat replay verification, security headers middleware, and tightened endpoint rate-limit scopes.
- 2026-03-08: TASK-013 baseline completed with containerization (`logic_service/Dockerfile`, `api_gateway/Dockerfile`), Kubernetes manifests, smoke-load script, CI workflow, and release gate script.

## BACKLOG UPDATE (2026-03-08)
- Ads are removed from product scope.
- Deployment/readiness remains in primary delivery scope; launch is not blocked by AI personalization.
- AI-driven DDA/profiling is deferred to post-launch stages.
- Modifier unlock levels and compatible combinations must be controlled by explicit versioned configuration.

## TASK-001: Deterministic Puzzle Logic Service (Generator + Solver)

### 1. Objective
Build a stateless Python FastAPI service that generates solvable water-sort levels deterministically using reverse simulation and validates solvability with BFS/IDA* before returning a level.

### 2. Scope
**Included**
- Canonical puzzle state model (bottles, layers, capacity, colors, modifiers placeholder fields).
- Reverse-simulation generation with seeded deterministic output.
- BFS solver and IDA* fallback solver.
- Solvability gate: unsolved/invalid generations never leave service.
- Deterministic checksum for generated state.

**Excluded**
- Player profile adaptation logic (covered in TASK-006).
- API gateway auth/session handling (covered in TASK-002).
- Client-side rendering behavior (covered in TASK-003/TASK-005).

### 3. Technical Context
**Relevant PRD Sections**: 2, 4.1, 7.3, 8, 9 (latency), 10 Phase 2.
**Dependencies**: none.
**Required Prior Tasks**: none.

### 4. Architecture / Design Constraints
- Runtime/framework: Python + FastAPI.
- Service must be stateless (horizontal scaling requirement).
- Generator is source of truth for validity; external AI inputs may only supply parameters.
- Determinism contract: same `seed + parameters + schema_version` returns byte-equivalent canonical state.

### 5. Data Contracts
**Database Schema**
```sql
CREATE TABLE generated_level_audit (
	id UUID PRIMARY KEY,
	request_id UUID NOT NULL,
	seed BIGINT NOT NULL,
	schema_version TEXT NOT NULL,
	parameters_json JSONB NOT NULL,
	state_checksum TEXT NOT NULL,
	solver_used TEXT NOT NULL CHECK (solver_used IN ('BFS','IDASTAR')),
	solved BOOLEAN NOT NULL,
	generation_ms INT NOT NULL,
	created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_generated_level_audit_seed ON generated_level_audit(seed);
```

**API Contracts**
`POST /logic/v1/generate-level`
Request:
```json
{
	"request_id": "uuid",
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
			"overflow": 0
		}
	},
	"constraints": {
		"max_solver_ms": 1200
	}
}
```
Response:
```json
{
	"request_id": "uuid",
	"seed": 123456789,
	"schema_version": "1.0",
	"state_checksum": "sha256-hex",
	"solver": {
		"used": "BFS",
		"solution_length": 41,
		"solve_ms": 143
	},
	"level": {
		"bottle_capacity": 4,
		"bottles": [
			{"id": "B1", "layers": ["RED", "BLUE", "GREEN", "YELLOW"], "flags": {"locked": false}},
			{"id": "B2", "layers": [], "flags": {"locked": false}}
		],
		"modifiers": []
	}
}
```

**Event Schema**
```json
{
	"event_name": "level.generated",
	"request_id": "uuid",
	"seed": 123456789,
	"schema_version": "1.0",
	"solver_used": "BFS",
	"generation_ms": 480,
	"solved": true,
	"state_checksum": "sha256-hex",
	"timestamp": "2026-03-02T00:00:00Z"
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-001-A: Implement canonical state model
**Description:** Create immutable in-memory model for bottles/layers/capacity and move rules.
**Implementation Requirements:** Define serialization order for deterministic checksum.
**Edge Cases:** Empty bottle, full bottle, invalid color token, zero-capacity input.
**Logging Requirements:** Log rule validation failures with `request_id` and move index.
**Security Requirements:** Reject malformed payloads and oversize arrays.
**Performance Constraints:** Rule validation p95 < 1ms per move.
**Acceptance Criteria:** 100% rule matrix tests pass.

#### SUBTASK-001-B: Build reverse-simulation generator
**Description:** Generate from solved board via N reverse pours.
**Implementation Requirements:** Seeded PRNG only; no wall-clock/random-device entropy.
**Edge Cases:** Generator loops without entropy gain, duplicate states, dead-end generation.
**Logging Requirements:** Emit entropy progression and retry count.
**Security Requirements:** Enforce numeric bounds for generator parameters.
**Performance Constraints:** Generation phase p95 < 700ms (excluding solver).
**Acceptance Criteria:** Same seed+params returns identical state checksum.

#### SUBTASK-001-C: Implement BFS + IDA* solver gate
**Description:** Verify at least one valid solution path.
**Implementation Requirements:** BFS default; IDA* fallback when node expansion threshold exceeded.
**Edge Cases:** Extremely branching states, timeout boundary, unsolvable candidate.
**Logging Requirements:** Emit solver type, nodes expanded, solve time.
**Security Requirements:** Timeout and recursion depth safeguards.
**Performance Constraints:** Total generate+solve p95 < 1500ms.
**Acceptance Criteria:** No response returns with `solved=false`.

#### SUBTASK-001-D: Expose FastAPI endpoint and contract validation
**Description:** Implement `/logic/v1/generate-level` with strict schema validation.
**Implementation Requirements:** Return explicit error codes for invalid input/timeouts.
**Edge Cases:** Missing fields, unsupported schema version, unknown modifier keys.
**Logging Requirements:** Request/response status with trace ID.
**Security Requirements:** JSON schema validation and body-size limits.
**Performance Constraints:** Endpoint overhead p95 < 50ms over generation runtime.
**Acceptance Criteria:** OpenAPI contract tests pass.

#### SUBTASK-001-E: Add deterministic audit persistence
**Description:** Persist generation audit record with checksum and solver metadata.
**Implementation Requirements:** Write audit for success/failure paths.
**Edge Cases:** DB unavailable, duplicate request ID, partial transaction failure.
**Logging Requirements:** Structured log for persistence failure with retry attempt.
**Security Requirements:** No raw player PII in audit payload.
**Performance Constraints:** Audit write p95 < 25ms.
**Acceptance Criteria:** Audit record exists for 100% of generation attempts.

### 7. Testing Requirements
**Unit tests required:** Move legality matrix, entropy progression, solver correctness.
**Integration tests required:** Endpoint contract + DB audit write path.
**Property-based tests required:** Volume conservation, deterministic replay, no invalid tokens emitted.
**Coverage target:** >= 90% line, >= 90% branch.
**Failure scenarios to test:** Solver timeout, unsolvable generation candidate, invalid request schema.

### 8. Observability
**Logs to emit:** `level_generation_started`, `level_generation_completed`, `level_generation_failed`, `solver_timeout`.
**Metrics to track:** `generation_latency_ms`, `solver_latency_ms`, `solver_nodes_expanded`, `generation_success_rate`.
**Alerts (if needed):** Trigger when `generation_success_rate < 99%` over 5 minutes or `p95 > 1500ms`.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## TASK-002: Backend API Gateway, Auth, and Session Security

### 1. Objective
Implement Node.js TypeScript REST gateway for sign-in, JWT session lifecycle, and orchestration to logic service.

### 2. Scope
**Included**
- Apple Sign-In and Google Sign-In token verification.
- JWT access/refresh issuance with rotation and reuse detection.
- Level request endpoint that calls logic service.
- Rate limiting and idempotency middleware.

**Excluded**
- Telemetry ingestion/profile inference (TASK-006).
- Economy APIs (TASK-009).

### 3. Technical Context
**Relevant PRD Sections:** 7.2, 8 (cloud save/auth), 9 (latency), 10 Phase 2.
**Dependencies:** TASK-001.
**Required Prior Tasks:** TASK-001.

### 4. Architecture / Design Constraints
- Runtime/framework: Node.js + TypeScript + Fastify + Prisma.
- Auth strategy: Apple/Google identity -> internal user -> JWT session tokens.
- JWT algorithm: RS256, key rotation supported.
- Service boundary: gateway never bypasses logic-service solvability guarantee.

### 5. Data Contracts
**Database Schema**
```sql
CREATE TABLE users (
	id UUID PRIMARY KEY,
	created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE auth_identities (
	id UUID PRIMARY KEY,
	user_id UUID NOT NULL REFERENCES users(id),
	provider TEXT NOT NULL CHECK (provider IN ('APPLE','GOOGLE')),
	provider_subject TEXT NOT NULL,
	created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
	UNIQUE(provider, provider_subject)
);

CREATE TABLE sessions (
	id UUID PRIMARY KEY,
	user_id UUID NOT NULL REFERENCES users(id),
	refresh_jti TEXT NOT NULL UNIQUE,
	revoked BOOLEAN NOT NULL DEFAULT FALSE,
	expires_at TIMESTAMPTZ NOT NULL,
	created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

**API Contracts**
`POST /api/v1/auth/signin`
Request:
```json
{
	"provider": "APPLE",
	"id_token": "jwt"
}
```
Response:
```json
{
	"user_id": "uuid",
	"access_token": "jwt",
	"refresh_token": "jwt",
	"expires_in": 900
}
```

`POST /api/v1/auth/refresh`
Request:
```json
{
	"refresh_token": "jwt"
}
```
Response:
```json
{
	"access_token": "jwt",
	"refresh_token": "jwt",
	"expires_in": 900
}
```

`POST /api/v1/levels/request`
Request:
```json
{
	"request_id": "uuid",
	"seed": 123456789,
	"difficulty_profile": "DEFAULT"
}
```
Response:
```json
{
	"request_id": "uuid",
	"state_checksum": "sha256-hex",
	"level": {}
}
```

**Event Schema**
```json
{
	"event_name": "auth.refresh_reuse_detected",
	"user_id": "uuid",
	"session_id": "uuid",
	"ip_hash": "sha256-hex",
	"timestamp": "2026-03-02T00:00:00Z"
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-002-A: Implement provider token verification
**Description:** Verify Apple/Google ID tokens and normalize provider claims.
**Implementation Requirements:** Validate issuer, audience, expiry, signature.
**Edge Cases:** Expired token, bad signature, unknown audience.
**Logging Requirements:** Auth failure reason code (no token body logging).
**Security Requirements:** Fail closed on provider key fetch errors.
**Performance Constraints:** Verification p95 < 120ms.
**Acceptance Criteria:** Invalid tokens return 401 with deterministic error codes.

#### SUBTASK-002-B: Implement JWT issuance and refresh rotation
**Description:** Issue RS256 access/refresh tokens; rotate refresh token on every use.
**Implementation Requirements:** Revoke prior refresh token atomically.
**Edge Cases:** Replay of old refresh token, concurrent refresh race.
**Logging Requirements:** Session created/rotated/revoked logs.
**Security Requirements:** Reuse detection revokes full session immediately.
**Performance Constraints:** Refresh endpoint p95 < 100ms.
**Acceptance Criteria:** Replayed refresh token cannot mint new access token.

#### SUBTASK-002-C: Implement level orchestration endpoint
**Description:** Proxy validated request to logic service and return canonical response.
**Implementation Requirements:** Propagate trace ID, enforce request timeout.
**Edge Cases:** Logic service timeout/5xx, checksum missing, malformed payload.
**Logging Requirements:** Upstream latency and response status.
**Security Requirements:** JWT required; user-scoped rate limit.
**Performance Constraints:** Gateway overhead p95 < 40ms.
**Acceptance Criteria:** Valid response always includes `state_checksum`.

#### SUBTASK-002-D: Add idempotency and rate limiting middleware
**Description:** Prevent duplicate writes and abuse spikes.
**Implementation Requirements:** `Idempotency-Key` for mutating endpoints.
**Edge Cases:** Key reuse with different body, Redis outage.
**Logging Requirements:** Idempotency replay hit/miss and 429 emits.
**Security Requirements:** IP + user-based throttling.
**Performance Constraints:** Middleware overhead p95 < 10ms.
**Acceptance Criteria:** Duplicate mutating requests do not duplicate side effects.

### 7. Testing Requirements
**Unit tests required:** token verification, JWT rotation logic, middleware behavior.
**Integration tests required:** auth endpoints + logic-service orchestration.
**Property-based tests required:** idempotency key collision resilience.
**Coverage target:** >= 90% line, >= 85% branch.
**Failure scenarios to test:** provider outage, refresh replay, upstream timeout.

### 8. Observability
**Logs to emit:** `signin_attempt`, `signin_failed`, `refresh_rotated`, `refresh_replay_blocked`, `level_request_upstream_error`.
**Metrics to track:** `auth_success_rate`, `refresh_replay_count`, `level_request_latency_ms`, `rate_limit_hits`.
**Alerts (if needed):** `auth_success_rate < 95%` for 10m, `refresh_replay_count` spike > baseline x3.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## TASK-003: Mobile Core Gameplay Engine (State + Undo/Redo + Move Validation)

### 1. Objective
Deliver Flutter/Flame core gameplay loop with deterministic state transitions, strict move validation, and flawless undo/redo behavior.

### 2. Scope
**Included**
- Tap source/destination interaction loop.
- Move legality enforcement.
- Undo/redo stack behavior with checksum verification.
- Win-condition detection (all colors isolated).

**Excluded**
- Advanced modifiers rendering/rules (TASK-004/TASK-005).
- Tournament/economy UI (TASK-008/TASK-009).

### 3. Technical Context
**Relevant PRD Sections:** 2, 5 (state management), 7.1, 10 Phase 2/3.
**Dependencies:** TASK-001, TASK-002.
**Required Prior Tasks:** TASK-001, TASK-002.

### 4. Architecture / Design Constraints
- Flutter + Flame runtime.
- Riverpod for game state management.
- Client validator must follow server rule specification exactly.
- State transitions must be replayable and deterministic.

### 5. Data Contracts
**Database Schema**
```sql
CREATE TABLE local_move_history (
	id INTEGER PRIMARY KEY AUTOINCREMENT,
	level_seed INTEGER NOT NULL,
	move_index INTEGER NOT NULL,
	from_bottle TEXT NOT NULL,
	to_bottle TEXT NOT NULL,
	state_checksum TEXT NOT NULL,
	created_at TEXT NOT NULL
);
```

**API Contracts**
`POST /api/v1/gameplay/validate-move` (optional debug parity endpoint)
Request:
```json
{
	"seed": 123456789,
	"state_checksum": "sha256-hex",
	"from_bottle": "B1",
	"to_bottle": "B2"
}
```
Response:
```json
{
	"legal": true,
	"reason_code": "OK"
}
```

**Event Schema**
```json
{
	"event_name": "move.applied",
	"user_id": "uuid",
	"seed": 123456789,
	"move_index": 17,
	"state_checksum": "sha256-hex",
	"timestamp": "2026-03-02T00:00:00Z"
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-003-A: Implement immutable state model and reducer
**Description:** Build Riverpod state containers and command reducer for move operations.
**Implementation Requirements:** Every applied command produces new checksum.
**Edge Cases:** Tap same bottle twice, move from empty source, move into full target.
**Logging Requirements:** Debug log command type + checksum delta.
**Security Requirements:** Prevent client-side mutation bypass APIs.
**Performance Constraints:** State update p95 < 2ms.
**Acceptance Criteria:** Reducer replay yields identical checksums.

#### SUBTASK-003-B: Implement move legality validator mirror
**Description:** Mirror server legality rules in Dart.
**Implementation Requirements:** Shared JSON rule spec loaded at runtime/versioned.
**Edge Cases:** Unknown color enum, mismatched capacity, stale checksum.
**Logging Requirements:** Log parity mismatch when debug endpoint enabled.
**Security Requirements:** Validator mismatch must not alter server authority.
**Performance Constraints:** Validation p95 < 1ms.
**Acceptance Criteria:** Parity mismatch rate <= 0.1% in test corpus.

#### SUBTASK-003-C: Implement undo/redo stack engine
**Description:** Add bounded history with redo invalidation on new branch.
**Implementation Requirements:** Undo and redo update checksum and move index deterministically.
**Edge Cases:** Undo at index 0, redo after branch change, history capacity overflow.
**Logging Requirements:** Emit `undo_applied`/`redo_applied` with index.
**Security Requirements:** No trust boundary impact (client-only).
**Performance Constraints:** Undo/redo p95 < 2ms.
**Acceptance Criteria:** 1,000 move/undo/redo cycles complete with zero checksum drift.

#### SUBTASK-003-D: Implement win-condition resolver
**Description:** Detect solved board state and transition to completion state.
**Implementation Requirements:** Win only when each non-empty bottle contains single color and full stack.
**Edge Cases:** Partially filled mono-color bottles, empty bottles, modifier-disabled states.
**Logging Requirements:** Emit `level_completed` with move count.
**Security Requirements:** Completion submission validated server-side later.
**Performance Constraints:** Win check p95 < 1ms.
**Acceptance Criteria:** Win detection tests pass across 500 fixtures.

### 7. Testing Requirements
**Unit tests required:** reducer, validator mirror, undo/redo, win-condition.
**Integration tests required:** parity tests against server rule corpus.
**Property-based tests required:** checksum invariants under random valid move sequences.
**Coverage target:** >= 92% line, >= 90% branch.
**Failure scenarios to test:** parity mismatch, corrupted local history, invalid taps.

### 8. Observability
**Logs to emit:** `move_rejected`, `undo_applied`, `redo_applied`, `level_completed`.
**Metrics to track:** `illegal_move_rate`, `undo_rate`, `redo_rate`, `time_to_first_move_ms`.
**Alerts (if needed):** Alert when parity mismatch > 0.1% daily.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## TASK-004: Advanced Modifier Rules + Mixer in Logic Service

### 1. Objective
Implement all 5 advanced modifiers and deterministic mixer logic with milestone gating and combinational compatibility validation.

### 2. Scope
**Included**
- Hidden Layers.
- Oil & Water displacement.
- Frozen Flasks with condition unlock.
- Chameleon layer color shift by move count.
- Overflow linked bottles bottom-fill coupling.
- Milestone unlock and mixed combinations via externalized config.

**Excluded**
- Client visual effects (TASK-005).
- Player profile personalization policy (TASK-006).

### 3. Technical Context
**Relevant PRD Sections:** 3.1, 3.2, 4.1, 10 Phase 4.
**Dependencies:** TASK-001.
**Required Prior Tasks:** TASK-001.

### 4. Architecture / Design Constraints
- Modifier outcomes must remain solver-valid under deterministic execution.
- Mixer must consult compatibility matrix; invalid combos rejected before generation.
- Chameleon transitions depend only on move index and deterministic seed.

### 5. Data Contracts
**Database Schema**
```sql
CREATE TABLE modifier_compatibility (
	id UUID PRIMARY KEY,
	schema_version TEXT NOT NULL,
	modifier_a TEXT NOT NULL,
	modifier_b TEXT NOT NULL,
	compatible BOOLEAN NOT NULL,
	reason_code TEXT NOT NULL,
	UNIQUE(schema_version, modifier_a, modifier_b)
);
```

**API Contracts**
`POST /logic/v1/generate-level-with-modifiers`
Request:
```json
{
	"seed": 24680,
	"player_level": 180,
	"difficulty": {
		"bottle_count": 10,
		"color_count": 7,
		"entropy_target": 0.71
	},
	"modifier_policy": {
		"allow_mixing": true,
		"max_modifiers": 3
	}
}
```
Response:
```json
{
	"seed": 24680,
	"modifiers_selected": ["HIDDEN", "FROZEN", "OVERFLOW"],
	"level": {},
	"state_checksum": "sha256-hex",
	"solver": {"used": "IDASTAR", "solution_length": 57}
}
```

**Event Schema**
```json
{
	"event_name": "modifier.mix_selected",
	"seed": 24680,
	"player_level": 180,
	"selected": ["HIDDEN", "FROZEN", "OVERFLOW"],
	"rejected": ["CHAMELEON"],
	"timestamp": "2026-03-02T00:00:00Z"
}
```

**Modifier Rollout Config (Versioned)**
```json
{
	"schema_version": "1.0",
	"unlock_levels": {
		"HIDDEN": 50,
		"OIL": 80,
		"FROZEN": 100,
		"CHAMELEON": 130,
		"OVERFLOW": 150
	},
	"mixing": {
		"enabled_level": 150,
		"max_modifiers": 3,
		"compatible_pairs": [["HIDDEN", "FROZEN"], ["HIDDEN", "OVERFLOW"], ["FROZEN", "OVERFLOW"]]
	}
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-004-A: Implement Hidden Layers rule
**Description:** Only top layer visible; lower layers revealed on removal.
**Implementation Requirements:** Visibility map tied to stack index.
**Edge Cases:** Emptying bottle entirely, chained reveals after multi-pour.
**Logging Requirements:** Emit reveal transitions for debug traces.
**Security Requirements:** None beyond schema validation.
**Performance Constraints:** Visibility recompute p95 < 1ms.
**Acceptance Criteria:** Hidden reveal behavior matches fixture set.

#### SUBTASK-004-B: Implement Oil displacement rule
**Description:** Standard liquid poured onto oil is displaced; oil moves to top.
**Implementation Requirements:** Displacement processed atomically within one move.
**Edge Cases:** Multiple oil layers, oil into empty bottle, oil atop oil.
**Logging Requirements:** Emit displacement before/after layer order.
**Security Requirements:** Reject illegal oil state mutations.
**Performance Constraints:** Rule application p95 < 1ms.
**Acceptance Criteria:** All displacement invariants pass tests.

#### SUBTASK-004-C: Implement Frozen lock/unlock evaluator
**Description:** Locked bottles reject pour in/out until board condition met.
**Implementation Requirements:** Condition DSL: `CLEAR_COLORS >= N`.
**Edge Cases:** Condition met mid-turn, multiple locks unlocking same move.
**Logging Requirements:** Emit unlock event with condition snapshot.
**Security Requirements:** Condition evaluator must be bounded and non-Turing-complete.
**Performance Constraints:** Condition eval p95 < 1ms.
**Acceptance Criteria:** Locked interactions blocked until exact unlock condition.

#### SUBTASK-004-D: Implement Chameleon + Overflow rules
**Description:** Chameleon color rotates every X moves; overflow links fill secondary bottle from bottom.
**Implementation Requirements:** Chameleon seeded cycle table; overflow pair mapping validated.
**Edge Cases:** Cycle rollover, simultaneous overflow to full bottle, self-link prevention.
**Logging Requirements:** Emit cycle state and overflow side-effect per move.
**Security Requirements:** Reject invalid link graph (cycles > 2 nodes).
**Performance Constraints:** Combined modifier application p95 < 2ms.
**Acceptance Criteria:** Deterministic replay holds across 1,000 mixed moves.

#### SUBTASK-004-E: Implement milestone gating + compatibility mixer
**Description:** Gate modifier availability at milestones and post-150 mix by compatibility.
**Implementation Requirements:** Externalized, versioned config for unlock thresholds and compatible combinations (no code change required for threshold tuning).
**Edge Cases:** Level exactly at threshold, incompatible random draw, no valid combo.
**Logging Requirements:** Emit selected and rejected candidates with reason code.
**Security Requirements:** Config integrity checksum validation.
**Performance Constraints:** Selection p95 < 5ms.
**Acceptance Criteria:** Mixer never emits incompatible combo; threshold updates via config change are reflected without redeploy.

### 7. Testing Requirements
**Unit tests required:** each modifier rule and compatibility matrix checks.
**Integration tests required:** generate+solve path with 1,2,3 modifier combinations.
**Property-based tests required:** determinism across seeds and move indices.
**Coverage target:** >= 92% line, >= 90% branch.
**Failure scenarios to test:** incompatible combos, unlock logic race, overflow overfill.

### 8. Observability
**Logs to emit:** `modifier_applied`, `modifier_rejected`, `frozen_unlocked`, `overflow_applied`.
**Metrics to track:** `modifier_selection_rate`, `modifier_rejection_rate`, `mixed_level_solve_latency_ms`.
**Alerts (if needed):** Alert when mixed-level unsolvable rate > 0.1%.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## TASK-005: Modifier-Capable Client Runtime, Visual Fidelity, and Haptics

### 1. Objective
Implement client-side gameplay/runtime support for all modifier interactions, premium transitions, and distinct tactile feedback mapping.

### 2. Scope
**Included**
- Flutter/Flame handling for modifier states from server payload.
- Rive transitions and shared-element style navigation.
- Distinct haptic patterns for pour/click/invalid/success/ice-shatter.

**Excluded**
- Rule authority (server remains source of truth).
- Economy store UI (TASK-009).

### 3. Technical Context
**Relevant PRD Sections:** 1 (aesthetics), 3, 6 (tactile quality), 7.1, 10 Phase 3/4.
**Dependencies:** TASK-003, TASK-004.
**Required Prior Tasks:** TASK-003, TASK-004.

### 4. Architecture / Design Constraints
- Runtime: Flutter + Flame + Rive.
- Rendering: Impeller with fallback path toggles (heavy/light rendering modes).
- Haptics: Core Haptics (iOS) + Android Vibration APIs via plugin/channel.

### 5. Data Contracts
**Database Schema**
```sql
CREATE TABLE local_haptic_profile (
	id INTEGER PRIMARY KEY AUTOINCREMENT,
	event_name TEXT NOT NULL,
	pattern_id TEXT NOT NULL,
	enabled INTEGER NOT NULL DEFAULT 1,
	updated_at TEXT NOT NULL
);
```

**API Contracts**
`POST /api/v1/client/capabilities`
Request:
```json
{
	"device_ram_gb": 2,
	"supports_impeller": true,
	"supports_core_haptics": false,
	"platform": "ANDROID"
}
```
Response:
```json
{
	"render_mode": "LIGHT",
	"effects_profile": "MOBILE_LOW_RAM",
	"haptic_profile": "ANDROID_STANDARD"
}
```

**Event Schema**
```json
{
	"event_name": "haptic.triggered",
	"pattern_id": "ICE_SHATTER_V1",
	"platform": "IOS",
	"success": true,
	"timestamp": "2026-03-02T00:00:00Z"
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-005-A: Implement modifier rendering adapters
**Description:** Map server modifier payloads to client visual states.
**Implementation Requirements:** No local inferred state beyond explicit payload.
**Edge Cases:** Unknown modifier enum, partial modifier payload, stale state.
**Logging Requirements:** Emit adapter failure with payload version.
**Security Requirements:** Ignore unsupported fields safely.
**Performance Constraints:** Per-frame overhead < 1ms.
**Acceptance Criteria:** All 5 modifiers render without crash in fixture replay.

#### SUBTASK-005-B: Implement Rive transition set
**Description:** Home -> level -> completion transitions with fixed timing budget.
**Implementation Requirements:** Fallback to simpler transition on low profile.
**Edge Cases:** Interruption by app backgrounding, slow device frame drops.
**Logging Requirements:** Transition start/end duration logs.
**Security Requirements:** None.
**Performance Constraints:** Transition jank frames < 2%.
**Acceptance Criteria:** Transition tests meet frame budget on reference devices.

#### SUBTASK-005-C: Implement haptic mapping matrix
**Description:** Distinct tactile patterns for every interaction category.
**Implementation Requirements:** Use per-platform profile table; honor OS-level disabled haptics.
**Edge Cases:** API unavailable, permission denied, disabled system haptics.
**Logging Requirements:** Emit success/failure by event type.
**Security Requirements:** No PII in haptic logs.
**Performance Constraints:** Trigger overhead < 10ms.
**Acceptance Criteria:** Device matrix validates unique pattern per interaction class.

### 7. Testing Requirements
**Unit tests required:** modifier adapter mapping, haptic dispatch mapping.
**Integration tests required:** fixture replay for all modifiers with transitions.
**Property-based tests required:** none required.
**Coverage target:** >= 85% line, >= 80% branch.
**Failure scenarios to test:** missing capability response, unsupported haptic API, stale modifier payload.

### 8. Observability
**Logs to emit:** `modifier_render_applied`, `transition_completed`, `haptic_trigger_failed`.
**Metrics to track:** `render_mode_distribution`, `transition_jank_rate`, `haptic_failure_rate`.
**Alerts (if needed):** Alert when `haptic_failure_rate > 5%` for a platform version.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## TASK-006: Telemetry Pipeline + Player Profiling + DDA Orchestration (Post-Launch Optional)

### 1. Objective
Build post-launch telemetry ingestion, profile classification, GPT-assisted parameter suggestion, and deterministic guardrail validation for adaptive difficulty.

### 2. Scope
**Included**
- Telemetry vectors: time-to-first-move, total time, undo rate, reset rate, optimal path deviation.
- Batch ingest API and aggregation workers.
- Profile classifier (Sprinter/Relaxer/Struggler) using rules + LLM-assisted inference.
- GPT prompt/response contract for difficulty parameter suggestions.
- Guardrail validator in Python logic service before generation.

**Excluded**
- Custom model training (explicitly excluded in PRD v1).

### 3. Technical Context
**Relevant PRD Sections:** 4.2, 7.4, 7.5, 8, 10 Phase 5.
**Dependencies:** TASK-001, TASK-002.
**Required Prior Tasks:** TASK-001, TASK-002.

### 4. Architecture / Design Constraints
- No custom ML model training.
- GPT output is recommendation-only; Python service validates final params.
- Queue-based async telemetry processing via BullMQ.
- This task is deferred for post-launch and is not part of MVP deployment gate.

### 5. Data Contracts
**Database Schema**
```sql
CREATE TABLE telemetry_events (
	event_id UUID PRIMARY KEY,
	user_id UUID NOT NULL,
	session_id UUID NOT NULL,
	event_name TEXT NOT NULL,
	payload JSONB NOT NULL,
	received_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE player_daily_profile (
	user_id UUID NOT NULL,
	profile_date DATE NOT NULL,
	profile_label TEXT NOT NULL CHECK (profile_label IN ('SPRINTER','RELAXER','STRUGGLER')),
	confidence NUMERIC(4,3) NOT NULL,
	feature_vector JSONB NOT NULL,
	PRIMARY KEY (user_id, profile_date)
);
```

**API Contracts**
`POST /api/v1/telemetry/batch`
Request:
```json
{
	"batch_id": "uuid",
	"events": [
		{
			"event_id": "uuid",
			"event_name": "move.applied",
			"session_id": "uuid",
			"timestamp": "2026-03-02T00:00:00Z",
			"payload": {"move_index": 12}
		}
	]
}
```
Response:
```json
{
	"batch_id": "uuid",
	"accepted": 120,
	"rejected": 0
}
```

`POST /api/v1/dda/suggest`
Request:
```json
{
	"user_id": "uuid",
	"profile_label": "STRUGGLER",
	"feature_vector": {
		"time_to_first_move_ms": 6200,
		"undo_rate": 0.31,
		"reset_rate": 0.18,
		"optimal_deviation": 0.44
	}
}
```
Response:
```json
{
	"suggested": {
		"bottle_count": 8,
		"color_count": 5,
		"entropy_target": 0.52,
		"modifier_weights": {
			"hidden": 0.1,
			"oil": 0.05,
			"frozen": 0.05,
			"chameleon": 0.0,
			"overflow": 0.0
		}
	},
	"source": "GPT",
	"guardrail_status": "PENDING"
}
```

**Event Schema**
```json
{
	"event_name": "dda.params_guardrail_rejected",
	"user_id": "uuid",
	"reason_code": "ENTROPY_OUT_OF_RANGE",
	"raw_params": {},
	"clamped_params": {},
	"timestamp": "2026-03-02T00:00:00Z"
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-006-A: Define telemetry schema taxonomy
**Description:** Finalize event names and payload fields for all DDA vectors.
**Implementation Requirements:** Versioned schema with backward compatibility rules.
**Edge Cases:** Unknown event names, missing required fields.
**Logging Requirements:** Emit schema validation failures.
**Security Requirements:** Exclude PII fields by contract.
**Performance Constraints:** Validation p95 < 2ms/event.
**Acceptance Criteria:** Telemetry schema doc and validators merged.

#### SUBTASK-006-B: Implement telemetry ingest + queueing
**Description:** Receive client batches and enqueue for aggregation.
**Implementation Requirements:** Idempotent `event_id` handling.
**Edge Cases:** Duplicate event IDs, oversized batches, queue downtime.
**Logging Requirements:** Batch accepted/rejected counts.
**Security Requirements:** Auth required; body-size limits.
**Performance Constraints:** Ingest endpoint p95 < 120ms for 200-event batch.
**Acceptance Criteria:** Duplicate events do not alter aggregates.

#### SUBTASK-006-C: Implement daily feature aggregation and profile assignment
**Description:** Compute vector metrics and assign profile labels.
**Implementation Requirements:** Rules-first classification; LLM-assisted confidence annotation.
**Edge Cases:** Sparse sessions, conflicting rule outcomes, no gameplay data.
**Logging Requirements:** Profile assignment with confidence and rule path.
**Security Requirements:** Encrypt data at rest for telemetry tables.
**Performance Constraints:** Daily worker completion < 15 minutes per 1M users.
**Acceptance Criteria:** Re-running aggregation is idempotent.

#### SUBTASK-006-D: Implement GPT orchestration and strict response parser
**Description:** Prompt GPT and parse strict JSON only.
**Implementation Requirements:** Reject malformed/non-JSON outputs.
**Edge Cases:** API timeout, invalid schema, missing fields.
**Logging Requirements:** GPT latency and parse rejection reason.
**Security Requirements:** Prompt template redaction; no raw secrets in logs.
**Performance Constraints:** GPT call timeout <= 800ms (after which fallback).
**Acceptance Criteria:** Invalid GPT responses never reach generator.

#### SUBTASK-006-E: Implement Python guardrail validator + fallback defaults
**Description:** Clamp/reject unsafe params and route to deterministic defaults.
**Implementation Requirements:** Explicit min/max bounds by profile tier.
**Edge Cases:** All params invalid, conflicting bounds, unsupported modifier probabilities.
**Logging Requirements:** Raw vs clamped parameter diff.
**Security Requirements:** Validate numeric ranges and enum keys strictly.
**Performance Constraints:** Guardrail evaluation p95 < 5ms.
**Acceptance Criteria:** 100% served levels use guardrail-approved params.

### 7. Testing Requirements
**Unit tests required:** schema validators, classifier rules, guardrail clamping.
**Integration tests required:** ingest -> queue -> aggregate -> profile -> suggest -> generate.
**Property-based tests required:** idempotent aggregate computation under event reordering.
**Coverage target:** >= 90% line, >= 88% branch.
**Failure scenarios to test:** GPT timeout, malformed GPT output, empty telemetry set.

### 8. Observability
**Logs to emit:** `telemetry_batch_ingested`, `profile_assigned`, `gpt_suggestion_received`, `guardrail_rejected`.
**Metrics to track:** `telemetry_ingest_latency_ms`, `profile_assignment_count`, `gpt_error_rate`, `guardrail_rejection_rate`.
**Alerts (if needed):** `gpt_error_rate > 10%` for 10m; queue lag > threshold.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## TASK-007: Offline Play, Cached Level Buffer, and Sync Recovery

### 1. Objective
Guarantee offline play for minimum 20 cached levels and robust sync reconciliation when connectivity returns.

### 2. Scope
**Included**
- Local cache schema (Drift/Isar).
- Ring buffer with minimum 20 playable levels.
- Offline completion tracking and deferred sync queue.
- Conflict handling on reconnect.

**Excluded**
- Tournament submission conflict policy (TASK-008).

### 3. Technical Context
**Relevant PRD Sections:** 6 (offline play), 7.1, 8.
**Dependencies:** TASK-002, TASK-003.
**Required Prior Tasks:** TASK-002, TASK-003.

### 4. Architecture / Design Constraints
- Local storage: Drift (SQLite) or Isar; select one and keep versioned migrations.
- Offline cache validity bound to schema version checksum.
- Sync must be idempotent and order-preserving.

### 5. Data Contracts
**Database Schema**
```sql
CREATE TABLE cached_levels (
	seed BIGINT PRIMARY KEY,
	schema_version TEXT NOT NULL,
	payload_json TEXT NOT NULL,
	state_checksum TEXT NOT NULL,
	cached_at TEXT NOT NULL,
	consumed INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE pending_sync (
	id INTEGER PRIMARY KEY AUTOINCREMENT,
	op_type TEXT NOT NULL,
	op_id TEXT NOT NULL UNIQUE,
	payload_json TEXT NOT NULL,
	created_at TEXT NOT NULL,
	sent INTEGER NOT NULL DEFAULT 0
);
```

**API Contracts**
`POST /api/v1/sync/replay`
Request:
```json
{
	"client_sync_id": "uuid",
	"operations": [
		{
			"op_id": "uuid",
			"op_type": "LEVEL_COMPLETION",
			"payload": {
				"seed": 1234,
				"move_count": 58,
				"state_checksum": "sha256-hex"
			}
		}
	]
}
```
Response:
```json
{
	"accepted": ["uuid"],
	"rejected": [],
	"conflicts": []
}
```

**Event Schema**
```json
{
	"event_name": "offline.buffer_status",
	"buffer_count": 24,
	"min_required": 20,
	"timestamp": "2026-03-02T00:00:00Z"
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-007-A: Implement local cache schema + migrations
**Description:** Create tables for cached levels and pending sync operations.
**Implementation Requirements:** Add schema migration tests.
**Edge Cases:** migration rollback failure, corrupted local DB.
**Logging Requirements:** Migration start/end status.
**Security Requirements:** Encrypt local DB where platform policy supports.
**Performance Constraints:** App startup migration < 200ms.
**Acceptance Criteria:** Fresh install and upgrade migrations succeed.

#### SUBTASK-007-B: Implement 20-level ring buffer policy
**Description:** Maintain minimum cached level count and refill policy.
**Implementation Requirements:** Pre-fetch when buffer < 24; hard floor enforcement at 20.
**Edge Cases:** duplicate seeds, schema mismatch, stale payload checksums.
**Logging Requirements:** Buffer refill and eviction logs.
**Security Requirements:** Validate payload signatures/checksums before cache insert.
**Performance Constraints:** Refill operation non-blocking to gameplay UI thread.
**Acceptance Criteria:** Airplane mode supports 20 complete plays.

#### SUBTASK-007-C: Implement deferred sync queue and replay endpoint integration
**Description:** Queue completion events offline and replay idempotently on reconnect.
**Implementation Requirements:** Retry with exponential backoff.
**Edge Cases:** duplicate op IDs, partial server acceptance, long offline periods.
**Logging Requirements:** replay attempts, accepted/rejected/conflict counts.
**Security Requirements:** JWT refresh prior to replay if expired.
**Performance Constraints:** Replay batch of 100 ops < 2s p95.
**Acceptance Criteria:** No data loss under repeated offline/online toggles.

### 7. Testing Requirements
**Unit tests required:** ring buffer policies, pending sync queue behavior.
**Integration tests required:** offline play + reconnect replay flow.
**Property-based tests required:** operation ordering and idempotency invariants.
**Coverage target:** >= 88% line, >= 85% branch.
**Failure scenarios to test:** local DB corruption, stale schema cache, replay conflicts.

### 8. Observability
**Logs to emit:** `offline_cache_refill`, `offline_cache_low`, `sync_replay_submitted`, `sync_conflict_detected`.
**Metrics to track:** `offline_buffer_count`, `sync_replay_success_rate`, `sync_replay_latency_ms`.
**Alerts (if needed):** Alert when daily `offline_buffer_count < 20` occurs > 0.5% sessions.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## TASK-008: Ghost Progression, Weekly Tournaments, and Leaderboards

### 1. Objective
Implement asynchronous ghost competition and globally synchronized weekly tournament seed flow with server-authoritative ranking.

### 2. Scope
**Included**
- Ghost run submission and global average comparison.
- Weekly global seed manifest generation and distribution.
- Tournament score submission and ranking retrieval.
- Redis-backed leaderboard cache.

**Excluded**
- Economy rewards and currency grants (TASK-009).

### 3. Technical Context
**Relevant PRD Sections:** 5 (meta-game/social, procedural tournaments), 8, 10 Phase 6.
**Dependencies:** TASK-002, TASK-004.
**Required Prior Tasks:** TASK-002, TASK-004.

### 4. Architecture / Design Constraints
- Tournament seed manifest must be globally identical per week.
- Rank updates must be deterministic and replay-safe.
- Leaderboard reads served from Redis with DB reconciliation path.

### 5. Data Contracts
**Database Schema**
```sql
CREATE TABLE ghost_runs (
	id UUID PRIMARY KEY,
	user_id UUID NOT NULL,
	seed BIGINT NOT NULL,
	move_count INT NOT NULL,
	duration_ms INT NOT NULL,
	state_checksum TEXT NOT NULL,
	created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE tournament_manifest (
	week_key TEXT PRIMARY KEY,
	seed BIGINT NOT NULL,
	schema_version TEXT NOT NULL,
	modifier_policy JSONB NOT NULL,
	published_at TIMESTAMPTZ NOT NULL
);
```

**API Contracts**
`GET /api/v1/tournament/current`
Response:
```json
{
	"week_key": "2026-W10",
	"seed": 987654321,
	"schema_version": "1.0",
	"modifier_policy": {"allow_mixing": true, "max_modifiers": 3}
}
```

`POST /api/v1/tournament/submit`
Request:
```json
{
	"week_key": "2026-W10",
	"seed": 987654321,
	"move_count": 72,
	"duration_ms": 385000,
	"state_checksum": "sha256-hex",
	"replay": []
}
```
Response:
```json
{
	"accepted": true,
	"rank": 153,
	"percentile": 0.94
}
```

**Event Schema**
```json
{
	"event_name": "tournament.score_submitted",
	"user_id": "uuid",
	"week_key": "2026-W10",
	"seed": 987654321,
	"move_count": 72,
	"rank": 153,
	"timestamp": "2026-03-02T00:00:00Z"
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-008-A: Implement weekly seed scheduler and manifest API
**Description:** Publish deterministic weekly tournament manifest.
**Implementation Requirements:** Week rollover job runs once with idempotency key.
**Edge Cases:** scheduler retries, duplicate publish, timezone boundaries.
**Logging Requirements:** manifest publish event with checksum.
**Security Requirements:** Admin-only publish path.
**Performance Constraints:** manifest API p95 < 30ms.
**Acceptance Criteria:** All clients receive identical manifest for same week.

#### SUBTASK-008-B: Implement ghost/tournament submission persistence
**Description:** Store run records and derive aggregate comparisons.
**Implementation Requirements:** enforce seed-week consistency.
**Edge Cases:** invalid week key, duplicate submission, stale manifest.
**Logging Requirements:** submission accepted/rejected reason code.
**Security Requirements:** JWT auth and anti-replay nonce.
**Performance Constraints:** submit endpoint p95 < 120ms.
**Acceptance Criteria:** duplicate submissions with same nonce are idempotent.

#### SUBTASK-008-C: Implement Redis leaderboard cache with reconciliation
**Description:** Maintain sorted sets and reconcile cache with DB truth.
**Implementation Requirements:** periodic reconcile job and drift metrics.
**Edge Cases:** cache eviction, Redis restart, score tie handling.
**Logging Requirements:** cache miss and reconcile drift logs.
**Security Requirements:** signed internal service credentials for Redis.
**Performance Constraints:** leaderboard read p95 < 100ms.
**Acceptance Criteria:** cache and DB rankings converge after reconcile.

### 7. Testing Requirements
**Unit tests required:** rank calculation, tie-breakers, week-key validation.
**Integration tests required:** scheduler -> manifest -> submit -> rank flow.
**Property-based tests required:** rank stability under event ordering permutations.
**Coverage target:** >= 88% line, >= 85% branch.
**Failure scenarios to test:** Redis outage, manifest mismatch, replayed submission.

### 8. Observability
**Logs to emit:** `tournament_manifest_published`, `score_submission_rejected`, `leaderboard_reconciled`.
**Metrics to track:** `leaderboard_read_latency_ms`, `submission_accept_rate`, `cache_db_drift_count`.
**Alerts (if needed):** Alert when `cache_db_drift_count > 0` for 3 consecutive reconciles.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## TASK-009: Dual-Currency Economy and IAP Validation

### 1. Objective
Implement auditable soft/hard currency economy and server-side IAP receipt validation.

### 2. Scope
**Included**
- Soft currency spend for hints/undos.
- Hard currency and cosmetic entitlement management.
- StoreKit + Google Play receipt verification.

**Excluded**
- New monetization types beyond IAP.

### 3. Technical Context
**Relevant PRD Sections:** 5 (economy), 7.6, 8 (monetization), 10 Phase 6.
**Dependencies:** TASK-002.
**Required Prior Tasks:** TASK-002.

### 4. Architecture / Design Constraints
- Economy ledger must be append-only and auditable.
- All currency mutation endpoints require idempotency keys.
- Reward grants only on verified app-store receipts.

### 5. Data Contracts
**Database Schema**
```sql
CREATE TABLE wallets (
	user_id UUID PRIMARY KEY,
	soft_balance BIGINT NOT NULL DEFAULT 0,
	hard_balance BIGINT NOT NULL DEFAULT 0,
	updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE ledger_entries (
	id UUID PRIMARY KEY,
	user_id UUID NOT NULL,
	currency TEXT NOT NULL CHECK (currency IN ('SOFT','HARD')),
	direction TEXT NOT NULL CHECK (direction IN ('CREDIT','DEBIT')),
	amount BIGINT NOT NULL CHECK (amount > 0),
	reason TEXT NOT NULL,
	idempotency_key TEXT NOT NULL,
	created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
	UNIQUE(user_id, idempotency_key)
);
```

**API Contracts**
`POST /api/v1/economy/spend`
Request:
```json
{
	"idempotency_key": "uuid",
	"currency": "SOFT",
	"amount": 25,
	"reason": "HINT_PURCHASE"
}
```
Response:
```json
{
	"accepted": true,
	"new_balance": 430
}
```

`POST /api/v1/iap/validate`
Request:
```json
{
	"platform": "IOS",
	"receipt": "base64",
	"sku": "hard_pack_1000"
}
```
Response:
```json
{
	"valid": true,
	"grant": {"currency": "HARD", "amount": 1000}
}
```

**Event Schema**
```json
{
	"event_name": "economy.ledger_entry_created",
	"user_id": "uuid",
	"currency": "SOFT",
	"direction": "DEBIT",
	"amount": 25,
	"reason": "HINT_PURCHASE",
	"timestamp": "2026-03-02T00:00:00Z"
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-009-A: Implement append-only wallet ledger and balance derivation
**Description:** Persist immutable ledger entries and derive current balances.
**Implementation Requirements:** Transactional update with optimistic locking.
**Edge Cases:** concurrent debits, insufficient balance, duplicate idempotency key.
**Logging Requirements:** ledger write success/failure with reason code.
**Security Requirements:** prevent negative balance writes.
**Performance Constraints:** spend operation p95 < 100ms.
**Acceptance Criteria:** concurrent debit test never produces negative balance.

#### SUBTASK-009-B: Implement soft currency spend APIs for hints/undos
**Description:** Debit soft currency for game assists.
**Implementation Requirements:** explicit reason enum and amount policy table.
**Edge Cases:** insufficient funds, repeated request replay.
**Logging Requirements:** spend accepted/rejected logs.
**Security Requirements:** authenticated user scope and idempotency key required.
**Performance Constraints:** endpoint p95 < 100ms.
**Acceptance Criteria:** duplicate request does not double-debit.

#### SUBTASK-009-C: Implement hard currency entitlement and cosmetic ownership
**Description:** Grant and verify ownership of premium skins/themes.
**Implementation Requirements:** entitlement table and equip validation endpoint.
**Edge Cases:** equipping unowned item, duplicate grants, revoked entitlement.
**Logging Requirements:** entitlement grant/equip logs.
**Security Requirements:** server-authoritative equip validation.
**Performance Constraints:** equip operation p95 < 80ms.
**Acceptance Criteria:** unowned cosmetic cannot be equipped.

#### SUBTASK-009-D: Implement IAP receipt validation
**Description:** Validate app store receipts before grant.
**Implementation Requirements:** isolate provider validators by platform.
**Edge Cases:** receipt replay, invalid signature, sandbox vs production receipt mismatch.
**Logging Requirements:** validation result and provider response code.
**Security Requirements:** anti-replay nonce, signature validation mandatory.
**Performance Constraints:** validation p95 < 300ms.
**Acceptance Criteria:** invalid receipts never grant currency.

### 7. Testing Requirements
**Unit tests required:** ledger arithmetic, idempotency handling, entitlement checks.
**Integration tests required:** spend + grant + balance reconciliation.
**Property-based tests required:** ledger replay deterministic balance derivation.
**Coverage target:** >= 92% line, >= 90% branch.
**Failure scenarios to test:** race condition on debits, receipt replay, invalid receipt.

### 8. Observability
**Logs to emit:** `wallet_debit_attempt`, `wallet_debit_rejected`, `iap_validated`, `iap_validation_rejected`.
**Metrics to track:** `spend_success_rate`, `receipt_validation_failure_rate`, `ledger_reconcile_drift`.
**Alerts (if needed):** Alert when `ledger_reconcile_drift > 0` in daily reconciliation.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## TASK-010: Performance, Battery Eco Mode, and Device Capability Fallbacks

### 1. Objective
Meet runtime non-functional targets: 60 FPS baseline on mid-tier devices, eco throttling to 30 FPS under constraints, and low-RAM fallback behavior.

### 2. Scope
**Included**
- Performance instrumentation and frame budget tracking.
- Eco mode trigger logic (`battery < 15%` OR thermal high).
- Low-memory (<3GB RAM) fallback rendering profile.
- App size budget enforcement (<150MB initial download).

**Excluded**
- Future web/Three.js experience.

### 3. Technical Context
**Relevant PRD Sections:** 6, 9, 7.1, 10 Phase 7.
**Dependencies:** TASK-005.
**Required Prior Tasks:** TASK-005.

### 4. Architecture / Design Constraints
- Baseline test devices: iPhone 11 / Samsung S20 equivalent.
- Heavy visual effects must be switchable to lightweight 2D fill path.
- App size gate enforced in CI.

### 5. Data Contracts
**Database Schema**
```sql
CREATE TABLE performance_session (
	id UUID PRIMARY KEY,
	user_id UUID,
	device_model TEXT NOT NULL,
	avg_fps NUMERIC(5,2) NOT NULL,
	p95_frame_ms NUMERIC(8,3) NOT NULL,
	thermal_state TEXT,
	battery_pct INT,
	render_mode TEXT NOT NULL,
	created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

**API Contracts**
`POST /api/v1/perf/session`
Request:
```json
{
	"device_model": "SM-G980F",
	"avg_fps": 59.1,
	"p95_frame_ms": 20.4,
	"thermal_state": "MODERATE",
	"battery_pct": 14,
	"render_mode": "LIGHT"
}
```
Response:
```json
{
	"accepted": true
}
```

**Event Schema**
```json
{
	"event_name": "performance.eco_mode_activated",
	"battery_pct": 14,
	"thermal_state": "SERIOUS",
	"frame_cap": 30,
	"timestamp": "2026-03-02T00:00:00Z"
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-010-A: Implement FPS/frame-time instrumentation
**Description:** Capture runtime FPS and frame-time metrics per gameplay session.
**Implementation Requirements:** sample every frame, aggregate in-session windows.
**Edge Cases:** app backgrounding, paused gameplay, clock skew.
**Logging Requirements:** session summary log on level end.
**Security Requirements:** no hardware identifiers beyond approved model fields.
**Performance Constraints:** telemetry overhead < 1% CPU.
**Acceptance Criteria:** instrumentation active in debug and release builds.

#### SUBTASK-010-B: Implement eco mode trigger and recovery
**Description:** Automatically switch to 30 FPS when thresholds met and recover when safe.
**Implementation Requirements:** hysteresis to avoid rapid oscillation.
**Edge Cases:** battery API unavailable, fluctuating thermal state.
**Logging Requirements:** activation/deactivation logs with trigger reason.
**Security Requirements:** none.
**Performance Constraints:** switch operation < 50ms.
**Acceptance Criteria:** deterministic trigger under threshold simulation.

#### SUBTASK-010-C: Implement low-RAM rendering fallback profile
**Description:** Disable heavy shaders/particles on constrained devices.
**Implementation Requirements:** capability probe at startup and dynamic downgrade path.
**Edge Cases:** misreported device RAM, runtime memory pressure spikes.
**Logging Requirements:** fallback activation reason and active profile.
**Security Requirements:** none.
**Performance Constraints:** no OOM in 30-minute stress session on <3GB profile.
**Acceptance Criteria:** stress tests pass without crashes.

#### SUBTASK-010-D: Add app size CI gate
**Description:** Fail build if compressed initial payload exceeds 150MB.
**Implementation Requirements:** artifact size check in CI pipeline.
**Edge Cases:** flavor-specific bundle variance, symbol packaging changes.
**Logging Requirements:** build artifact size report.
**Security Requirements:** signed artifacts only in release pipeline.
**Performance Constraints:** CI check runtime < 2 minutes.
**Acceptance Criteria:** oversize artifacts block merge/release.

### 7. Testing Requirements
**Unit tests required:** eco mode trigger conditions and hysteresis logic.
**Integration tests required:** device-profile rendering mode selection.
**Property-based tests required:** none required.
**Coverage target:** >= 85% line, >= 80% branch.
**Failure scenarios to test:** battery API unavailable, thermal sensor unavailable, high memory pressure.

### 8. Observability
**Logs to emit:** `eco_mode_activated`, `eco_mode_recovered`, `low_ram_fallback_enabled`, `app_size_gate_failed`.
**Metrics to track:** `avg_fps`, `p95_frame_ms`, `eco_mode_activation_rate`, `oom_crash_rate`.
**Alerts (if needed):** Alert when `oom_crash_rate` exceeds release threshold.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## TASK-011: Observability Foundation (Logs, Traces, Metrics, Alerting)

### 1. Objective
Implement production observability baseline across mobile, API, workers, and logic service using structured logs, OpenTelemetry traces, and actionable alerts.

### 2. Scope
**Included**
- Standard log schema and correlation IDs.
- OpenTelemetry tracing across Node and Python services.
- Core SLI/SLO metrics and alert thresholds.
- Sentry integration for exception tracking.

**Excluded**
- Business feature implementation.

### 3. Technical Context
**Relevant PRD Sections:** 7.7, 8 (scalability windows), 10 Phase 7.
**Dependencies:** TASK-001, TASK-002.
**Required Prior Tasks:** TASK-001, TASK-002.

### 4. Architecture / Design Constraints
- All logs structured JSON.
- `trace_id` and `request_id` propagation mandatory across service boundaries.
- No sensitive tokens or raw receipts in logs.

### 5. Data Contracts
**Event Schema**
```json
{
	"log_schema_version": "1.0",
	"timestamp": "2026-03-02T00:00:00Z",
	"service": "api-gateway",
	"level": "INFO",
	"trace_id": "hex",
	"request_id": "uuid",
	"event": "level_request_completed",
	"duration_ms": 84,
	"status_code": 200,
	"user_id_hash": "sha256-hex"
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-011-A: Define and enforce structured log schema
**Description:** Provide shared logger package/config across services.
**Implementation Requirements:** required fields validation in CI.
**Edge Cases:** missing trace ID from external requests.
**Logging Requirements:** bootstrap warning on missing correlation values.
**Security Requirements:** redact tokens, receipts, auth headers.
**Performance Constraints:** logging overhead < 3% CPU.
**Acceptance Criteria:** 100% sampled logs conform to schema.

#### SUBTASK-011-B: Implement distributed tracing
**Description:** Propagate trace context through gateway -> logic service -> workers.
**Implementation Requirements:** OpenTelemetry instrumentation for HTTP and queue spans.
**Edge Cases:** async queue hops and retries.
**Logging Requirements:** span lifecycle logs for failed requests.
**Security Requirements:** no sensitive payload attributes in spans.
**Performance Constraints:** tracing overhead < 5% latency impact.
**Acceptance Criteria:** end-to-end trace visible for sampled requests.

#### SUBTASK-011-C: Implement metrics dashboards and alerts
**Description:** Build SLI dashboards and pager alerts for latency/error/availability.
**Implementation Requirements:** define SLO targets per endpoint class.
**Edge Cases:** false-positive spikes during deployment.
**Logging Requirements:** alert firing and acknowledgment logs.
**Security Requirements:** dashboard access controls by role.
**Performance Constraints:** dashboard refresh p95 < 2s.
**Acceptance Criteria:** synthetic test triggers expected alerts.

### 7. Testing Requirements
**Unit tests required:** schema validators and redaction helpers.
**Integration tests required:** trace propagation across API -> logic.
**Property-based tests required:** none required.
**Coverage target:** >= 80% line.
**Failure scenarios to test:** missing trace headers, telemetry backend unavailable.

### 8. Observability
**Logs to emit:** `trace_context_missing`, `span_export_failed`, `alert_fired`.
**Metrics to track:** `api_p95_latency`, `logic_p95_latency`, `error_rate`, `queue_lag_seconds`.
**Alerts (if needed):** page on sustained SLO breach for 10 minutes.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## TASK-012: Security Hardening, Privacy Controls, and Anti-Cheat Validation

### 1. Objective
Implement enterprise-grade security controls for auth, API abuse, data privacy, economy integrity, and competitive anti-cheat.

### 2. Scope
**Included**
- Threat-model-driven controls (rate limit, idempotency, replay protection).
- PII minimization and telemetry privacy gates.
- Anti-cheat replay validation for ghost/tournament runs.
- Security scanning gates in CI/CD.

**Excluded**
- External legal policy drafting.

### 3. Technical Context
**Relevant PRD Sections:** 7.2, 7.5, 8, 10 Phase 7.
**Dependencies:** TASK-002, TASK-008, TASK-009.
**Required Prior Tasks:** TASK-002.

### 4. Architecture / Design Constraints
- Security controls must fail closed.
- Anti-cheat must use server replay verification, never client trust.
- Privacy: collect only required telemetry vectors.

### 5. Data Contracts
**Database Schema**
```sql
CREATE TABLE security_audit_log (
	id UUID PRIMARY KEY,
	event_type TEXT NOT NULL,
	user_id UUID,
	request_id UUID,
	severity TEXT NOT NULL CHECK (severity IN ('LOW','MEDIUM','HIGH','CRITICAL')),
	details JSONB NOT NULL,
	created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

**API Contracts**
`POST /api/v1/competitive/verify-replay`
Request:
```json
{
	"seed": 987654321,
	"moves": [{"from": "B1", "to": "B2"}],
	"final_checksum": "sha256-hex"
}
```
Response:
```json
{
	"valid": true,
	"reason_code": "OK"
}
```

**Event Schema**
```json
{
	"event_name": "security.replay_attack_blocked",
	"route": "/api/v1/auth/refresh",
	"user_id": "uuid",
	"request_id": "uuid",
	"timestamp": "2026-03-02T00:00:00Z"
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-012-A: Implement abuse protections baseline
**Description:** Enforce rate limits, idempotency, and replay protections on sensitive routes.
**Implementation Requirements:** route-level policy table.
**Edge Cases:** Redis unavailable, key collisions, high burst traffic.
**Logging Requirements:** blocked request reason and policy ID.
**Security Requirements:** fail closed for payment/auth routes.
**Performance Constraints:** protection middleware overhead < 12ms p95.
**Acceptance Criteria:** abuse simulation blocked at configured thresholds.

#### SUBTASK-012-B: Implement telemetry privacy validator
**Description:** Block ingestion of prohibited PII fields.
**Implementation Requirements:** allow-list payload schema.
**Edge Cases:** nested unknown keys, stringified JSON payloads.
**Logging Requirements:** rejected field names and event IDs.
**Security Requirements:** zero PII acceptance tolerance.
**Performance Constraints:** validation p95 < 3ms/event.
**Acceptance Criteria:** privacy test corpus has 0 false accepts.

#### SUBTASK-012-C: Implement server replay verifier for anti-cheat
**Description:** Replay competitive move sequence against canonical rules.
**Implementation Requirements:** recompute checksums per move and compare final hash.
**Edge Cases:** truncated replay, illegal intermediate move, checksum mismatch.
**Logging Requirements:** mismatch move index and reason.
**Security Requirements:** submissions failing verification never affect ranking.
**Performance Constraints:** verify replay of 200 moves < 200ms p95.
**Acceptance Criteria:** invalid replays are rejected with deterministic reason codes.

#### SUBTASK-012-D: Add CI security quality gates
**Description:** Integrate SAST, dependency scan, and secret scanning gates.
**Implementation Requirements:** block merge on HIGH/CRITICAL findings.
**Edge Cases:** false positives, transient scanner outages.
**Logging Requirements:** scan summary and finding IDs.
**Security Requirements:** no bypass without approved exception record.
**Performance Constraints:** security scan stage < 15 minutes.
**Acceptance Criteria:** CI pipeline enforces configured security policy.

### 7. Testing Requirements
**Unit tests required:** privacy validator, replay verifier reason-code paths.
**Integration tests required:** protected route behavior under abuse simulation.
**Property-based tests required:** replay verifier robustness with random invalid sequences.
**Coverage target:** >= 90% line, >= 88% branch.
**Failure scenarios to test:** scanner outage, replay truncation, malicious payload nesting.

### 8. Observability
**Logs to emit:** `security_policy_blocked`, `telemetry_privacy_rejected`, `anti_cheat_rejected`.
**Metrics to track:** `blocked_request_rate`, `privacy_rejection_rate`, `anti_cheat_rejection_rate`.
**Alerts (if needed):** page on sudden 5x spike in auth replay blocks.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## TASK-013: Infrastructure Scalability, Queueing, and Release CI/CD

### 1. Objective
Deliver production-ready infrastructure with Dockerized services, queue workers, horizontal scaling controls, load validation for 50k CCU burst windows, and release automation.

### 2. Scope
**Included**
- Dockerized services and compose baseline.
- Redis + BullMQ queue topology (telemetry + pre-generation).
- Autoscaling policy definitions (Kubernetes target path).
- Load/chaos tests and release pipeline gates.

**Excluded**
- Product feature implementation.

### 3. Technical Context
**Relevant PRD Sections:** 7.5, 7.7, 8 (50k CCU), 9 (latency fallback), 10 Phase 7.
**Dependencies:** TASK-001, TASK-002, TASK-008.
**Required Prior Tasks:** TASK-001, TASK-002.

### 4. Architecture / Design Constraints
- Start with Docker Compose; provide Kubernetes-ready deployment manifests/policies.
- Python logic service remains stateless for horizontal scaling.
- Pre-generated level queue must absorb generator latency spikes.

### 5. Data Contracts
**Event Schema**
```json
{
	"event_name": "infra.level_queue_watermark",
	"queue_name": "pregen_levels",
	"bucket": "PROFILE_DEFAULT",
	"depth": 420,
	"min_threshold": 200,
	"timestamp": "2026-03-02T00:00:00Z"
}
```

### 6. Subtasks (Atomic Units)

#### SUBTASK-013-A: Define containerized baseline and health checks
**Description:** Build Docker images and compose stack with health probes.
**Implementation Requirements:** startup dependency order and readiness checks.
**Edge Cases:** slow DB startup, transient Redis unavailability.
**Logging Requirements:** service startup readiness logs.
**Security Requirements:** non-root container users.
**Performance Constraints:** local stack healthy in < 3 minutes.
**Acceptance Criteria:** compose boot consistently passes health checks.

#### SUBTASK-013-B: Implement queue workers and watermark policy
**Description:** Run BullMQ workers for pre-generation and telemetry aggregation.
**Implementation Requirements:** DLQ for poison messages.
**Edge Cases:** repeated worker crash on malformed job, queue starvation.
**Logging Requirements:** enqueue/dequeue/failure with retry count.
**Security Requirements:** signed internal queue producer credentials.
**Performance Constraints:** queue lag p95 < configured SLO.
**Acceptance Criteria:** watermark remains above minimum under steady load.

#### SUBTASK-013-C: Implement autoscaling configs and connection pool policies
**Description:** Configure HPA/KEDA triggers and DB/Redis pool limits.
**Implementation Requirements:** scale on CPU + queue depth + latency.
**Edge Cases:** rapid scale oscillation, thundering herd on cold start.
**Logging Requirements:** scale up/down decision events.
**Security Requirements:** least-privilege service accounts.
**Performance Constraints:** p95 recovers within 5 minutes during burst.
**Acceptance Criteria:** burst test demonstrates stable scaling behavior.

#### SUBTASK-013-D: Implement load + chaos + release quality gates
**Description:** Add k6 load scenarios, dependency-failure chaos drills, and release gate checks.
**Implementation Requirements:** include tournament reset burst profile.
**Edge Cases:** GPT dependency outage, Redis outage, partial region degradation.
**Logging Requirements:** load result artifacts and chaos drill outcomes.
**Security Requirements:** release blocked if security gates fail.
**Performance Constraints:** validated support for 50k CCU burst profile with SLO compliance.
**Acceptance Criteria:** release gate passes only when load+chaos+security criteria pass.

### 7. Testing Requirements
**Unit tests required:** worker job validators and retry policy components.
**Integration tests required:** queue -> worker -> DB/cache roundtrip.
**Property-based tests required:** none required.
**Coverage target:** >= 80% for infrastructure code modules.
**Failure scenarios to test:** queue poison jobs, autoscaler oscillation, dependency outage.

### 8. Observability
**Logs to emit:** `queue_watermark_low`, `autoscale_decision`, `release_gate_failed`.
**Metrics to track:** `queue_depth`, `queue_lag_seconds`, `api_p95_latency`, `error_budget_burn`.
**Alerts (if needed):** alert on low queue watermark sustained > 5 minutes.

### 9. Definition of Done
The task is complete only when:
- All subtasks implemented.
- Tests passing.
- Lint clean.
- No TODO comments.
- Documentation updated.

---

## Requirement-to-Task Mapping (100% PRD Coverage)

| PRD Requirement | Mapped Task IDs |
|---|---|
| Core gameplay analyze/execute/validate/resolve loop | TASK-003 |
| Reverse simulation generator + solvability (BFS/IDA*) | TASK-001 |
| Deterministic generation contract | TASK-001, TASK-002 |
| 5 core modifiers + mixed complexity | TASK-004, TASK-005 |
| Milestone-based modifier introduction and post-150 mixing | TASK-004 |
| Telemetry vectors for DDA | TASK-006 |
| Player profiling (rules + LLM-assisted) | TASK-006 |
| GPT-assisted suggestions, no custom ML training | TASK-006 |
| Generator remains final authority | TASK-001, TASK-006 |
| Undo/redo flawless correctness | TASK-003 |
| Ghost progression vs global average | TASK-008 |
| Weekly synced procedural tournaments | TASK-008 |
| Dual currency economy | TASK-009 |
| Store billing integration (no ads) | TASK-009 |
| 60 FPS target on mid-tier devices | TASK-010 |
| Eco mode battery/thermal throttling | TASK-010 |
| Offline play for minimum 20 levels | TASK-007 |
| Distinct haptic feedback integration | TASK-005 |
| Flutter/Flame/Rive/Impeller/Riverpod stack compliance | TASK-003, TASK-005, TASK-010 |
| Node+TS Fastify + Prisma backend stack | TASK-002 |
| Python FastAPI stateless logic service | TASK-001, TASK-004 |
| PostgreSQL + Redis + BullMQ | TASK-002, TASK-006, TASK-008, TASK-013 |
| Analytics + observability stack | TASK-006, TASK-011 |
| Horizontal scaling and 50k CCU burst readiness | TASK-013 |
| Latency requirement: validated level <= 1.5s or queue fallback | TASK-001, TASK-013 |
| Low-memory fallback for <3GB RAM devices | TASK-010 |
| App size <150MB | TASK-010 |
| Deployment and release automation | TASK-013 |
| CI/CD, production-grade reliability, launch hardening | TASK-011, TASK-012, TASK-013 |

