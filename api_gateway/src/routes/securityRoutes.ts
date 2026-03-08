import { FastifyPluginAsync } from "fastify";
import { z } from "zod";

import { ApiError } from "../errors.js";

const verifySchema = z.object({
  seed: z.number().int(),
  moves: z.array(
    z.object({
      from: z.string().min(1),
      to: z.string().min(1)
    })
  ).max(200),
  final_checksum: z.string().min(8)
});

export const securityRoutes: FastifyPluginAsync = async (fastify) => {
  fastify.post("/api/v1/competitive/verify-replay", async (request) => {
    fastify.rateLimit.check("security", request.ip);

    const parse = verifySchema.safeParse(request.body);
    if (!parse.success) {
      throw new ApiError(422, "REPLAY_SCHEMA_INVALID", "Invalid replay payload");
    }

    const result = fastify.container.antiCheatService.verifyReplay({
      seed: parse.data.seed,
      moves: parse.data.moves,
      finalChecksum: parse.data.final_checksum
    });

    return {
      valid: result.valid,
      reason_code: result.reasonCode
    };
  });
};
