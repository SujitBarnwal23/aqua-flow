from app.domain.generator import GenerationParams, build_solved_state, generate_candidate
from app.domain.modifier_rollout import ModifierRolloutConfig
from app.domain.modifiers import (
    ModifierEngine,
    apply_hidden_layers,
    apply_oil_displacement,
    apply_overflow_bottom_fill,
    build_chameleon_metadata,
    chameleon_color,
    evaluate_frozen_unlock,
    validate_overflow_graph,
)


def _state():
    params = GenerationParams(bottle_count=8, color_count=6, entropy_target=0.62)
    return generate_candidate(seed=24680, params=params, schema_version="1.0").state


def test_hidden_layers_metadata_emits_indices() -> None:
    state = _state()
    _, meta = apply_hidden_layers(state)
    assert "hidden_indices" in meta


def test_oil_displacement_surfaces_oil() -> None:
    out = apply_oil_displacement(("RED", "OIL"), "BLUE")
    assert out == ("RED", "BLUE", "OIL")


def test_frozen_unlock_threshold() -> None:
    solved = build_solved_state(GenerationParams(bottle_count=8, color_count=6, entropy_target=0.2))
    assert evaluate_frozen_unlock(solved, clear_colors_threshold=2) is True


def test_chameleon_cycle_is_deterministic() -> None:
    state = _state()
    meta_a = build_chameleon_metadata(state, seed=999)
    meta_b = build_chameleon_metadata(state, seed=999)
    assert meta_a == meta_b
    assert chameleon_color(meta_a, 0) == chameleon_color(meta_b, 0)


def test_overflow_bottom_fill_and_graph_validation() -> None:
    layers = apply_overflow_bottom_fill(("RED", "RED"), "BLUE", capacity=4)
    assert layers == ("BLUE", "RED", "RED")

    validate_overflow_graph([("B1", "B2")])


def test_mixer_never_emits_incompatible_combo() -> None:
    rollout = ModifierRolloutConfig.load("1.0")
    engine = ModifierEngine(rollout)

    selection = engine.select_modifiers(
        seed=13579,
        player_level=250,
        allow_mixing=True,
        max_modifiers=3,
    )

    selected = list(selection.selected)
    for i in range(len(selected)):
        for j in range(i + 1, len(selected)):
            assert rollout.is_compatible(selected[i], selected[j])
