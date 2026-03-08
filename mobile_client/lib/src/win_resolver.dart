import 'models.dart';

class WinResolver {
  const WinResolver();

  bool isSolved(GameState state) {
    for (final BottleState bottle in state.bottles) {
      if (bottle.layers.isEmpty) {
        continue;
      }

      if (bottle.layers.length != state.bottleCapacity) {
        return false;
      }

      final String color = bottle.layers.first;
      for (final String layer in bottle.layers) {
        if (layer != color) {
          return false;
        }
      }
    }
    return true;
  }
}
