from __future__ import annotations

from dataclasses import dataclass
import random
from typing import Literal

from app.domain.modifier_rollout import ModifierRolloutConfig, ModifierName
from app.domain.state import BottleFlags, BottleState, GameState, MoveValidationError

ModifierType = Literal["HIDDEN", "OIL", "FROZEN", "CHAMELEON", "OVERFLOW"]


@dataclass(frozen=True)
class ModifierSelection:
    selected: tuple[ModifierType, ...]
    rejected: tuple[tuple[ModifierType, str], ...]


@dataclass(frozen=True)
class ModifierApplicationResult:
    state: GameState
    metadata: dict[str, dict]


class ModifierEngine:
    def __init__(self, rollout: ModifierRolloutConfig) -> None:
        self.rollout = rollout

    def select_modifiers(
        self,
        *,
        seed: int,
        player_level: int,
        allow_mixing: bool,
        max_modifiers: int,
    ) -> ModifierSelection:
        eligible = [m for m in self.rollout.eligible_modifiers(player_level) if m in _ALL_MODIFIERS]
        if not eligible:
            return ModifierSelection(selected=tuple(), rejected=tuple())

        rng = random.Random((seed * 3571) + player_level)
        rng.shuffle(eligible)

        selected: list[ModifierType] = []
        rejected: list[tuple[ModifierType, str]] = []

        mixing_active = (
            allow_mixing and player_level >= self.rollout.mixing.enabled_level
        )
        hard_limit = min(max_modifiers, self.rollout.mixing.max_modifiers)
        target_count = hard_limit if mixing_active else 1

        for candidate in eligible:
            if len(selected) >= target_count:
                break

            typed_candidate = candidate  # type: ignore[assignment]
            if not selected:
                selected.append(typed_candidate)
                continue

            if not mixing_active:
                rejected.append((typed_candidate, "MIXING_DISABLED"))
                continue

            if all(self.rollout.is_compatible(typed_candidate, picked) for picked in selected):
                selected.append(typed_candidate)
            else:
                rejected.append((typed_candidate, "INCOMPATIBLE_PAIR"))

        return ModifierSelection(selected=tuple(selected), rejected=tuple(rejected))

    def apply_modifiers(
        self,
        *,
        state: GameState,
        selected: tuple[ModifierType, ...],
        seed: int,
    ) -> ModifierApplicationResult:
        metadata: dict[str, dict] = {}
        next_state = state

        if "HIDDEN" in selected:
            next_state, hidden_meta = apply_hidden_layers(next_state)
            metadata["HIDDEN"] = hidden_meta

        if "OIL" in selected:
            next_state, oil_meta = apply_oil_layer(next_state, seed)
            metadata["OIL"] = oil_meta

        if "FROZEN" in selected:
            next_state, frozen_meta = apply_frozen_flasks(next_state)
            metadata["FROZEN"] = frozen_meta

        if "CHAMELEON" in selected:
            metadata["CHAMELEON"] = build_chameleon_metadata(next_state, seed)

        if "OVERFLOW" in selected:
            metadata["OVERFLOW"] = build_overflow_links(next_state, seed)

        with_modifiers = GameState(
            bottle_capacity=next_state.bottle_capacity,
            bottles=next_state.bottles,
            modifiers=tuple(sorted(selected)),
        )
        return ModifierApplicationResult(state=with_modifiers, metadata=metadata)


def apply_hidden_layers(state: GameState) -> tuple[GameState, dict]:
    hidden_map: dict[str, list[int]] = {}
    for bottle in state.bottles:
        if len(bottle.layers) > 1:
            hidden_map[bottle.id] = list(range(0, len(bottle.layers) - 1))
    return state, {"hidden_indices": hidden_map}


def apply_oil_displacement(target_layers: tuple[str, ...], incoming_color: str) -> tuple[str, ...]:
    if not target_layers:
        return (incoming_color,)

    if target_layers[-1] != "OIL":
        return target_layers + (incoming_color,)

    without_top_oil = target_layers[:-1]
    return without_top_oil + (incoming_color, "OIL")


def apply_oil_layer(state: GameState, seed: int) -> tuple[GameState, dict]:
    rng = random.Random((seed * 1039) + 17)
    candidate_indices = [idx for idx, b in enumerate(state.bottles) if b.layers and len(b.layers) < state.bottle_capacity]
    if not candidate_indices:
        return state, {"oil_applied": False}

    target_index = candidate_indices[rng.randrange(0, len(candidate_indices))]
    bottle = state.bottles[target_index]
    new_layers = bottle.layers + ("OIL",)
    bottles = list(state.bottles)
    bottles[target_index] = BottleState(id=bottle.id, layers=new_layers, flags=bottle.flags)
    return (
        GameState(
            bottle_capacity=state.bottle_capacity,
            bottles=tuple(bottles),
            modifiers=state.modifiers,
        ),
        {"oil_applied": True, "bottle_id": bottle.id},
    )


def evaluate_frozen_unlock(state: GameState, clear_colors_threshold: int) -> bool:
    mono_full_colors = 0
    for bottle in state.bottles:
        if len(bottle.layers) != state.bottle_capacity:
            continue
        if len(set(bottle.layers)) == 1:
            mono_full_colors += 1
    return mono_full_colors >= clear_colors_threshold


def apply_frozen_flasks(state: GameState) -> tuple[GameState, dict]:
    # Freeze only an empty bottle to preserve solvability gate under base rules.
    for idx, bottle in enumerate(state.bottles):
        if not bottle.layers:
            frozen = BottleState(id=bottle.id, layers=bottle.layers, flags=BottleFlags(locked=True))
            bottles = list(state.bottles)
            bottles[idx] = frozen
            return (
                GameState(
                    bottle_capacity=state.bottle_capacity,
                    bottles=tuple(bottles),
                    modifiers=state.modifiers,
                ),
                {"frozen_bottles": [bottle.id], "unlock_condition": "CLEAR_COLORS >= 2"},
            )
    return state, {"frozen_bottles": [], "unlock_condition": "CLEAR_COLORS >= 2"}


def build_chameleon_metadata(state: GameState, seed: int) -> dict:
    colors = sorted({color for bottle in state.bottles for color in bottle.layers if color != "OIL"})
    if not colors:
        colors = ["COLOR_1"]

    rng = random.Random((seed * 2251) + 41)
    cycle = list(colors)
    rng.shuffle(cycle)
    return {
        "cycle": cycle,
        "period_moves": 3,
        "formula": "color = cycle[(move_index // period_moves) % len(cycle)]",
    }


def chameleon_color(metadata: dict, move_index: int) -> str:
    cycle = list(metadata.get("cycle", []))
    if not cycle:
        return "COLOR_1"
    period = int(metadata.get("period_moves", 3))
    index = (move_index // period) % len(cycle)
    return str(cycle[index])


def build_overflow_links(state: GameState, seed: int) -> dict:
    ids = [b.id for b in state.bottles]
    if len(ids) < 2:
        return {"pairs": []}

    rng = random.Random((seed * 6703) + 53)
    rng.shuffle(ids)
    pair = (ids[0], ids[1])
    return {"pairs": [pair]}


def apply_overflow_bottom_fill(target_layers: tuple[str, ...], incoming_color: str, capacity: int) -> tuple[str, ...]:
    if len(target_layers) >= capacity:
        return target_layers
    return (incoming_color,) + target_layers


def validate_overflow_graph(pairs: list[tuple[str, str]]) -> None:
    links: dict[str, set[str]] = {}
    for a, b in pairs:
        if a == b:
            raise MoveValidationError("OVERFLOW_SELF_LINK")
        links.setdefault(a, set()).add(b)
        links.setdefault(b, set()).add(a)

    for node, neighbors in links.items():
        if len(neighbors) > 1:
            raise MoveValidationError("OVERFLOW_GRAPH_INVALID")


_ALL_MODIFIERS: set[ModifierType] = {"HIDDEN", "OIL", "FROZEN", "CHAMELEON", "OVERFLOW"}
