import { ApiError } from "../errors.js";

const PROHIBITED_KEYS = [
  "email",
  "phone",
  "address",
  "full_name",
  "name",
  "receipt",
  "id_token",
  "access_token",
  "refresh_token"
];

export class PrivacyValidator {
  validateNoPii(payload: unknown): void {
    this.scan(payload, "");
  }

  private scan(value: unknown, path: string): void {
    if (value === null || value === undefined) {
      return;
    }

    if (typeof value === "string") {
      return;
    }

    if (Array.isArray(value)) {
      value.forEach((item, index) => this.scan(item, `${path}[${index}]`));
      return;
    }

    if (typeof value === "object") {
      for (const [rawKey, nested] of Object.entries(value)) {
        const key = rawKey.toLowerCase();
        if (PROHIBITED_KEYS.includes(key)) {
          throw new ApiError(422, "TELEMETRY_PII_REJECTED", `Prohibited field: ${path}${rawKey}`);
        }
        this.scan(nested, path ? `${path}.${rawKey}` : `${rawKey}.`);
      }
    }
  }
}
