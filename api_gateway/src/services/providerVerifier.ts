import { createRemoteJWKSet, jwtVerify } from "jose";

import type { ProviderName } from "../config.js";
import { ApiError } from "../errors.js";
import type { ProviderClaims } from "../types.js";

const PROVIDERS: Record<ProviderName, { issuer: string; jwksUri: string }> = {
  APPLE: {
    issuer: "https://appleid.apple.com",
    jwksUri: "https://appleid.apple.com/auth/keys"
  },
  GOOGLE: {
    issuer: "https://accounts.google.com",
    jwksUri: "https://www.googleapis.com/oauth2/v3/certs"
  }
};

export interface ProviderVerifier {
  verifyIdToken(provider: ProviderName, idToken: string, audience: string): Promise<ProviderClaims>;
}

export class StrictProviderVerifier implements ProviderVerifier {
  private jwksCache = new Map<ProviderName, ReturnType<typeof createRemoteJWKSet>>();

  private getJwks(provider: ProviderName): ReturnType<typeof createRemoteJWKSet> {
    const cached = this.jwksCache.get(provider);
    if (cached) {
      return cached;
    }

    const jwks = createRemoteJWKSet(new URL(PROVIDERS[provider].jwksUri));
    this.jwksCache.set(provider, jwks);
    return jwks;
  }

  async verifyIdToken(provider: ProviderName, idToken: string, audience: string): Promise<ProviderClaims> {
    try {
      const providerMeta = PROVIDERS[provider];
      const result = await jwtVerify(idToken, this.getJwks(provider), {
        issuer: providerMeta.issuer,
        audience
      });

      const subject = result.payload.sub;
      const expiresAt = result.payload.exp;
      if (typeof subject !== "string" || typeof expiresAt !== "number") {
        throw new ApiError(401, "AUTH_PROVIDER_CLAIMS_INVALID", "Provider token missing required claims");
      }

      return {
        provider,
        subject,
        issuer: providerMeta.issuer,
        audience,
        expiresAt
      };
    } catch (error) {
      if (error instanceof ApiError) {
        throw error;
      }
      throw new ApiError(401, "AUTH_PROVIDER_TOKEN_INVALID", "Provider token verification failed");
    }
  }
}
