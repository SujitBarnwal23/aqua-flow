import { createHash } from "node:crypto";

export type ReplayMove = {
  from: string;
  to: string;
};

type Board = Record<string, string[]>;

export class AntiCheatService {
  verifyReplay(input: { seed: number; moves: ReplayMove[]; finalChecksum: string }): { valid: boolean; reasonCode: string } {
    if (input.moves.length > 200) {
      return { valid: false, reasonCode: "REPLAY_TOO_LONG" };
    }

    const board = seededBoard(input.seed);
    for (let i = 0; i < input.moves.length; i++) {
      const move = input.moves[i];
      if (!board[move.from] || !board[move.to] || move.from === move.to) {
        return { valid: false, reasonCode: `ILLEGAL_MOVE_${i}` };
      }

      if (board[move.from].length === 0) {
        return { valid: false, reasonCode: `SOURCE_EMPTY_${i}` };
      }

      const color = board[move.from][board[move.from].length - 1];
      const dstTop = board[move.to].length > 0 ? board[move.to][board[move.to].length - 1] : null;
      if (dstTop !== null && dstTop !== color) {
        return { valid: false, reasonCode: `COLOR_MISMATCH_${i}` };
      }

      board[move.from].pop();
      board[move.to].push(color);
    }

    const checksum = boardChecksum(board);
    if (checksum !== input.finalChecksum) {
      return { valid: false, reasonCode: "CHECKSUM_MISMATCH" };
    }

    return { valid: true, reasonCode: "OK" };
  }
}

function seededBoard(seed: number): Board {
  const colors = ["RED", "BLUE", "GREEN", "YELLOW"];
  const offset = Math.abs(seed % colors.length);

  return {
    B1: [colors[offset], colors[offset]],
    B2: [colors[(offset + 1) % 4], colors[(offset + 1) % 4]],
    B3: []
  };
}

function boardChecksum(board: Board): string {
  const canonical = JSON.stringify(Object.keys(board).sort().map((key) => [key, board[key]]));
  return createHash("sha256").update(canonical).digest("hex");
}

export function computeReplayChecksum(seed: number, moves: ReplayMove[]): string {
  const svc = new AntiCheatService();
  const board = seededBoard(seed);
  for (const move of moves) {
    const color = board[move.from][board[move.from].length - 1];
    board[move.from].pop();
    board[move.to].push(color);
  }
  return boardChecksum(board);
}
