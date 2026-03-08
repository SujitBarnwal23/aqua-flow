# AquaFlow API Gateway (TASK-002)

Node.js + TypeScript + Fastify gateway for auth/session security and orchestration to logic service.

## Implemented Scope

- `POST /api/v1/auth/signin`
  - Apple/Google provider token verification abstraction
  - user identity linking
  - access/refresh token issuance
- `POST /api/v1/auth/refresh`
  - refresh rotation and replay/reuse detection
  - session revocation on detected replay
- `POST /api/v1/levels/request`
  - JWT-protected orchestration to logic service
  - timeout + deterministic upstream error mapping
- Middleware
  - idempotency key enforcement for mutating routes
  - conflict detection when same key is reused with different payload
  - IP and user scoped fixed-window throttling

## Security Notes

- Auth and refresh flows fail closed with deterministic error codes.
- Refresh token replay revokes session immediately.
- No raw token payloads are logged.

## Run

```bash
npm install
npm run test
npm run dev
```

Environment defaults are in `src/config.ts` and can be overridden with env vars.
