from __future__ import annotations

from dataclasses import dataclass
import random

from app.domain.state import BottleState, GameState, canonical_state_key


class GenerationError(RuntimeError):
    pass


@dataclass(frozen=True)
class GenerationParams:
    bottle_count: int
    color_count: int
    entropy_target: float
    bottle_capacity: int = 4

    def validate(self) -> None:
        if self.bottle_capacity <= 0:
            raise GenerationError("BOTTLE_CAPACITY_INVALID")
        if self.color_count <= 0:
            raise GenerationError("COLOR_COUNT_INVALID")
        if self.bottle_count < self.color_count + 2:
            raise GenerationError("BOTTLE_COUNT_TOO_SMALL")
        if not 0 <= self.entropy_target <= 1:
            raise GenerationError("ENTROPY_TARGET_OUT_OF_RANGE")


@dataclass(frozen=True)
class GenerationResult:
    state: GameState
    entropy_progression: tuple[float, ...]
    retries: int


def build_solved_state(params: GenerationParams) -> GameState:
    bottles: list[BottleState] = []
    for index in range(params.color_count):
        color = f"COLOR_{index + 1}"
        bottles.append(
            BottleState(
                id=f"B{index + 1}",
                layers=(color,) * params.bottle_capacity,
            )
        )

    for index in range(params.color_count, params.bottle_count):
        bottles.append(BottleState(id=f"B{index + 1}", layers=()))

    state = GameState(
        bottle_capacity=params.bottle_capacity,
        bottles=tuple(bottles),
    )
    state.validate()
    return state


def entropy_score(state: GameState) -> float:
    if not state.bottles:
        return 0.0

    mixed_segments = 0
    segment_total = 0
    for bottle in state.bottles:
        if len(bottle.layers) < 2:
            continue
        segment_total += len(bottle.layers) - 1
        for index in range(1, len(bottle.layers)):
            if bottle.layers[index] != bottle.layers[index - 1]:
                mixed_segments += 1

    if segment_total == 0:
        return 0.0
    return mixed_segments / segment_total


def generate_candidate(
    *,
    seed: int,
    params: GenerationParams,
    schema_version: str,
    max_reverse_moves: int = 160,
    max_retries: int = 8,
) -> GenerationResult:
    del schema_version
    params.validate()

    retries = 0
    while retries <= max_retries:
        rng = random.Random((seed * 1315423911) + retries)
        state = build_solved_state(params)
        visited = {canonical_state_key(state)}
        entropy_log: list[float] = [entropy_score(state)]

        reverse_moves = max(
            7,
            int(4 + params.entropy_target * params.color_count * 1.5),
        )
        reverse_moves = min(reverse_moves, max_reverse_moves)

        last_move: tuple[str, str, int] | None = None
        for _ in range(reverse_moves):
            reverse_legal = _reverse_legal_moves(state)
            if not reverse_legal:
                break

            filtered = reverse_legal
            if last_move is not None:
                inverse = (last_move[1], last_move[0], last_move[2])
                filtered = [move for move in reverse_legal if move != inverse] or reverse_legal

            rng.shuffle(filtered)
            selected = None
            for move in filtered:
                candidate = _apply_reverse_move(state, move[0], move[1], move[2])
                key = canonical_state_key(candidate)
                if key not in visited:
                    selected = move
                    break

            if selected is None:
                selected = filtered[0]

            state = _apply_reverse_move(state, selected[0], selected[1], selected[2])
            last_move = selected
            visited.add(canonical_state_key(state))
            entropy_log.append(entropy_score(state))

        score = entropy_score(state)
        if not state.is_solved() and score >= params.entropy_target * 0.55:
            return GenerationResult(
                state=state,
                entropy_progression=tuple(entropy_log),
                retries=retries,
            )

        retries += 1

    raise GenerationError("GENERATOR_ENTROPY_NOT_REACHED")


def _reverse_legal_moves(state: GameState) -> list[tuple[str, str, int]]:
    options: list[tuple[str, str, int]] = []
    for source in state.bottles:
        if not source.layers:
            continue
        source_top = source.layers[-1]
        run = 0
        for index in range(len(source.layers) - 1, -1, -1):
            if source.layers[index] != source_top:
                break
            run += 1

        for target in state.bottles:
            if source.id == target.id:
                continue
            space = state.bottle_capacity - len(target.layers)
            if space <= 0:
                continue

            amount = 1
            if run >= amount and space >= amount:
                new_source_layers = source.layers[:-amount]
                if not new_source_layers or new_source_layers[-1] == source_top:
                    options.append((source.id, target.id, amount))
    return options


def _apply_reverse_move(
    state: GameState,
    source_id: str,
    target_id: str,
    amount: int,
) -> GameState:
    source_index = state.bottle_index(source_id)
    target_index = state.bottle_index(target_id)
    source = state.bottles[source_index]
    target = state.bottles[target_index]

    if amount <= 0 or amount > len(source.layers):
        raise GenerationError("REVERSE_MOVE_INVALID_AMOUNT")
    if len(target.layers) + amount > state.bottle_capacity:
        raise GenerationError("REVERSE_MOVE_TARGET_OVERFLOW")

    moved_color = source.layers[-1]
    moved = (moved_color,) * amount
    new_source = BottleState(id=source.id, layers=source.layers[:-amount], flags=source.flags)
    new_target = BottleState(id=target.id, layers=target.layers + moved, flags=target.flags)

    bottles = list(state.bottles)
    bottles[source_index] = new_source
    bottles[target_index] = new_target
    return GameState(
        bottle_capacity=state.bottle_capacity,
        bottles=tuple(bottles),
        modifiers=state.modifiers,
    )
