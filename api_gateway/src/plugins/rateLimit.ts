import type { FastifyPluginAsync } from "fastify";

import { ApiError } from "../errors.js";

type Counter = {
  count: number;
  windowStartMs: number;
};

export const rateLimitPlugin: FastifyPluginAsync = async (app) => {
  const counters = new Map<string, Counter>();
  const windowMs = app.container.config.rateLimitWindowSec * 1000;
  const maxRequests = app.container.config.rateLimitMaxRequests;

  app.decorate("rateLimit", {
    check(scope: string, key: string) {
      const now = Date.now();
      const bucket = `${scope}:${key}`;
      const current = counters.get(bucket);

      if (!current || now - current.windowStartMs >= windowMs) {
        counters.set(bucket, { count: 1, windowStartMs: now });
        return;
      }

      current.count += 1;
      if (current.count > maxRequests) {
        throw new ApiError(429, "RATE_LIMITED", "Too many requests");
      }
    }
  });
};
