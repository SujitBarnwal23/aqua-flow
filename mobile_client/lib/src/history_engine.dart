import 'checksum.dart';
import 'models.dart';

class HistorySnapshot {
  const HistorySnapshot({required this.state, required this.checksum});

  final GameState state;
  final String checksum;
}

class HistoryEngine {
  HistoryEngine({required this.capacity}) : assert(capacity > 1, 'capacity must be > 1');

  final int capacity;

  final List<HistorySnapshot> _undo = <HistorySnapshot>[];
  final List<HistorySnapshot> _redo = <HistorySnapshot>[];

  int get undoDepth => _undo.length;
  int get redoDepth => _redo.length;

  void clear() {
    _undo.clear();
    _redo.clear();
  }

  void push(GameState state) {
    _undo.add(HistorySnapshot(state: state, checksum: stateChecksum(state)));
    if (_undo.length > capacity) {
      _undo.removeAt(0);
    }
    _redo.clear();
  }

  HistorySnapshot? undo(GameState current) {
    if (_undo.isEmpty) {
      return null;
    }

    _redo.add(HistorySnapshot(state: current, checksum: stateChecksum(current)));
    return _undo.removeLast();
  }

  HistorySnapshot? redo(GameState current) {
    if (_redo.isEmpty) {
      return null;
    }

    _undo.add(HistorySnapshot(state: current, checksum: stateChecksum(current)));
    if (_undo.length > capacity) {
      _undo.removeAt(0);
    }
    return _redo.removeLast();
  }
}
