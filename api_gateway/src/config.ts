export type ProviderName = "APPLE" | "GOOGLE";

export type AppConfig = {
  port: number;
  host: string;
  jwtIssuer: string;
  jwtAudience: string;
  jwtActiveKid: string;
  jwtKeyRingJson: string | null;
  accessTokenTtlSec: number;
  refreshTokenTtlSec: number;
  logicServiceBaseUrl: string;
  logicServiceTimeoutMs: number;
  rateLimitWindowSec: number;
  rateLimitMaxRequests: number;
  idempotencyTtlSec: number;
};

export function loadConfig(): AppConfig {
  return {
    port: Number(process.env.PORT ?? "8080"),
    host: process.env.HOST ?? "0.0.0.0",
    jwtIssuer: process.env.JWT_ISSUER ?? "aquaflow-gateway",
    jwtAudience: process.env.JWT_AUDIENCE ?? "aquaflow-client",
    jwtActiveKid: process.env.JWT_ACTIVE_KID ?? "dev-kid-1",
    jwtKeyRingJson: process.env.JWT_KEY_RING_JSON ?? null,
    accessTokenTtlSec: Number(process.env.ACCESS_TOKEN_TTL_SEC ?? "900"),
    refreshTokenTtlSec: Number(process.env.REFRESH_TOKEN_TTL_SEC ?? "2592000"),
    logicServiceBaseUrl: process.env.LOGIC_SERVICE_BASE_URL ?? "http://127.0.0.1:8001",
    logicServiceTimeoutMs: Number(process.env.LOGIC_SERVICE_TIMEOUT_MS ?? "1500"),
    rateLimitWindowSec: Number(process.env.RATE_LIMIT_WINDOW_SEC ?? "60"),
    rateLimitMaxRequests: Number(process.env.RATE_LIMIT_MAX_REQUESTS ?? "120"),
    idempotencyTtlSec: Number(process.env.IDEMPOTENCY_TTL_SEC ?? "600")
  };
}
