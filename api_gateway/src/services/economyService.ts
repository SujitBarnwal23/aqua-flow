import { randomUUID } from "node:crypto";

import { ApiError } from "../errors.js";

type Currency = "SOFT" | "HARD";
type Direction = "CREDIT" | "DEBIT";

export class EconomyService {
  private wallets = new Map<string, { soft: number; hard: number }>();
  private entries = new Map<string, { id: string; currency: Currency; direction: Direction; amount: number; reason: string }>();

  spend(input: {
    userId: string;
    idempotencyKey: string;
    currency: Currency;
    amount: number;
    reason: string;
  }): { accepted: boolean; new_balance: number } {
    const key = `${input.userId}:${input.idempotencyKey}`;
    const existing = this.entries.get(key);
    if (existing) {
      const balance = this.balance(input.userId, input.currency);
      return { accepted: true, new_balance: balance };
    }

    const wallet = this.wallets.get(input.userId) ?? { soft: 500, hard: 0 };
    if (input.currency === "SOFT") {
      if (wallet.soft < input.amount) {
        throw new ApiError(409, "INSUFFICIENT_BALANCE", "Insufficient soft balance");
      }
      wallet.soft -= input.amount;
    } else {
      if (wallet.hard < input.amount) {
        throw new ApiError(409, "INSUFFICIENT_BALANCE", "Insufficient hard balance");
      }
      wallet.hard -= input.amount;
    }

    this.wallets.set(input.userId, wallet);
    this.entries.set(key, {
      id: randomUUID(),
      currency: input.currency,
      direction: "DEBIT",
      amount: input.amount,
      reason: input.reason
    });

    return {
      accepted: true,
      new_balance: this.balance(input.userId, input.currency)
    };
  }

  validateIap(input: { platform: "IOS" | "ANDROID"; receipt: string; sku: string }): { valid: boolean; grant: { currency: Currency; amount: number } | null } {
    if (!input.receipt.startsWith("valid:")) {
      return { valid: false, grant: null };
    }

    const amount = skuToAmount(input.sku);
    return {
      valid: true,
      grant: { currency: "HARD", amount }
    };
  }

  grantHardCurrency(userId: string, amount: number, idempotencyKey: string): number {
    const key = `${userId}:${idempotencyKey}`;
    if (this.entries.has(key)) {
      return this.balance(userId, "HARD");
    }

    const wallet = this.wallets.get(userId) ?? { soft: 500, hard: 0 };
    wallet.hard += amount;
    this.wallets.set(userId, wallet);
    this.entries.set(key, {
      id: randomUUID(),
      currency: "HARD",
      direction: "CREDIT",
      amount,
      reason: "IAP_GRANT"
    });

    return wallet.hard;
  }

  private balance(userId: string, currency: Currency): number {
    const wallet = this.wallets.get(userId) ?? { soft: 500, hard: 0 };
    return currency === "SOFT" ? wallet.soft : wallet.hard;
  }
}

function skuToAmount(sku: string): number {
  const match = sku.match(/(\d+)/);
  if (!match) {
    return 100;
  }
  return Number.parseInt(match[1], 10);
}
