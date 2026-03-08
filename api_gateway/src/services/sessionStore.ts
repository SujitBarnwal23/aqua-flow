import { randomUUID } from "node:crypto";

import { ApiError } from "../errors.js";
import type { ProviderName } from "../config.js";
import type { AuthIdentityRecord, ProviderClaims, SessionRecord, UserRecord } from "../types.js";

const SESSION_SKEW_SEC = 30;

export class SessionStore {
  private users = new Map<string, UserRecord>();
  private identities = new Map<string, AuthIdentityRecord>();
  private sessionsById = new Map<string, SessionRecord>();
  private sessionsByRefreshJti = new Map<string, string>();

  private identityKey(provider: ProviderName, providerSubject: string): string {
    return `${provider}:${providerSubject}`;
  }

  getOrCreateUserForIdentity(claims: ProviderClaims): UserRecord {
    const key = this.identityKey(claims.provider, claims.subject);
    const existingIdentity = this.identities.get(key);
    if (existingIdentity) {
      const existingUser = this.users.get(existingIdentity.userId);
      if (!existingUser) {
        throw new ApiError(500, "AUTH_STORE_INCONSISTENT", "Identity exists without user");
      }
      return existingUser;
    }

    const user: UserRecord = {
      id: randomUUID(),
      createdAt: new Date().toISOString()
    };
    this.users.set(user.id, user);

    const identity: AuthIdentityRecord = {
      id: randomUUID(),
      userId: user.id,
      provider: claims.provider,
      providerSubject: claims.subject,
      createdAt: new Date().toISOString()
    };
    this.identities.set(key, identity);

    return user;
  }

  createSession(userId: string, refreshJti: string, refreshTokenTtlSec: number): SessionRecord {
    const session: SessionRecord = {
      id: randomUUID(),
      userId,
      refreshJti,
      revoked: false,
      expiresAt: Math.floor(Date.now() / 1000) + refreshTokenTtlSec,
      usedRefreshJtis: new Set<string>()
    };

    this.sessionsById.set(session.id, session);
    this.sessionsByRefreshJti.set(refreshJti, session.id);
    return session;
  }

  rotateRefresh(sessionId: string, presentedJti: string, nextJti: string): SessionRecord {
    const session = this.sessionsById.get(sessionId);
    if (!session) {
      throw new ApiError(401, "SESSION_NOT_FOUND", "Session not found");
    }

    const nowSec = Math.floor(Date.now() / 1000);
    if (session.revoked || session.expiresAt + SESSION_SKEW_SEC < nowSec) {
      session.revoked = true;
      throw new ApiError(401, "SESSION_REVOKED", "Session revoked or expired");
    }

    if (session.usedRefreshJtis.has(presentedJti)) {
      session.revoked = true;
      throw new ApiError(401, "REFRESH_REUSE_DETECTED", "Refresh token reuse detected");
    }

    if (session.refreshJti !== presentedJti) {
      session.revoked = true;
      throw new ApiError(401, "REFRESH_REUSE_DETECTED", "Refresh token replay detected");
    }

    session.usedRefreshJtis.add(presentedJti);
    session.refreshJti = nextJti;
    this.sessionsByRefreshJti.set(nextJti, session.id);
    return session;
  }

  findSessionByRefreshJti(refreshJti: string): SessionRecord | null {
    const sessionId = this.sessionsByRefreshJti.get(refreshJti);
    if (!sessionId) {
      return null;
    }
    return this.sessionsById.get(sessionId) ?? null;
  }

  revokeSession(sessionId: string): void {
    const session = this.sessionsById.get(sessionId);
    if (!session) {
      return;
    }
    session.revoked = true;
  }
}
