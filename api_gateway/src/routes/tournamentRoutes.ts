import { FastifyPluginAsync } from "fastify";
import { z } from "zod";

import { ApiError } from "../errors.js";

const submitSchema = z.object({
  week_key: z.string().min(1),
  seed: z.number().int(),
  nonce: z.string().min(1),
  move_count: z.number().int().positive(),
  duration_ms: z.number().int().positive(),
  state_checksum: z.string().min(8)
});

export const tournamentRoutes: FastifyPluginAsync = async (fastify) => {
  fastify.get("/api/v1/tournament/current", async () => {
    return fastify.container.tournamentService.currentManifest();
  });

  fastify.post("/api/v1/tournament/submit", { preHandler: fastify.requireAuth }, async (request) => {
    const auth = request.auth;
    if (!auth) {
      throw new ApiError(401, "AUTH_REQUIRED", "Authorization header is required");
    }
    fastify.rateLimit.check("tournament-user", auth.userId);

    const parse = submitSchema.safeParse(request.body);
    if (!parse.success) {
      throw new ApiError(422, "TOURNAMENT_SUBMISSION_INVALID", "Invalid tournament submission payload");
    }

    const result = fastify.container.tournamentService.submitScore({
      weekKey: parse.data.week_key,
      seed: parse.data.seed,
      userId: auth.userId,
      nonce: parse.data.nonce,
      moveCount: parse.data.move_count,
      durationMs: parse.data.duration_ms,
      stateChecksum: parse.data.state_checksum
    });

    request.log.info({
      event_name: "tournament.submitted",
      user_id: auth.userId,
      week_key: parse.data.week_key,
      accepted: result.accepted,
      rank: result.rank
    });

    return result;
  });
};
