from __future__ import annotations

from collections import deque
from dataclasses import dataclass
import time
from typing import Literal

from app.domain.state import GameState, canonical_state_key


class SolverTimeoutError(TimeoutError):
    pass


@dataclass(frozen=True)
class SolverResult:
    used: Literal["BFS", "IDASTAR"]
    moves: tuple[tuple[str, str], ...]
    solve_ms: int
    nodes_expanded: int


@dataclass
class BfsSearchResult:
    solved: bool
    threshold_hit: bool
    timed_out: bool
    moves: tuple[tuple[str, str], ...]
    nodes_expanded: int


def solve_with_gate(
    state: GameState,
    *,
    max_solver_ms: int,
    node_threshold: int = 12000,
) -> SolverResult:
    start = time.perf_counter()
    overall_deadline = start + (max_solver_ms / 1000)
    bfs_budget_ms = max(250, int(max_solver_ms * 0.35))
    bfs_deadline = min(overall_deadline, start + (bfs_budget_ms / 1000))

    bfs = _solve_bfs(
        state,
        timeout_deadline=bfs_deadline,
        node_threshold=node_threshold,
    )

    if bfs.solved:
        duration = int((time.perf_counter() - start) * 1000)
        return SolverResult(
            used="BFS",
            moves=bfs.moves,
            solve_ms=duration,
            nodes_expanded=bfs.nodes_expanded,
        )

    if bfs.timed_out and time.perf_counter() >= overall_deadline:
        raise SolverTimeoutError("SOLVER_TIMEOUT")

    idastar_start = time.perf_counter()
    idastar = _solve_idastar(
        state,
        timeout_deadline=overall_deadline,
        recursion_limit=500,
    )
    duration = int((time.perf_counter() - idastar_start) * 1000)

    return SolverResult(
        used="IDASTAR",
        moves=idastar[0],
        solve_ms=duration,
        nodes_expanded=idastar[1],
    )


def _solve_bfs(
    state: GameState,
    *,
    timeout_deadline: float,
    node_threshold: int,
) -> BfsSearchResult:
    start_key = canonical_state_key(state)
    if state.is_solved():
        return BfsSearchResult(True, False, False, tuple(), 0)

    queue: deque[GameState] = deque([state])
    parent: dict[tuple[tuple[str, ...], ...], tuple[tuple[tuple[str, ...], ...], tuple[str, str]] | None] = {
        start_key: None
    }
    key_to_state: dict[tuple[tuple[str, ...], ...], GameState] = {start_key: state}
    nodes = 0

    while queue:
        if time.perf_counter() > timeout_deadline:
            return BfsSearchResult(False, False, True, tuple(), nodes)
        current = queue.popleft()
        nodes += 1

        if nodes >= node_threshold:
            return BfsSearchResult(False, True, False, tuple(), nodes)

        current_key = canonical_state_key(current)
        for move in current.legal_moves():
            next_state, _ = current.apply_move(move[0], move[1])
            next_key = canonical_state_key(next_state)
            if next_key in parent:
                continue

            parent[next_key] = (current_key, move)
            key_to_state[next_key] = next_state

            if next_state.is_solved():
                return BfsSearchResult(
                    solved=True,
                    threshold_hit=False,
                    timed_out=False,
                    moves=_reconstruct_moves(parent, next_key),
                    nodes_expanded=nodes,
                )

            queue.append(next_state)

    return BfsSearchResult(False, False, False, tuple(), nodes)


def _reconstruct_moves(
    parent: dict[tuple[tuple[str, ...], ...], tuple[tuple[tuple[str, ...], ...], tuple[str, str]] | None],
    end_key: tuple[tuple[str, ...], ...],
) -> tuple[tuple[str, str], ...]:
    result: list[tuple[str, str]] = []
    cursor = end_key

    while parent[cursor] is not None:
        prev, move = parent[cursor]  # type: ignore[misc]
        result.append(move)
        cursor = prev

    result.reverse()
    return tuple(result)


def _heuristic(state: GameState) -> int:
    score = 0
    for bottle in state.bottles:
        if not bottle.layers:
            continue
        transitions = 0
        for index in range(1, len(bottle.layers)):
            if bottle.layers[index] != bottle.layers[index - 1]:
                transitions += 1
        score += transitions
        if len(set(bottle.layers)) > 1:
            score += 1
    return score


def _solve_idastar(
    state: GameState,
    *,
    timeout_deadline: float,
    recursion_limit: int,
) -> tuple[tuple[tuple[str, str], ...], int]:
    bound = _heuristic(state)
    path_states: list[GameState] = [state]
    path_keys: set[tuple[tuple[str, ...], ...]] = {canonical_state_key(state)}
    path_moves: list[tuple[str, str]] = []
    total_nodes = 0

    def search(g_cost: int, bound_cost: int, depth: int) -> tuple[int, bool]:
        nonlocal total_nodes
        if time.perf_counter() > timeout_deadline:
            raise SolverTimeoutError("SOLVER_TIMEOUT")
        if depth > recursion_limit:
            return float("inf"), False

        node = path_states[-1]
        f_cost = g_cost + _heuristic(node)
        if f_cost > bound_cost:
            return f_cost, False
        if node.is_solved():
            return f_cost, True

        minimum = float("inf")
        total_nodes += 1
        for move in node.legal_moves():
            next_state, _ = node.apply_move(move[0], move[1])
            next_key = canonical_state_key(next_state)
            if next_key in path_keys:
                continue

            path_states.append(next_state)
            path_keys.add(next_key)
            path_moves.append(move)

            trial, found = search(g_cost + 1, bound_cost, depth + 1)
            if found:
                return trial, True
            if trial < minimum:
                minimum = trial

            path_moves.pop()
            path_keys.remove(next_key)
            path_states.pop()

        return minimum, False

    while True:
        trial, found = search(0, bound, 0)
        if found:
            return tuple(path_moves), total_nodes
        if trial == float("inf"):
            raise SolverTimeoutError("IDASTAR_RECURSION_LIMIT")
        bound = int(trial)
