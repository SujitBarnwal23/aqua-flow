import { createPrivateKey, createPublicKey, generateKeyPairSync, randomUUID } from "node:crypto";

import type { KeyLike } from "jose";
import { SignJWT, decodeProtectedHeader, jwtVerify } from "jose";

import type { AppConfig } from "../config.js";
import { ApiError } from "../errors.js";

type AccessClaims = {
  sub: string;
  session_id: string;
};

type RefreshClaims = {
  sub: string;
  session_id: string;
  jti: string;
  typ: "refresh";
};

export class JwtService {
  private readonly privateKeys = new Map<string, KeyLike>();
  private readonly publicKeys = new Map<string, KeyLike>();

  constructor(private readonly config: AppConfig) {
    this.initializeKeyRing();
  }

  private initializeKeyRing(): void {
    if (this.config.jwtKeyRingJson) {
      const parsed = JSON.parse(this.config.jwtKeyRingJson) as Record<
        string,
        { privateKeyPem?: string; publicKeyPem: string }
      >;

      for (const [kid, pair] of Object.entries(parsed)) {
        if (pair.privateKeyPem) {
          this.privateKeys.set(kid, createPrivateKey(pair.privateKeyPem));
        }
        this.publicKeys.set(kid, createPublicKey(pair.publicKeyPem));
      }
    }

    if (this.publicKeys.size === 0 || this.privateKeys.size === 0) {
      const devPair = generateKeyPairSync("rsa", { modulusLength: 2048 });
      this.privateKeys.set("dev-kid-1", devPair.privateKey);
      this.publicKeys.set("dev-kid-1", devPair.publicKey);
    }
  }

  private getActivePrivateKey(): { kid: string; key: KeyLike } {
    const configured = this.privateKeys.get(this.config.jwtActiveKid);
    if (configured) {
      return { kid: this.config.jwtActiveKid, key: configured };
    }

    const first = this.privateKeys.entries().next();
    if (first.done) {
      throw new ApiError(500, "JWT_KEY_RING_EMPTY", "No signing keys configured");
    }
    return { kid: first.value[0], key: first.value[1] };
  }

  private getVerificationKeyFromToken(token: string): KeyLike {
    const header = decodeProtectedHeader(token);
    const kid = header.kid;
    if (!kid || typeof kid !== "string") {
      throw new ApiError(401, "JWT_KID_MISSING", "Token missing key ID");
    }

    const key = this.publicKeys.get(kid);
    if (!key) {
      throw new ApiError(401, "JWT_KID_UNKNOWN", "Token key ID not recognized");
    }
    return key;
  }

  async issueAccessToken(userId: string, sessionId: string): Promise<string> {
    const signing = this.getActivePrivateKey();
    return new SignJWT({ session_id: sessionId } as AccessClaims)
      .setProtectedHeader({ alg: "RS256", kid: signing.kid })
      .setIssuer(this.config.jwtIssuer)
      .setAudience(this.config.jwtAudience)
      .setSubject(userId)
      .setIssuedAt()
      .setExpirationTime(`${this.config.accessTokenTtlSec}s`)
      .sign(signing.key);
  }

  async issueRefreshToken(userId: string, sessionId: string, jti: string): Promise<string> {
    const signing = this.getActivePrivateKey();
    return new SignJWT({ session_id: sessionId, jti, typ: "refresh" } as RefreshClaims)
      .setProtectedHeader({ alg: "RS256", kid: signing.kid })
      .setIssuer(this.config.jwtIssuer)
      .setAudience(this.config.jwtAudience)
      .setSubject(userId)
      .setIssuedAt()
      .setExpirationTime(`${this.config.refreshTokenTtlSec}s`)
      .sign(signing.key);
  }

  async mintTokenPair(userId: string, sessionId: string): Promise<{ accessToken: string; refreshToken: string; refreshJti: string }> {
    const refreshJti = randomUUID();
    const [accessToken, refreshToken] = await Promise.all([
      this.issueAccessToken(userId, sessionId),
      this.issueRefreshToken(userId, sessionId, refreshJti)
    ]);

    return { accessToken, refreshToken, refreshJti };
  }

  async verifyAccessToken(token: string): Promise<{ userId: string; sessionId: string }> {
    try {
      const verificationKey = this.getVerificationKeyFromToken(token);
      const verified = await jwtVerify(token, verificationKey, {
        issuer: this.config.jwtIssuer,
        audience: this.config.jwtAudience
      });

      const userId = verified.payload.sub;
      const sessionId = verified.payload.session_id;
      if (typeof userId !== "string" || typeof sessionId !== "string") {
        throw new ApiError(401, "JWT_INVALID", "Invalid access token payload");
      }
      return { userId, sessionId };
    } catch {
      throw new ApiError(401, "JWT_INVALID", "Access token invalid");
    }
  }

  async verifyRefreshToken(token: string): Promise<{ userId: string; sessionId: string; refreshJti: string }> {
    try {
      const verificationKey = this.getVerificationKeyFromToken(token);
      const verified = await jwtVerify(token, verificationKey, {
        issuer: this.config.jwtIssuer,
        audience: this.config.jwtAudience
      });

      const userId = verified.payload.sub;
      const sessionId = verified.payload.session_id;
      const refreshJti = verified.payload.jti;
      const typ = verified.payload.typ;
      if (
        typeof userId !== "string" ||
        typeof sessionId !== "string" ||
        typeof refreshJti !== "string" ||
        typ !== "refresh"
      ) {
        throw new ApiError(401, "JWT_REFRESH_INVALID", "Invalid refresh token payload");
      }
      return { userId, sessionId, refreshJti };
    } catch {
      throw new ApiError(401, "JWT_REFRESH_INVALID", "Refresh token invalid");
    }
  }
}
