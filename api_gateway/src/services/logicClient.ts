import type { AppConfig } from "../config.js";
import { ApiError } from "../errors.js";

const DEFAULT_PROFILE_PAYLOAD = {
  bottle_count: 8,
  color_count: 6,
  entropy_target: 0.62,
  modifier_weights: {
    hidden: 0,
    oil: 0,
    frozen: 0,
    chameleon: 0,
    overflow: 0
  }
};

export class LogicClient {
  constructor(private readonly config: AppConfig) {}

  async requestLevel(input: {
    requestId: string;
    seed: number;
    profile: string;
    traceId: string;
    gatewayRequestId: string;
  }): Promise<{ request_id: string; state_checksum: string; level: unknown }> {
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), this.config.logicServiceTimeoutMs);

    try {
      const response = await fetch(`${this.config.logicServiceBaseUrl}/logic/v1/generate-level`, {
        method: "POST",
        headers: {
          "content-type": "application/json",
          "x-trace-id": input.traceId,
          "x-request-id": input.gatewayRequestId
        },
        body: JSON.stringify({
          request_id: input.requestId,
          seed: input.seed,
          schema_version: "1.0",
          difficulty: DEFAULT_PROFILE_PAYLOAD,
          constraints: {
            max_solver_ms: 1200
          }
        }),
        signal: controller.signal
      });

      if (!response.ok) {
        throw new ApiError(502, "LOGIC_SERVICE_UPSTREAM_ERROR", `Logic service failed with ${response.status}`);
      }

      const json = (await response.json()) as { request_id?: string; state_checksum?: string; level?: unknown };
      if (!json.state_checksum) {
        throw new ApiError(502, "LOGIC_SERVICE_BAD_PAYLOAD", "Missing state_checksum from logic service");
      }

      return {
        request_id: json.request_id ?? input.requestId,
        state_checksum: json.state_checksum,
        level: json.level ?? {}
      };
    } catch (error) {
      if (error instanceof ApiError) {
        throw error;
      }
      if ((error as { name?: string }).name === "AbortError") {
        throw new ApiError(504, "LOGIC_SERVICE_TIMEOUT", "Logic service request timed out");
      }
      throw new ApiError(502, "LOGIC_SERVICE_UNAVAILABLE", "Logic service unavailable");
    } finally {
      clearTimeout(timeout);
    }
  }
}
