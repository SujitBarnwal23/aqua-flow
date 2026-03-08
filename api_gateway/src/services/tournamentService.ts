import { ApiError } from "../errors.js";

type Submission = {
  userId: string;
  nonce: string;
  moveCount: number;
  durationMs: number;
  stateChecksum: string;
};

type Manifest = {
  week_key: string;
  seed: number;
  schema_version: string;
  modifier_policy: { allow_mixing: boolean; max_modifiers: number };
  published_at: string;
};

export class TournamentService {
  private manifest: Manifest | null = null;
  private submissions = new Map<string, Submission>();

  currentManifest(): Manifest {
    if (!this.manifest) {
      this.publishCurrentWeekManifest();
    }
    return this.manifest as Manifest;
  }

  publishCurrentWeekManifest(now: Date = new Date()): Manifest {
    const week = isoWeekKey(now);
    if (this.manifest?.week_key === week) {
      return this.manifest;
    }

    const seed = Number.parseInt(week.replace(/\D/g, ""), 10) * 9871;
    this.manifest = {
      week_key: week,
      seed,
      schema_version: "1.0",
      modifier_policy: { allow_mixing: true, max_modifiers: 3 },
      published_at: now.toISOString()
    };
    this.submissions.clear();
    return this.manifest;
  }

  submitScore(input: {
    weekKey: string;
    seed: number;
    userId: string;
    nonce: string;
    moveCount: number;
    durationMs: number;
    stateChecksum: string;
  }): { accepted: boolean; rank: number; percentile: number } {
    const manifest = this.currentManifest();
    if (input.weekKey !== manifest.week_key || input.seed !== manifest.seed) {
      throw new ApiError(409, "TOURNAMENT_MANIFEST_MISMATCH", "Week/seed mismatch");
    }

    const key = `${input.userId}:${input.nonce}`;
    if (this.submissions.has(key)) {
      const rank = this.rankFor(input.userId, input.moveCount, input.durationMs);
      return { accepted: true, rank, percentile: this.percentile(rank) };
    }

    this.submissions.set(key, {
      userId: input.userId,
      nonce: input.nonce,
      moveCount: input.moveCount,
      durationMs: input.durationMs,
      stateChecksum: input.stateChecksum
    });

    const rank = this.rankFor(input.userId, input.moveCount, input.durationMs);
    return {
      accepted: true,
      rank,
      percentile: this.percentile(rank)
    };
  }

  private rankFor(userId: string, moveCount: number, durationMs: number): number {
    const all = [...this.submissions.values()];
    all.sort((a, b) => {
      if (a.moveCount !== b.moveCount) {
        return a.moveCount - b.moveCount;
      }
      return a.durationMs - b.durationMs;
    });

    const index = all.findIndex((entry) => entry.userId === userId && entry.moveCount === moveCount && entry.durationMs === durationMs);
    return index < 0 ? all.length : index + 1;
  }

  private percentile(rank: number): number {
    const total = Math.max(1, this.submissions.size);
    return Number((1 - (rank - 1) / total).toFixed(3));
  }
}

function isoWeekKey(date: Date): string {
  const tmp = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));
  const dayNum = tmp.getUTCDay() || 7;
  tmp.setUTCDate(tmp.getUTCDate() + 4 - dayNum);
  const yearStart = new Date(Date.UTC(tmp.getUTCFullYear(), 0, 1));
  const weekNo = Math.ceil(((tmp.getTime() - yearStart.getTime()) / 86400000 + 1) / 7);
  return `${tmp.getUTCFullYear()}-W${String(weekNo).padStart(2, "0")}`;
}
