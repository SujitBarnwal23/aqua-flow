import "fastify";

declare module "fastify" {
  interface FastifyRequest {
    auth?: { userId: string };
  }

  interface FastifyInstance {
    container: import("./container.js").ServiceContainer;
    idempotency: {
      preHandle: (request: FastifyRequest) =>
        | {
            key: string;
            requestHash: string;
            replay: false;
          }
        | {
            key: string;
            requestHash: string;
            replay: true;
            cachedResponse: {
              bodyHash: string;
              statusCode: number;
              payload: unknown;
              expiresAt: number;
            };
          }
        | null;
      persist: (key: string, hash: string, statusCode: number, payload: unknown) => void;
    };
    rateLimit: {
      check: (scope: string, key: string) => void;
    };
    requireAuth: (request: FastifyRequest) => Promise<{ userId: string }>;
  }
}

export {};
