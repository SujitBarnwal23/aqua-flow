import { FastifyPluginAsync } from "fastify";
import { z } from "zod";

import { ApiError } from "../errors.js";
import { fakeGptSuggestion } from "../services/telemetryService.js";

const eventSchema = z.object({
  event_id: z.string().min(1),
  event_name: z.string().min(1),
  session_id: z.string().min(1),
  timestamp: z.string().min(1),
  payload: z.record(z.unknown())
});

const batchSchema = z.object({
  batch_id: z.string().min(1),
  events: z.array(eventSchema).min(1).max(200)
});

const ddaSchema = z.object({
  user_id: z.string().min(1).optional()
});

export const telemetryRoutes: FastifyPluginAsync = async (fastify) => {
  fastify.post("/api/v1/telemetry/batch", async (request) => {
    const auth = await fastify.requireAuth(request);
    fastify.rateLimit.check("telemetry-user", auth.userId);

    const parse = batchSchema.safeParse(request.body);
    if (!parse.success) {
      throw new ApiError(422, "TELEMETRY_SCHEMA_INVALID", "Invalid telemetry batch");
    }

    const result = fastify.container.telemetryService.ingestBatch(auth.userId, parse.data);
    request.log.info({
      event_name: "telemetry.batch_ingested",
      user_id: auth.userId,
      batch_id: parse.data.batch_id,
      accepted: result.accepted,
      rejected: result.rejected
    });

    return result;
  });

  fastify.post("/api/v1/dda/suggest", async (request) => {
    const auth = await fastify.requireAuth(request);
    fastify.rateLimit.check("dda-user", auth.userId);

    const parse = ddaSchema.safeParse(request.body ?? {});
    if (!parse.success) {
      throw new ApiError(422, "DDA_INPUT_INVALID", "Invalid DDA request");
    }

    const profile = fastify.container.telemetryService.assignProfile(auth.userId);
    const strictJson = fakeGptSuggestion(profile.profile_label);
    const suggestion = fastify.container.telemetryService.suggestParams(auth.userId, strictJson);

    return {
      ...suggestion,
      profile
    };
  });
};
