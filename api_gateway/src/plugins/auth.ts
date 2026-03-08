import type { FastifyPluginAsync } from "fastify";

import { ApiError } from "../errors.js";

export const authPlugin: FastifyPluginAsync = async (app) => {
  app.decorate("requireAuth", async (request) => {
    const authHeader = request.headers.authorization;
    if (!authHeader) {
      throw new ApiError(401, "AUTH_REQUIRED", "Authorization header is required");
    }

    const [scheme, token] = authHeader.split(" ");
    if (scheme !== "Bearer" || !token) {
      throw new ApiError(401, "AUTH_INVALID", "Authorization header must use Bearer token");
    }

    const claims = await app.container.jwtService.verifyAccessToken(token);
    request.auth = { userId: claims.userId };
    return request.auth;
  });
};
