import { randomUUID } from "node:crypto";

import type { FastifyPluginAsync } from "fastify";
import { z } from "zod";

import type { ProviderName } from "../config.js";
import { ApiError } from "../errors.js";

const signinBodySchema = z.object({
  provider: z.enum(["APPLE", "GOOGLE"]),
  id_token: z.string().min(1)
});

const refreshBodySchema = z.object({
  refresh_token: z.string().min(1)
});

export const authRoutes: FastifyPluginAsync = async (app) => {
  app.post("/api/v1/auth/signin", async (request, reply) => {
    app.rateLimit.check("signin-ip", request.ip);
    const idem = app.idempotency.preHandle(request);
    if (idem?.replay) {
      reply.header("Idempotency-Replayed", "true");
      return reply.code(idem.cachedResponse.statusCode).send(idem.cachedResponse.payload);
    }

    const body = signinBodySchema.parse(request.body ?? {});
    const claims = await app.container.providerVerifier.verifyIdToken(
      body.provider as ProviderName,
      body.id_token,
      app.container.config.jwtAudience
    );

    const user = app.container.sessionStore.getOrCreateUserForIdentity(claims);
    const refreshJti = randomUUID();
    const session = app.container.sessionStore.createSession(
      user.id,
      refreshJti,
      app.container.config.refreshTokenTtlSec
    );

    const [accessToken, refreshToken] = await Promise.all([
      app.container.jwtService.issueAccessToken(user.id, session.id),
      app.container.jwtService.issueRefreshToken(user.id, session.id, refreshJti)
    ]);

    const payload = {
      user_id: user.id,
      access_token: accessToken,
      refresh_token: refreshToken,
      expires_in: app.container.config.accessTokenTtlSec
    };

    if (idem && !idem.replay) {
      app.idempotency.persist(idem.key, idem.requestHash, 200, payload);
    }

    app.log.info({ event: "signin_attempt", provider: body.provider, user_id: user.id });
    return payload;
  });

  app.post("/api/v1/auth/refresh", async (request, reply) => {
    app.rateLimit.check("refresh-ip", request.ip);
    const idem = app.idempotency.preHandle(request);
    if (idem?.replay) {
      reply.header("Idempotency-Replayed", "true");
      return reply.code(idem.cachedResponse.statusCode).send(idem.cachedResponse.payload);
    }

    const body = refreshBodySchema.parse(request.body ?? {});
    const token = await app.container.jwtService.verifyRefreshToken(body.refresh_token);

    const existing = app.container.sessionStore.findSessionByRefreshJti(token.refreshJti);
    if (!existing) {
      throw new ApiError(401, "REFRESH_SESSION_NOT_FOUND", "Refresh token not recognized");
    }

    const nextJti = randomUUID();
    try {
      app.container.sessionStore.rotateRefresh(existing.id, token.refreshJti, nextJti);
    } catch (error) {
      if (error instanceof ApiError && error.errorCode === "REFRESH_REUSE_DETECTED") {
        app.container.sessionStore.revokeSession(existing.id);
        app.log.warn({
          event: "auth.refresh_reuse_detected",
          user_id: token.userId,
          session_id: existing.id,
          ip_hash: request.ip
        });
      }
      throw error;
    }

    const [accessToken, refreshToken] = await Promise.all([
      app.container.jwtService.issueAccessToken(token.userId, existing.id),
      app.container.jwtService.issueRefreshToken(token.userId, existing.id, nextJti)
    ]);

    const payload = {
      access_token: accessToken,
      refresh_token: refreshToken,
      expires_in: app.container.config.accessTokenTtlSec
    };

    if (idem && !idem.replay) {
      app.idempotency.persist(idem.key, idem.requestHash, 200, payload);
    }

    app.log.info({ event: "refresh_rotated", user_id: token.userId, session_id: existing.id });
    return payload;
  });
};
