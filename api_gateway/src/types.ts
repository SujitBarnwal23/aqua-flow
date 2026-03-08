import type { ProviderName } from "./config.js";

export type ProviderClaims = {
  provider: ProviderName;
  subject: string;
  issuer: string;
  audience: string;
  expiresAt: number;
};

export type SessionRecord = {
  id: string;
  userId: string;
  refreshJti: string;
  revoked: boolean;
  expiresAt: number;
  usedRefreshJtis: Set<string>;
};

export type UserRecord = {
  id: string;
  createdAt: string;
};

export type AuthIdentityRecord = {
  id: string;
  userId: string;
  provider: ProviderName;
  providerSubject: string;
  createdAt: string;
};

export type AuthContext = {
  userId: string;
};
