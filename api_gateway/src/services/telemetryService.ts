import { randomUUID } from "node:crypto";

import { ApiError } from "../errors.js";
import { PrivacyValidator } from "./privacyValidator.js";

type TelemetryEventInput = {
  event_id: string;
  event_name: string;
  session_id: string;
  timestamp: string;
  payload: Record<string, unknown>;
};

type TelemetryBatchInput = {
  batch_id: string;
  events: TelemetryEventInput[];
};

type FeatureVector = {
  time_to_first_move_ms: number;
  total_time_ms: number;
  undo_rate: number;
  reset_rate: number;
  optimal_deviation: number;
};

export type ProfileLabel = "SPRINTER" | "RELAXER" | "STRUGGLER";

export class TelemetryService {
  private readonly eventIds = new Set<string>();
  private readonly perUserEvents = new Map<string, TelemetryEventInput[]>();
  private readonly privacy = new PrivacyValidator();

  ingestBatch(userId: string, input: TelemetryBatchInput): { batch_id: string; accepted: number; rejected: number } {
    if (input.events.length > 200) {
      throw new ApiError(413, "TELEMETRY_BATCH_TOO_LARGE", "Max 200 events per batch");
    }

    let accepted = 0;
    let rejected = 0;
    const bucket = this.perUserEvents.get(userId) ?? [];

    for (const event of input.events) {
      this.validateEvent(event);
      this.privacy.validateNoPii(event.payload);
      if (this.eventIds.has(event.event_id)) {
        rejected += 1;
        continue;
      }
      this.eventIds.add(event.event_id);
      bucket.push(event);
      accepted += 1;
    }

    this.perUserEvents.set(userId, bucket);
    return { batch_id: input.batch_id, accepted, rejected };
  }

  assignProfile(userId: string): { profile_label: ProfileLabel; confidence: number; feature_vector: FeatureVector } {
    const events = this.perUserEvents.get(userId) ?? [];
    const featureVector = this.computeFeatureVector(events);

    let label: ProfileLabel = "RELAXER";
    if (featureVector.time_to_first_move_ms < 2200 && featureVector.undo_rate < 0.12) {
      label = "SPRINTER";
    } else if (featureVector.undo_rate > 0.28 || featureVector.reset_rate > 0.18 || featureVector.optimal_deviation > 0.4) {
      label = "STRUGGLER";
    }

    const confidence = label === "RELAXER" ? 0.72 : 0.84;
    return {
      profile_label: label,
      confidence,
      feature_vector: featureVector
    };
  }

  suggestParams(userId: string, strictJson: string): { suggested: Record<string, unknown>; source: string; guardrail_status: string } {
    const profile = this.assignProfile(userId);

    let parsed: unknown;
    try {
      parsed = JSON.parse(strictJson);
    } catch {
      throw new ApiError(422, "GPT_PARSE_REJECTED", "Malformed GPT JSON response");
    }

    if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) {
      throw new ApiError(422, "GPT_PARSE_REJECTED", "GPT response must be object");
    }

    return {
      suggested: {
        ...parsed,
        profile_label: profile.profile_label
      },
      source: "GPT",
      guardrail_status: "PENDING"
    };
  }

  private validateEvent(event: TelemetryEventInput): void {
    if (!event.event_id || !event.event_name || !event.session_id || !event.timestamp) {
      throw new ApiError(422, "TELEMETRY_SCHEMA_INVALID", "Event missing required fields");
    }

    if (typeof event.payload !== "object" || event.payload === null || Array.isArray(event.payload)) {
      throw new ApiError(422, "TELEMETRY_SCHEMA_INVALID", "Event payload must be object");
    }
  }

  private computeFeatureVector(events: TelemetryEventInput[]): FeatureVector {
    if (events.length === 0) {
      return {
        time_to_first_move_ms: 5000,
        total_time_ms: 0,
        undo_rate: 0,
        reset_rate: 0,
        optimal_deviation: 0.5
      };
    }

    const firstMove = events.find((event) => event.event_name === "move.applied");
    const undoCount = events.filter((event) => event.event_name === "undo.applied").length;
    const resetCount = events.filter((event) => event.event_name === "level.reset").length;
    const moveCount = events.filter((event) => event.event_name === "move.applied").length;

    const firstTimestamp = Date.parse(events[0].timestamp);
    const firstMoveTimestamp = firstMove ? Date.parse(firstMove.timestamp) : firstTimestamp + 5000;
    const lastTimestamp = Date.parse(events[events.length - 1].timestamp);

    return {
      time_to_first_move_ms: Math.max(0, firstMoveTimestamp - firstTimestamp),
      total_time_ms: Math.max(0, lastTimestamp - firstTimestamp),
      undo_rate: moveCount === 0 ? 0 : undoCount / moveCount,
      reset_rate: moveCount === 0 ? 0 : resetCount / moveCount,
      optimal_deviation: Number(((undoCount + resetCount + 1) / (moveCount + 1)).toFixed(3))
    };
  }
}

export function fakeGptSuggestion(profile: ProfileLabel): string {
  if (profile === "STRUGGLER") {
    return JSON.stringify({
      bottle_count: 8,
      color_count: 5,
      entropy_target: 0.52,
      modifier_weights: { hidden: 0.1, oil: 0.05, frozen: 0.05, chameleon: 0.0, overflow: 0.0 }
    });
  }

  if (profile === "SPRINTER") {
    return JSON.stringify({
      bottle_count: 10,
      color_count: 7,
      entropy_target: 0.72,
      modifier_weights: { hidden: 0.2, oil: 0.2, frozen: 0.2, chameleon: 0.2, overflow: 0.2 }
    });
  }

  return JSON.stringify({
    bottle_count: 9,
    color_count: 6,
    entropy_target: 0.62,
    modifier_weights: { hidden: 0.1, oil: 0.1, frozen: 0.1, chameleon: 0.05, overflow: 0.05 }
  });
}

export function telemetryBatchId(): string {
  return randomUUID();
}
