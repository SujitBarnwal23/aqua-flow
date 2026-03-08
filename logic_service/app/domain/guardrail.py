from __future__ import annotations

from dataclasses import dataclass


@dataclass
class GuardrailResult:
    status: str
    safe_params: dict
    violations: list[dict[str, str]]


class GuardrailValidator:
    def __init__(self) -> None:
        self.bottle_min = 4
        self.bottle_max = 20
        self.color_min = 2
        self.color_max = 18
        self.entropy_min = 0.0
        self.entropy_max = 1.0
        self.max_modifiers = 3

    def validate(self, input_params: dict) -> GuardrailResult:
        safe = {
            "bottle_count": input_params.get("bottle_count", 8),
            "color_count": input_params.get("color_count", 6),
            "entropy_target": input_params.get("entropy_target", 0.62),
            "modifier_weights": dict(input_params.get("modifier_weights", {})),
        }
        violations: list[dict[str, str]] = []
        clamped = False

        bottle_count = safe["bottle_count"]
        if not isinstance(bottle_count, int):
            return GuardrailResult(
                status="REJECTED",
                safe_params={},
                violations=[{"field": "bottle_count", "reason": "TYPE_INVALID"}],
            )
        if bottle_count < self.bottle_min or bottle_count > self.bottle_max:
            clamped = True
            safe["bottle_count"] = max(self.bottle_min, min(self.bottle_max, bottle_count))
            violations.append({"field": "bottle_count", "reason": "OUT_OF_RANGE_CLAMPED"})

        color_count = safe["color_count"]
        if not isinstance(color_count, int):
            return GuardrailResult(
                status="REJECTED",
                safe_params={},
                violations=[{"field": "color_count", "reason": "TYPE_INVALID"}],
            )
        if color_count < self.color_min or color_count > self.color_max:
            clamped = True
            safe["color_count"] = max(self.color_min, min(self.color_max, color_count))
            violations.append({"field": "color_count", "reason": "OUT_OF_RANGE_CLAMPED"})

        if safe["color_count"] > safe["bottle_count"]:
            clamped = True
            safe["color_count"] = safe["bottle_count"]
            violations.append({"field": "color_count", "reason": "COLOR_GT_BOTTLES_CLAMPED"})

        entropy = safe["entropy_target"]
        if not isinstance(entropy, (float, int)):
            return GuardrailResult(
                status="REJECTED",
                safe_params={},
                violations=[{"field": "entropy_target", "reason": "TYPE_INVALID"}],
            )
        entropy_float = float(entropy)
        if entropy_float < self.entropy_min or entropy_float > self.entropy_max:
            clamped = True
            safe["entropy_target"] = max(self.entropy_min, min(self.entropy_max, entropy_float))
            violations.append({"field": "entropy_target", "reason": "OUT_OF_RANGE_CLAMPED"})
        else:
            safe["entropy_target"] = entropy_float

        raw_weights = safe["modifier_weights"]
        if not isinstance(raw_weights, dict):
            return GuardrailResult(
                status="REJECTED",
                safe_params={},
                violations=[{"field": "modifier_weights", "reason": "TYPE_INVALID"}],
            )

        normalized_weights: dict[str, float] = {}
        enabled_modifiers = 0
        for key, value in raw_weights.items():
            if not isinstance(value, (float, int)):
                violations.append({"field": f"modifier_weights.{key}", "reason": "TYPE_INVALID_COERCED_ZERO"})
                normalized_weights[key] = 0.0
                clamped = True
                continue

            weight = float(value)
            if weight < 0 or weight > 1:
                violations.append({"field": f"modifier_weights.{key}", "reason": "OUT_OF_RANGE_CLAMPED"})
                clamped = True
                weight = max(0.0, min(1.0, weight))

            if weight > 0:
                enabled_modifiers += 1
            normalized_weights[key] = round(weight, 3)

        if enabled_modifiers > self.max_modifiers:
            return GuardrailResult(
                status="REJECTED",
                safe_params={},
                violations=[
                    {
                        "field": "modifier_weights",
                        "reason": "TOO_MANY_ENABLED_MODIFIERS",
                    }
                ],
            )

        safe["modifier_weights"] = normalized_weights

        return GuardrailResult(
            status="CLAMPED" if clamped else "ACCEPTED",
            safe_params=safe,
            violations=violations,
        )
