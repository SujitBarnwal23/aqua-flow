import type { FastifyPluginAsync } from "fastify";
import { z } from "zod";

const levelRequestBodySchema = z.object({
  request_id: z.string().uuid(),
  seed: z.number().int().nonnegative(),
  difficulty_profile: z.string().min(1)
});

export const levelRoutes: FastifyPluginAsync = async (app) => {
  app.post("/api/v1/levels/request", { preHandler: app.requireAuth }, async (request, reply) => {
    const userId = request.auth?.userId ?? "anonymous";
    app.rateLimit.check("levels-user", userId);

    const idem = app.idempotency.preHandle(request);
    if (idem?.replay) {
      reply.header("Idempotency-Replayed", "true");
      return reply.code(idem.cachedResponse.statusCode).send(idem.cachedResponse.payload);
    }

    const body = levelRequestBodySchema.parse(request.body ?? {});

    const started = Date.now();
    const traceIdHeader = request.headers["x-trace-id"];
    const traceId = typeof traceIdHeader === "string" ? traceIdHeader : request.id;
    const upstream = await app.container.logicClient.requestLevel({
      requestId: body.request_id,
      seed: body.seed,
      profile: body.difficulty_profile,
      traceId,
      gatewayRequestId: request.id
    });

    const payload = {
      request_id: upstream.request_id,
      state_checksum: upstream.state_checksum,
      level: upstream.level
    };

    if (idem && !idem.replay) {
      app.idempotency.persist(idem.key, idem.requestHash, 200, payload);
    }

    app.log.info({
      event: "level_request_upstream_ok",
      user_id: userId,
      request_id: body.request_id,
      upstream_latency_ms: Date.now() - started
    });

    return payload;
  });
};
