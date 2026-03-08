from __future__ import annotations

from dataclasses import dataclass
import re
from typing import Iterable

_COLOR_PATTERN = re.compile(r"^[A-Z][A-Z0-9_]{0,31}$")


class MoveValidationError(ValueError):
    pass


@dataclass(frozen=True)
class BottleFlags:
    locked: bool = False


@dataclass(frozen=True)
class BottleState:
    id: str
    layers: tuple[str, ...]
    flags: BottleFlags = BottleFlags()

    def top_color(self) -> str | None:
        if not self.layers:
            return None
        return self.layers[-1]

    def is_full(self, capacity: int) -> bool:
        return len(self.layers) >= capacity


@dataclass(frozen=True)
class GameState:
    bottle_capacity: int
    bottles: tuple[BottleState, ...]
    modifiers: tuple[str, ...] = ()

    def validate(self) -> None:
        if self.bottle_capacity <= 0:
            raise MoveValidationError("BOTTLE_CAPACITY_INVALID")
        if not self.bottles:
            raise MoveValidationError("BOTTLES_EMPTY")

        seen_ids: set[str] = set()
        for bottle in self.bottles:
            if bottle.id in seen_ids:
                raise MoveValidationError("DUPLICATE_BOTTLE_ID")
            seen_ids.add(bottle.id)
            if len(bottle.layers) > self.bottle_capacity:
                raise MoveValidationError("BOTTLE_OVER_CAPACITY")
            for color in bottle.layers:
                if not _COLOR_PATTERN.match(color):
                    raise MoveValidationError("INVALID_COLOR_TOKEN")

    def bottle_by_id(self, bottle_id: str) -> BottleState:
        for bottle in self.bottles:
            if bottle.id == bottle_id:
                return bottle
        raise MoveValidationError("BOTTLE_NOT_FOUND")

    def bottle_index(self, bottle_id: str) -> int:
        for index, bottle in enumerate(self.bottles):
            if bottle.id == bottle_id:
                return index
        raise MoveValidationError("BOTTLE_NOT_FOUND")

    def can_pour(self, source_id: str, target_id: str) -> tuple[bool, str]:
        if source_id == target_id:
            return False, "SOURCE_EQUALS_TARGET"

        source = self.bottle_by_id(source_id)
        target = self.bottle_by_id(target_id)

        if source.flags.locked or target.flags.locked:
            return False, "BOTTLE_LOCKED"
        if not source.layers:
            return False, "SOURCE_EMPTY"
        if target.is_full(self.bottle_capacity):
            return False, "TARGET_FULL"

        source_top = source.top_color()
        target_top = target.top_color()
        if target_top is not None and source_top != target_top:
            return False, "COLOR_MISMATCH"

        return True, "OK"

    def pour_amount(self, source_id: str, target_id: str) -> int:
        source = self.bottle_by_id(source_id)
        target = self.bottle_by_id(target_id)
        source_top = source.top_color()
        if source_top is None:
            return 0

        contiguous = 0
        for index in range(len(source.layers) - 1, -1, -1):
            if source.layers[index] != source_top:
                break
            contiguous += 1

        target_space = self.bottle_capacity - len(target.layers)
        return min(contiguous, target_space)

    def apply_move(self, source_id: str, target_id: str) -> tuple[GameState, int]:
        is_legal, reason = self.can_pour(source_id, target_id)
        if not is_legal:
            raise MoveValidationError(reason)

        amount = self.pour_amount(source_id, target_id)
        if amount <= 0:
            raise MoveValidationError("ZERO_POUR")

        source_index = self.bottle_index(source_id)
        target_index = self.bottle_index(target_id)

        source = self.bottles[source_index]
        target = self.bottles[target_index]

        moved_color = source.layers[-1]
        new_source_layers = source.layers[:-amount]
        new_target_layers = target.layers + (moved_color,) * amount

        new_bottles = list(self.bottles)
        new_bottles[source_index] = BottleState(
            id=source.id,
            layers=new_source_layers,
            flags=source.flags,
        )
        new_bottles[target_index] = BottleState(
            id=target.id,
            layers=new_target_layers,
            flags=target.flags,
        )

        return (
            GameState(
                bottle_capacity=self.bottle_capacity,
                bottles=tuple(new_bottles),
                modifiers=self.modifiers,
            ),
            amount,
        )

    def legal_moves(self) -> list[tuple[str, str]]:
        moves: list[tuple[str, str]] = []
        for source in self.bottles:
            if not source.layers or source.flags.locked:
                continue
            for target in self.bottles:
                if source.id == target.id:
                    continue
                if target.flags.locked:
                    continue
                legal, _ = self.can_pour(source.id, target.id)
                if legal:
                    moves.append((source.id, target.id))
        return moves

    def is_solved(self) -> bool:
        for bottle in self.bottles:
            if not bottle.layers:
                continue
            if len(bottle.layers) != self.bottle_capacity:
                return False
            if len(set(bottle.layers)) != 1:
                return False
        return True

    def canonical_data(self) -> dict:
        return {
            "bottle_capacity": self.bottle_capacity,
            "bottles": [
                {
                    "id": bottle.id,
                    "layers": list(bottle.layers),
                    "flags": {"locked": bottle.flags.locked},
                }
                for bottle in self.bottles
            ],
            "modifiers": list(self.modifiers),
        }


def canonical_state_key(state: GameState) -> tuple[tuple[str, ...], ...]:
    return tuple(bottle.layers for bottle in state.bottles)


def count_units(state: GameState) -> int:
    return sum(len(bottle.layers) for bottle in state.bottles)


def colors_used(state: GameState) -> set[str]:
    return {color for bottle in state.bottles for color in bottle.layers}


def ensure_bounded_array(name: str, values: Iterable[object], max_length: int) -> None:
    values_list = list(values)
    if len(values_list) > max_length:
        raise MoveValidationError(f"{name}_ARRAY_TOO_LARGE")
