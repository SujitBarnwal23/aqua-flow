from app.domain.state import BottleState, GameState, MoveValidationError, count_units


def build_sample_state() -> GameState:
    return GameState(
        bottle_capacity=4,
        bottles=(
            BottleState(id="B1", layers=("RED", "RED")),
            BottleState(id="B2", layers=("RED",)),
            BottleState(id="B3", layers=()),
        ),
    )


def test_move_legality_matrix() -> None:
    state = build_sample_state()

    legal, reason = state.can_pour("B1", "B2")
    assert legal is True
    assert reason == "OK"

    illegal_same, reason_same = state.can_pour("B1", "B1")
    assert illegal_same is False
    assert reason_same == "SOURCE_EQUALS_TARGET"

    illegal_empty, reason_empty = state.can_pour("B3", "B2")
    assert illegal_empty is False
    assert reason_empty == "SOURCE_EMPTY"


def test_apply_move_volume_conserved() -> None:
    state = build_sample_state()
    before = count_units(state)

    next_state, amount = state.apply_move("B1", "B2")
    after = count_units(next_state)

    assert amount == 2
    assert before == after


def test_invalid_color_token_rejected() -> None:
    bad = GameState(
        bottle_capacity=4,
        bottles=(BottleState(id="B1", layers=("bad-color",)),),
    )

    try:
        bad.validate()
    except MoveValidationError as exc:
        assert str(exc) == "INVALID_COLOR_TOKEN"
    else:
        raise AssertionError("Expected MoveValidationError")
