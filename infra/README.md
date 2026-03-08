# AquaFlow Infra Baseline

## Local stack
- Run `docker compose -f infra/docker-compose.yml up --build`.
- Set valid JWT keys via environment overrides before starting `api_gateway`.

## Kubernetes manifests
- Apply `infra/k8s/logic-service.yaml` and `infra/k8s/api-gateway.yaml`.
- Apply ingress via `infra/k8s/ingress.yaml`.

## Load smoke test
- Install k6 and run: `k6 run infra/k6/smoke.js`.

## Release gate
- Run `./scripts/release_gate.ps1` from the repository root on Windows.
