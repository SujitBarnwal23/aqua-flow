import Fastify, { type FastifyInstance } from "fastify";
import { ZodError } from "zod";

import { createContainer, type ServiceContainer } from "./container.js";
import { loadConfig } from "./config.js";
import { ApiError, isApiError } from "./errors.js";
import { authPlugin } from "./plugins/auth.js";
import { idempotencyPlugin } from "./plugins/idempotency.js";
import { rateLimitPlugin } from "./plugins/rateLimit.js";
import { securityHeadersPlugin } from "./plugins/securityHeaders.js";
import { authRoutes } from "./routes/authRoutes.js";
import { economyRoutes } from "./routes/economyRoutes.js";
import { levelRoutes } from "./routes/levelRoutes.js";
import { securityRoutes } from "./routes/securityRoutes.js";
import { telemetryRoutes } from "./routes/telemetryRoutes.js";
import { tournamentRoutes } from "./routes/tournamentRoutes.js";

export type BuildAppOptions = {
  container?: ServiceContainer;
};

export async function buildApp(options: BuildAppOptions = {}): Promise<FastifyInstance> {
  const config = loadConfig();
  const app = Fastify({
    logger: true,
    bodyLimit: 64 * 1024
  });

  app.decorate("container", options.container ?? createContainer(config));

  await rateLimitPlugin(app, {});
  await idempotencyPlugin(app, {});
  await authPlugin(app, {});
  await securityHeadersPlugin(app, {});

  app.get("/healthz", async () => ({ status: "ok" }));

  app.addHook("onRequest", async (request) => {
    const traceIdHeader = request.headers["x-trace-id"];
    const traceId = typeof traceIdHeader === "string" ? traceIdHeader : request.id;
    request.log.info({ event: "request_started", trace_id: traceId, method: request.method, path: request.url });
  });

  app.setErrorHandler((error, request, reply) => {
    if (error instanceof ZodError) {
      reply.code(422).send({
        error_code: "INVALID_REQUEST_SCHEMA",
        message: error.message
      });
      return;
    }

    if (isApiError(error)) {
      reply.code(error.statusCode).send({
        error_code: error.errorCode,
        message: error.message
      });
      return;
    }

    request.log.error({ event: "internal_error", error });
    reply.code(500).send({
      error_code: "INTERNAL_ERROR",
      message: "Unexpected error"
    });
  });

  app.setNotFoundHandler((_request, reply) => {
    reply.code(404).send({
      error_code: "NOT_FOUND",
      message: "Route not found"
    });
  });

  await app.register(authRoutes);
  await app.register(levelRoutes);
  await app.register(telemetryRoutes);
  await app.register(tournamentRoutes);
  await app.register(economyRoutes);
  await app.register(securityRoutes);

  app.addHook("onRequest", async (request) => {
    if (!request.headers["x-trace-id"]) {
      request.log.warn({ event: "trace_context_missing", request_id: request.id });
    }
  });

  return app;
}

export function requireApiError(statusCode: number, errorCode: string, message: string): never {
  throw new ApiError(statusCode, errorCode, message);
}
