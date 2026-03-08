import { FastifyPluginAsync } from "fastify";
import { z } from "zod";

import { ApiError } from "../errors.js";

const spendSchema = z.object({
  currency: z.enum(["SOFT", "HARD"]),
  amount: z.number().int().positive(),
  reason: z.enum(["HINT_PURCHASE", "UNDO_PURCHASE", "COSMETIC"])
});

const iapSchema = z.object({
  platform: z.enum(["IOS", "ANDROID"]),
  receipt: z.string().min(1),
  sku: z.string().min(1)
});

export const economyRoutes: FastifyPluginAsync = async (fastify) => {
  fastify.post("/api/v1/economy/spend", async (request) => {
    const auth = await fastify.requireAuth(request);
    fastify.rateLimit.check("economy-user", auth.userId);

    const idem = fastify.idempotency.preHandle(request);
    if (idem?.replay) {
      return idem.cachedResponse.payload;
    }

    const parse = spendSchema.safeParse(request.body);
    if (!parse.success) {
      throw new ApiError(422, "ECONOMY_SPEND_INVALID", "Invalid spend payload");
    }

    const result = fastify.container.economyService.spend({
      userId: auth.userId,
      idempotencyKey: idem?.key ?? `fallback:${request.id}`,
      currency: parse.data.currency,
      amount: parse.data.amount,
      reason: parse.data.reason
    });

    if (idem && !idem.replay) {
      fastify.idempotency.persist(idem.key, idem.requestHash, 200, result);
    }

    return result;
  });

  fastify.post("/api/v1/iap/validate", async (request) => {
    const auth = await fastify.requireAuth(request);
    fastify.rateLimit.check("iap-user", auth.userId);

    const parse = iapSchema.safeParse(request.body);
    if (!parse.success) {
      throw new ApiError(422, "IAP_VALIDATE_INVALID", "Invalid iap validation payload");
    }

    const validation = fastify.container.economyService.validateIap(parse.data);
    if (!validation.valid || !validation.grant) {
      throw new ApiError(422, "IAP_INVALID", "Receipt validation failed");
    }

    const hardBalance = fastify.container.economyService.grantHardCurrency(
      auth.userId,
      validation.grant.amount,
      `iap:${parse.data.platform}:${parse.data.receipt}:${parse.data.sku}`
    );

    return {
      valid: true,
      grant: validation.grant,
      new_balance: hardBalance
    };
  });
};
