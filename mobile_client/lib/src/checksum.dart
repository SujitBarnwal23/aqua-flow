import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'models.dart';

String stateChecksum(GameState state) {
  final String canonical = jsonEncode(state.canonicalJson());
  return sha256.convert(utf8.encode(canonical)).toString();
}
