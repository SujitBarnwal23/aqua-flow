import { createHash } from "node:crypto";

import type { FastifyPluginAsync, FastifyRequest } from "fastify";

import { ApiError } from "../errors.js";

type IdempotencyRecord = {
  bodyHash: string;
  statusCode: number;
  payload: unknown;
  expiresAt: number;
};

function bodyHash(request: FastifyRequest): string {
  const body = request.body ? JSON.stringify(request.body) : "";
  return createHash("sha256").update(body).digest("hex");
}

export const idempotencyPlugin: FastifyPluginAsync = async (app) => {
  const records = new Map<string, IdempotencyRecord>();
  const ttlMs = app.container.config.idempotencyTtlSec * 1000;

  app.decorate("idempotency", {
    preHandle(request) {
      if (request.method !== "POST") {
        return null;
      }

      const key = request.headers["idempotency-key"];
      if (!key || Array.isArray(key)) {
        throw new ApiError(400, "IDEMPOTENCY_KEY_REQUIRED", "Idempotency-Key header required");
      }

      const now = Date.now();
      for (const [storedKey, value] of records.entries()) {
        if (value.expiresAt <= now) {
          records.delete(storedKey);
        }
      }

      const requestHash = bodyHash(request);
      const cached = records.get(key);
      if (!cached) {
        return { key, requestHash, replay: false };
      }

      if (cached.bodyHash !== requestHash) {
        throw new ApiError(409, "IDEMPOTENCY_KEY_CONFLICT", "Idempotency key reused with different payload");
      }

      return {
        key,
        requestHash,
        replay: true,
        cachedResponse: cached
      };
    },
    persist(key: string, hash: string, statusCode: number, payload: unknown) {
      records.set(key, {
        bodyHash: hash,
        statusCode,
        payload,
        expiresAt: Date.now() + ttlMs
      });
    }
  });
};
