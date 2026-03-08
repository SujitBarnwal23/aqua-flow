# AquaFlow Mobile Runtime + Gameplay Core (TASK-003 + TASK-005)

Pure Dart gameplay core for deterministic state transitions and local gameplay integrity checks.

## Included in this iteration

- Immutable state model for bottles/layers/capacity.
- Deterministic reducer for move command application with checksum continuity.
- Rule-spec based move validator mirror (`schema_version` aware).
- Undo/redo bounded history engine with branch invalidation.
- Win-condition resolver (full mono-color non-empty bottles only).
- Riverpod-ready `GameController` for integration in Flutter/Flame runtime.
- Unit/integration/property-style tests.

## TASK-005 Runtime Additions

- Capability resolver for render/effects/haptic profile selection from device signals.
- Modifier rendering adapter for `HIDDEN`, `OIL`, `FROZEN`, `CHAMELEON`, `OVERFLOW` payload mapping.
- Transition planner with low-profile fallback path and interruption-safe fast fallback.
- Haptic dispatch matrix with platform profile mappings and failure-safe handling.

## Run tests (local SDK)

```powershell
Set-Location "c:/Users/sujit/Project/Personal/aqua_flow/mobile_client"
../tools/dart-sdk-local/dart-sdk/bin/dart.exe pub get
../tools/dart-sdk-local/dart-sdk/bin/dart.exe test
```
