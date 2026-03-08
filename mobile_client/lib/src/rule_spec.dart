import 'dart:convert';

class RuleSpec {
  const RuleSpec({
    required this.schemaVersion,
    required this.bottleCapacity,
    required this.allowEmptyTarget,
    required this.requireColorMatch,
    required this.allowLockedBottles,
  });

  final String schemaVersion;
  final int bottleCapacity;
  final bool allowEmptyTarget;
  final bool requireColorMatch;
  final bool allowLockedBottles;

  factory RuleSpec.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> moveRules = (json['move_rules'] as Map<String, dynamic>?) ?? <String, dynamic>{};

    return RuleSpec(
      schemaVersion: json['schema_version'] as String,
      bottleCapacity: json['bottle_capacity'] as int,
      allowEmptyTarget: moveRules['allow_empty_target'] as bool? ?? true,
      requireColorMatch: moveRules['require_color_match_for_non_empty_target'] as bool? ?? true,
      allowLockedBottles: moveRules['allow_locked_bottles'] as bool? ?? false,
    );
  }

  static RuleSpec decode(String payload) {
    final Map<String, dynamic> json = jsonDecode(payload) as Map<String, dynamic>;
    return RuleSpec.fromJson(json);
  }
}
