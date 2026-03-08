from __future__ import annotations

from dataclasses import dataclass
import hashlib
import json
import os
from pathlib import Path


class ModifierConfigError(RuntimeError):
    pass


ModifierName = str


@dataclass(frozen=True)
class MixingConfig:
    enabled_level: int
    max_modifiers: int
    compatible_pairs: tuple[tuple[ModifierName, ModifierName], ...]


@dataclass(frozen=True)
class ModifierRolloutConfig:
    schema_version: str
    unlock_levels: dict[ModifierName, int]
    mixing: MixingConfig

    @staticmethod
    def load(schema_version: str) -> ModifierRolloutConfig:
        config_dir = Path(__file__).resolve().parents[2] / "config"
        path = config_dir / f"modifier_rollout_{schema_version}.json"
        if not path.exists():
            raise ModifierConfigError("MODIFIER_CONFIG_NOT_FOUND")

        raw = path.read_text(encoding="utf-8")
        expected_checksum = os.getenv("MODIFIER_CONFIG_SHA256")
        if expected_checksum:
            digest = hashlib.sha256(raw.encode("utf-8")).hexdigest()
            if digest != expected_checksum:
                raise ModifierConfigError("MODIFIER_CONFIG_CHECKSUM_MISMATCH")

        data = json.loads(raw)
        if data.get("schema_version") != schema_version:
            raise ModifierConfigError("MODIFIER_CONFIG_SCHEMA_MISMATCH")

        unlock_levels = {
            str(key): int(value) for key, value in dict(data.get("unlock_levels", {})).items()
        }
        mixing_data = dict(data.get("mixing", {}))
        pairs = tuple(
            tuple(pair)  # type: ignore[arg-type]
            for pair in list(mixing_data.get("compatible_pairs", []))
        )

        return ModifierRolloutConfig(
            schema_version=schema_version,
            unlock_levels=unlock_levels,
            mixing=MixingConfig(
                enabled_level=int(mixing_data.get("enabled_level", 999999)),
                max_modifiers=int(mixing_data.get("max_modifiers", 1)),
                compatible_pairs=pairs,
            ),
        )

    def eligible_modifiers(self, player_level: int) -> list[ModifierName]:
        return [
            name
            for name, unlock_level in sorted(self.unlock_levels.items(), key=lambda item: item[0])
            if player_level >= unlock_level
        ]

    def is_compatible(self, a: ModifierName, b: ModifierName) -> bool:
        if a == b:
            return True
        pair = tuple(sorted((a, b)))
        known = {tuple(sorted(item)) for item in self.mixing.compatible_pairs}
        return pair in known
