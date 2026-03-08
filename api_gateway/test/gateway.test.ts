import type { FastifyInstance } from "fastify";
import { afterEach, beforeEach, describe, expect, it } from "vitest";

import { buildApp } from "../src/app.js";
import { createContainer } from "../src/container.js";
import { loadConfig } from "../src/config.js";
import { ApiError } from "../src/errors.js";
import { computeReplayChecksum } from "../src/services/antiCheatService.js";
import type { ProviderVerifier } from "../src/services/providerVerifier.js";
import type { ProviderClaims } from "../src/types.js";

class TestProviderVerifier implements ProviderVerifier {
  async verifyIdToken(provider: "APPLE" | "GOOGLE", idToken: string, audience: string): Promise<ProviderClaims> {
    if (!idToken.startsWith("valid:")) {
      throw new ApiError(401, "AUTH_PROVIDER_TOKEN_INVALID", "Provider token verification failed");
    }

    const subject = idToken.split(":")[1] ?? "subject";
    return {
      provider,
      subject,
      issuer: provider === "APPLE" ? "https://appleid.apple.com" : "https://accounts.google.com",
      audience,
      expiresAt: Math.floor(Date.now() / 1000) + 3600
    };
  }
}

async function makeApp(): Promise<FastifyInstance> {
  process.env.RATE_LIMIT_MAX_REQUESTS = "20";
  process.env.RATE_LIMIT_WINDOW_SEC = "60";

  const config = loadConfig();
  const container = createContainer(config);
  container.providerVerifier = new TestProviderVerifier();
  container.logicClient.requestLevel = async ({ requestId }) => ({
    request_id: requestId,
    state_checksum: "abc123checksum",
    level: { bottles: [] }
  });

  return buildApp({ container });
}

describe("TASK-002 API Gateway", () => {
  let app: FastifyInstance;

  async function signinAndGetAccessToken(idToken = "valid:user-test"): Promise<string> {
    const signin = await app.inject({
      method: "POST",
      url: "/api/v1/auth/signin",
      headers: {
        "idempotency-key": `signin-${idToken}-${Date.now()}`
      },
      payload: {
        provider: "GOOGLE",
        id_token: idToken
      }
    });

    expect(signin.statusCode).toBe(200);
    return signin.json().access_token as string;
  }

  beforeEach(async () => {
    app = await makeApp();
  });

  afterEach(async () => {
    await app.close();
  });

  it("rejects invalid provider token with deterministic 401 code", async () => {
    const response = await app.inject({
      method: "POST",
      url: "/api/v1/auth/signin",
      headers: {
        "idempotency-key": "signin-invalid-1"
      },
      payload: {
        provider: "APPLE",
        id_token: "invalid"
      }
    });

    expect(response.statusCode).toBe(401);
    expect(response.json().error_code).toBe("AUTH_PROVIDER_TOKEN_INVALID");
  });

  it("rotates refresh tokens and blocks replay reuse", async () => {
    const signin = await app.inject({
      method: "POST",
      url: "/api/v1/auth/signin",
      headers: {
        "idempotency-key": "signin-1"
      },
      payload: {
        provider: "GOOGLE",
        id_token: "valid:user-1"
      }
    });

    expect(signin.statusCode).toBe(200);
    const firstRefresh = signin.json().refresh_token as string;

    const refresh = await app.inject({
      method: "POST",
      url: "/api/v1/auth/refresh",
      headers: {
        "idempotency-key": "refresh-1"
      },
      payload: {
        refresh_token: firstRefresh
      }
    });

    expect(refresh.statusCode).toBe(200);

    const replay = await app.inject({
      method: "POST",
      url: "/api/v1/auth/refresh",
      headers: {
        "idempotency-key": "refresh-2"
      },
      payload: {
        refresh_token: firstRefresh
      }
    });

    expect(replay.statusCode).toBe(401);
    expect(replay.json().error_code).toBe("REFRESH_REUSE_DETECTED");
  });

  it("enforces idempotency key conflict for same key different body", async () => {
    const first = await app.inject({
      method: "POST",
      url: "/api/v1/auth/signin",
      headers: {
        "idempotency-key": "same-key"
      },
      payload: {
        provider: "GOOGLE",
        id_token: "valid:user-a"
      }
    });

    expect(first.statusCode).toBe(200);

    const conflict = await app.inject({
      method: "POST",
      url: "/api/v1/auth/signin",
      headers: {
        "idempotency-key": "same-key"
      },
      payload: {
        provider: "GOOGLE",
        id_token: "valid:user-b"
      }
    });

    expect(conflict.statusCode).toBe(409);
    expect(conflict.json().error_code).toBe("IDEMPOTENCY_KEY_CONFLICT");
  });

  it("requires JWT for level request and returns checksum for valid request", async () => {
    const signin = await app.inject({
      method: "POST",
      url: "/api/v1/auth/signin",
      headers: {
        "idempotency-key": "signin-2"
      },
      payload: {
        provider: "APPLE",
        id_token: "valid:user-level"
      }
    });

    const accessToken = signin.json().access_token as string;

    const unauthorized = await app.inject({
      method: "POST",
      url: "/api/v1/levels/request",
      headers: {
        "idempotency-key": "level-unauthorized"
      },
      payload: {
        request_id: "5e3d9727-469f-48f5-b5ec-d5dfdce57a34",
        seed: 1,
        difficulty_profile: "DEFAULT"
      }
    });

    expect(unauthorized.statusCode).toBe(401);
    expect(unauthorized.json().error_code).toBe("AUTH_REQUIRED");

    const level = await app.inject({
      method: "POST",
      url: "/api/v1/levels/request",
      headers: {
        authorization: `Bearer ${accessToken}`,
        "idempotency-key": "level-1",
        "x-trace-id": "trace-123"
      },
      payload: {
        request_id: "5e3d9727-469f-48f5-b5ec-d5dfdce57a34",
        seed: 99,
        difficulty_profile: "DEFAULT"
      }
    });

    expect(level.statusCode).toBe(200);
    expect(level.json().state_checksum).toBe("abc123checksum");
  });

  it("ingests telemetry batch and rejects PII payload", async () => {
    const token = await signinAndGetAccessToken("valid:user-telemetry");

    const accepted = await app.inject({
      method: "POST",
      url: "/api/v1/telemetry/batch",
      headers: {
        authorization: `Bearer ${token}`,
        "idempotency-key": "telemetry-batch-1"
      },
      payload: {
        batch_id: "batch-1",
        events: [
          {
            event_id: "evt-1",
            event_name: "move.applied",
            session_id: "s-1",
            timestamp: new Date().toISOString(),
            payload: { move_index: 1 }
          }
        ]
      }
    });

    expect(accepted.statusCode).toBe(200);
    expect(accepted.json().accepted).toBe(1);

    const piiRejected = await app.inject({
      method: "POST",
      url: "/api/v1/telemetry/batch",
      headers: {
        authorization: `Bearer ${token}`,
        "idempotency-key": "telemetry-batch-2"
      },
      payload: {
        batch_id: "batch-2",
        events: [
          {
            event_id: "evt-2",
            event_name: "move.applied",
            session_id: "s-1",
            timestamp: new Date().toISOString(),
            payload: { email: "pii@example.com" }
          }
        ]
      }
    });

    expect(piiRejected.statusCode).toBe(422);
    expect(piiRejected.json().error_code).toBe("TELEMETRY_PII_REJECTED");
  });

  it("returns DDA suggestion with assigned profile", async () => {
    const token = await signinAndGetAccessToken("valid:user-dda");

    const telemetry = await app.inject({
      method: "POST",
      url: "/api/v1/telemetry/batch",
      headers: {
        authorization: `Bearer ${token}`,
        "idempotency-key": "telemetry-dda-1"
      },
      payload: {
        batch_id: "dda-batch-1",
        events: [
          {
            event_id: "dda-evt-1",
            event_name: "move.applied",
            session_id: "dda-s-1",
            timestamp: new Date().toISOString(),
            payload: { turn: 1 }
          }
        ]
      }
    });
    expect(telemetry.statusCode).toBe(200);

    const response = await app.inject({
      method: "POST",
      url: "/api/v1/dda/suggest",
      headers: {
        authorization: `Bearer ${token}`,
        "idempotency-key": "dda-1"
      },
      payload: {}
    });

    expect(response.statusCode).toBe(200);
    expect(response.json().source).toBe("GPT");
    expect(response.json().profile.profile_label).toBeTypeOf("string");
  });

  it("serves weekly tournament manifest and accepts submissions", async () => {
    const token = await signinAndGetAccessToken("valid:user-tournament");

    const manifestResponse = await app.inject({
      method: "GET",
      url: "/api/v1/tournament/current"
    });
    expect(manifestResponse.statusCode).toBe(200);
    const manifest = manifestResponse.json();

    const submit = await app.inject({
      method: "POST",
      url: "/api/v1/tournament/submit",
      headers: {
        authorization: `Bearer ${token}`,
        "idempotency-key": "tourney-submit-1"
      },
      payload: {
        week_key: manifest.week_key,
        seed: manifest.seed,
        nonce: "nonce-1",
        move_count: 12,
        duration_ms: 25000,
        state_checksum: "abcdef1234"
      }
    });

    expect(submit.statusCode).toBe(200);
    expect(submit.json().accepted).toBe(true);
    expect(submit.json().rank).toBeGreaterThan(0);
  });

  it("spends currency and validates iap receipts", async () => {
    const token = await signinAndGetAccessToken("valid:user-economy");

    const spend = await app.inject({
      method: "POST",
      url: "/api/v1/economy/spend",
      headers: {
        authorization: `Bearer ${token}`,
        "idempotency-key": "economy-spend-1"
      },
      payload: {
        currency: "SOFT",
        amount: 50,
        reason: "HINT_PURCHASE"
      }
    });

    expect(spend.statusCode).toBe(200);
    expect(spend.json().new_balance).toBe(450);

    const iap = await app.inject({
      method: "POST",
      url: "/api/v1/iap/validate",
      headers: {
        authorization: `Bearer ${token}`,
        "idempotency-key": "economy-iap-1"
      },
      payload: {
        platform: "ANDROID",
        receipt: "valid:receipt-1",
        sku: "hard_250"
      }
    });

    expect(iap.statusCode).toBe(200);
    expect(iap.json().grant.amount).toBe(250);
  });

  it("verifies replay payloads and detects mismatched checksums", async () => {
    const seed = 42;
    const moves = [{ from: "B1", to: "B3" }];
    const validChecksum = computeReplayChecksum(seed, moves);

    const valid = await app.inject({
      method: "POST",
      url: "/api/v1/competitive/verify-replay",
      headers: {
        "idempotency-key": "verify-replay-1"
      },
      payload: {
        seed,
        moves,
        final_checksum: validChecksum
      }
    });

    expect(valid.statusCode).toBe(200);
    expect(valid.json().valid).toBe(true);

    const invalid = await app.inject({
      method: "POST",
      url: "/api/v1/competitive/verify-replay",
      headers: {
        "idempotency-key": "verify-replay-2"
      },
      payload: {
        seed,
        moves,
        final_checksum: "badchecksum"
      }
    });

    expect(invalid.statusCode).toBe(200);
    expect(invalid.json().valid).toBe(false);
    expect(invalid.json().reason_code).toBe("CHECKSUM_MISMATCH");
  });
});
