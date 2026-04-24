import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AquaFlowPocApp());
}

class AquaFlowPocApp extends StatelessWidget {
  const AquaFlowPocApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AquaFlow Offline POC',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF03132B),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF57D3FF),
          secondary: Color(0xFF39B0C9),
          surface: Color(0xFF10284A),
        ),
      ),
      home: const OfflinePocHome(),
    );
  }
}

class OfflinePocHome extends StatefulWidget {
  const OfflinePocHome({super.key});

  @override
  State<OfflinePocHome> createState() => _OfflinePocHomeState();
}

class _OfflinePocHomeState extends State<OfflinePocHome> {
  late Future<OfflineLevelPack> _packFuture;

  @override
  void initState() {
    super.initState();
    _packFuture = _loadLevelPack();
  }

  Future<OfflineLevelPack> _loadLevelPack() async {
    final String payload = await rootBundle.loadString('assets/levels/offline_levels.json');
    return OfflineLevelPack.fromJson(jsonDecode(payload) as Map<String, dynamic>);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<OfflineLevelPack>(
      future: _packFuture,
      builder: (BuildContext context, AsyncSnapshot<OfflineLevelPack> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError || !snapshot.hasData) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Failed to load offline level pack.\n${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        return OfflineGameScreen(pack: snapshot.data!);
      },
    );
  }
}

class OfflineGameScreen extends StatefulWidget {
  const OfflineGameScreen({required this.pack, super.key});

  final OfflineLevelPack pack;

  @override
  State<OfflineGameScreen> createState() => _OfflineGameScreenState();
}

class _OfflineGameScreenState extends State<OfflineGameScreen> with SingleTickerProviderStateMixin {
  late final OfflineGameSession _session;
  late final AnimationController _backgroundTicker;
  ui.FragmentProgram? _shaderProgram;

  @override
  void initState() {
    super.initState();
    _session = OfflineGameSession(levels: widget.pack.levels);
    _session.addListener(_onSessionChanged);
    _backgroundTicker = AnimationController(vsync: this, duration: const Duration(seconds: 12))
      ..repeat();
    _loadShader();
  }

  Future<void> _loadShader() async {
    try {
      final ui.FragmentProgram program = await ui.FragmentProgram.fromAsset('assets/shaders/liquid_warp.frag');
      if (mounted) {
        setState(() {
          _shaderProgram = program;
        });
      }
    } catch (_) {
      // Fallback gradient is used if runtime shaders are unavailable.
    }
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _backgroundTicker.dispose();
    _session.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final OfflineLevelDefinition level = _session.currentLevel;

    return Scaffold(
      body: Stack(
        children: <Widget>[
          AnimatedBuilder(
            animation: _backgroundTicker,
            builder: (BuildContext context, Widget? child) {
              return Positioned.fill(
                child: _shaderProgram == null
                    ? const _GradientFallbackBackground()
                    : CustomPaint(
                        painter: _ShaderBackgroundPainter(
                          program: _shaderProgram!,
                          time: _backgroundTicker.value * 12,
                        ),
                      ),
              );
            },
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                children: <Widget>[
                  _TopHud(session: _session),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 44,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemBuilder: (BuildContext context, int index) {
                        final bool selected = index == _session.currentIndex;
                        final OfflineLevelDefinition item = widget.pack.levels[index];
                        return ChoiceChip(
                          selectedColor: const Color(0xFF36A0BE),
                          backgroundColor: const Color(0xAA0C2040),
                          side: const BorderSide(color: Color(0x3347D1FF)),
                          label: Text(item.id),
                          selected: selected,
                          onSelected: (_) => _session.goToLevel(index),
                        );
                      },
                      separatorBuilder: (BuildContext context, int index) => const SizedBox(width: 8),
                      itemCount: widget.pack.levels.length,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Center(
                      child: _BoardView(
                        state: _session.state,
                        selectedBottleId: _session.selectedBottleId,
                        onBottleTap: _session.selectBottle,
                      ),
                    ),
                  ),
                  Text(
                    level.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Text(
                      _session.statusLine,
                      key: ValueKey<String>(_session.statusLine),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: const Color(0xFFC4E7FF)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _BottomControls(session: _session),
                ],
              ),
            ),
          ),
          IgnorePointer(
            ignoring: !_session.solved,
            child: AnimatedOpacity(
              opacity: _session.solved ? 1 : 0,
              duration: const Duration(milliseconds: 320),
              child: Container(
                color: const Color(0x88020C1D),
                alignment: Alignment.center,
                child: Container(
                  width: 280,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xCC12274B),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xAA6FE8FF)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Text('Level Cleared', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Text('Moves: ${_session.state.moveIndex}'),
                      const SizedBox(height: 14),
                      FilledButton(
                        onPressed: _session.hasNextLevel ? _session.nextLevel : _session.restart,
                        child: Text(_session.hasNextLevel ? 'Next Level' : 'Replay Pack'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopHud extends StatelessWidget {
  const _TopHud({required this.session});

  final OfflineGameSession session;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'AquaFlow Offline APK POC',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                'Local-only gameplay | No backend | No AI | 20 bundled levels',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: const Color(0xFF9DC6E6)),
              ),
            ],
          ),
        ),
        Chip(
          label: Text('Level ${session.currentIndex + 1}/${session.levelCount}'),
          side: const BorderSide(color: Color(0x8848CEFF)),
        ),
      ],
    );
  }
}

class _BottomControls extends StatelessWidget {
  const _BottomControls({required this.session});

  final OfflineGameSession session;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: OutlinedButton.icon(
            onPressed: session.undo,
            icon: const Icon(Icons.undo),
            label: const Text('Undo'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: session.redo,
            icon: const Icon(Icons.redo),
            label: const Text('Redo'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton.icon(
            onPressed: session.restart,
            icon: const Icon(Icons.replay),
            label: const Text('Restart'),
          ),
        ),
      ],
    );
  }
}

class _BoardView extends StatelessWidget {
  const _BoardView({
    required this.state,
    required this.selectedBottleId,
    required this.onBottleTap,
  });

  final GameState state;
  final String? selectedBottleId;
  final ValueChanged<String> onBottleTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int columns = constraints.maxWidth < 520 ? 4 : 6;
        const double bottleWidth = 62;
        const double bottleHeight = 210;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: state.bottles.map((BottleState bottle) {
            return _BottleView(
              bottle: bottle,
              selected: selectedBottleId == bottle.id,
              bottleCapacity: state.bottleCapacity,
              width: bottleWidth,
              height: bottleHeight,
              onTap: () => onBottleTap(bottle.id),
              columns: columns,
            );
          }).toList(growable: false),
        );
      },
    );
  }
}

class _BottleView extends StatelessWidget {
  const _BottleView({
    required this.bottle,
    required this.selected,
    required this.bottleCapacity,
    required this.width,
    required this.height,
    required this.onTap,
    required this.columns,
  });

  final BottleState bottle;
  final bool selected;
  final int bottleCapacity;
  final double width;
  final double height;
  final VoidCallback onTap;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final double tilt = selected ? -0.03 : 0;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedScale(
        scale: selected ? 1.06 : 1,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: Transform.rotate(
          angle: tilt,
          child: Container(
            width: width,
            height: height,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: selected ? const Color(0xFF6DE7FF) : const Color(0x6684D8FF), width: 2),
              color: const Color(0x44173F71),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: selected ? const Color(0x6636E2FF) : const Color(0x22000000),
                  blurRadius: selected ? 22 : 10,
                  spreadRadius: selected ? 2 : 0,
                )
              ],
            ),
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final double slotHeight = constraints.maxHeight / bottleCapacity;
                return Stack(
                  children: <Widget>[
                    for (int i = 0; i < bottleCapacity; i++)
                      Positioned(
                        left: 2,
                        right: 2,
                        bottom: i * slotHeight,
                        height: slotHeight - 2,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0x2247A9D8)),
                          ),
                        ),
                      ),
                    for (int i = 0; i < bottle.layers.length; i++)
                      AnimatedPositioned(
                        key: ValueKey<String>('${bottle.id}-${bottle.layers[i]}-$i'),
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeInOutCubic,
                        left: 2,
                        right: 2,
                        bottom: i * slotHeight,
                        height: slotHeight - 2,
                        child: _LiquidSlot(colorToken: bottle.layers[i]),
                      ),
                    Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          bottle.id,
                          style: TextStyle(
                            fontSize: columns < 5 ? 10 : 11,
                            color: const Color(0xFFB9E9FF),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidSlot extends StatefulWidget {
  const _LiquidSlot({required this.colorToken});

  final String colorToken;

  @override
  State<_LiquidSlot> createState() => _LiquidSlotState();
}

class _LiquidSlotState extends State<_LiquidSlot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color base = _tokenColor(widget.colorToken);

    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        final double phase = _controller.value;
        return ShaderMask(
          shaderCallback: (Rect bounds) {
            return LinearGradient(
              begin: Alignment(-1 + (phase * 2), -1),
              end: Alignment(1 - (phase * 2), 1),
              colors: <Color>[
                _mix(base, Colors.white, 0.20),
                base,
                _mix(base, Colors.black, 0.16),
              ],
              stops: const <double>[0, 0.55, 1],
            ).createShader(bounds);
          },
          blendMode: BlendMode.srcATop,
          child: Container(
            decoration: BoxDecoration(
              color: base,
              borderRadius: BorderRadius.circular(7),
            ),
          ),
        );
      },
    );
  }
}

class _GradientFallbackBackground extends StatelessWidget {
  const _GradientFallbackBackground();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF04142B), Color(0xFF0D3F63), Color(0xFF06203B)],
        ),
      ),
    );
  }
}

class _ShaderBackgroundPainter extends CustomPainter {
  _ShaderBackgroundPainter({required this.program, required this.time});

  final ui.FragmentProgram program;
  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    final ui.FragmentShader shader = program.fragmentShader();
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, time);

    final Paint paint = Paint()..shader = shader;
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _ShaderBackgroundPainter oldDelegate) {
    return oldDelegate.time != time || oldDelegate.program != program;
  }
}

class OfflineLevelPack {
  const OfflineLevelPack({required this.levels});

  final List<OfflineLevelDefinition> levels;

  factory OfflineLevelPack.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawLevels = json['levels'] as List<dynamic>? ?? <dynamic>[];
    return OfflineLevelPack(
      levels: rawLevels
          .map((dynamic raw) => OfflineLevelDefinition.fromJson(raw as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class OfflineLevelDefinition {
  const OfflineLevelDefinition({
    required this.id,
    required this.name,
    required this.seed,
    required this.stateChecksum,
    required this.level,
  });

  final String id;
  final String name;
  final int seed;
  final String stateChecksum;
  final Map<String, dynamic> level;

  factory OfflineLevelDefinition.fromJson(Map<String, dynamic> json) {
    return OfflineLevelDefinition(
      id: json['id'].toString(),
      name: json['name'].toString(),
      seed: (json['seed'] as num).toInt(),
      stateChecksum: json['state_checksum'].toString(),
      level: Map<String, dynamic>.from(json['level'] as Map<String, dynamic>),
    );
  }

  GameState toGameState() {
    final List<dynamic> bottlesJson = level['bottles'] as List<dynamic>? ?? <dynamic>[];
    final List<BottleState> bottles = bottlesJson.map((dynamic rawBottle) {
      final Map<String, dynamic> bottleJson = Map<String, dynamic>.from(rawBottle as Map<String, dynamic>);
      final Map<String, dynamic> flags =
          Map<String, dynamic>.from(bottleJson['flags'] as Map<String, dynamic>? ?? <String, dynamic>{});
      return BottleState(
        id: bottleJson['id'].toString(),
        layers: List<String>.from(bottleJson['layers'] as List<dynamic>? ?? <dynamic>[]),
        flags: BottleFlags(locked: flags['locked'] == true),
      );
    }).toList(growable: false);

    return GameState(
      seed: seed,
      bottleCapacity: (level['bottle_capacity'] as num).toInt(),
      bottles: bottles,
      modifiers: List<String>.from(level['modifiers'] as List<dynamic>? ?? <dynamic>[]),
      moveIndex: 0,
    );
  }
}

class OfflineGameSession extends ChangeNotifier {
  OfflineGameSession({required List<OfflineLevelDefinition> levels})
      : _levels = levels,
        _validator = MoveValidator(
          RuleSpec.decode(
            jsonEncode(<String, dynamic>{
              'schema_version': '1.0',
              'bottle_capacity': 4,
              'move_rules': <String, dynamic>{
                'allow_empty_target': true,
                'require_color_match_for_non_empty_target': true,
                'allow_locked_bottles': false,
              },
            }),
          ),
        ),
        _history = HistoryEngine(capacity: 180),
        _winResolver = const WinResolver() {
    _reducer = GameReducer(_validator);
    _loadLevel(0);
  }

  final List<OfflineLevelDefinition> _levels;
  final MoveValidator _validator;
  late final GameReducer _reducer;
  final HistoryEngine _history;
  final WinResolver _winResolver;

  late GameState _state;
  int _index = 0;
  String? _selectedBottleId;
  MoveReasonCode? _lastInvalid;

  List<OfflineLevelDefinition> get levels => _levels;
  int get currentIndex => _index;
  int get levelCount => _levels.length;
  GameState get state => _state;
  bool get solved => _winResolver.isSolved(_state);
  bool get hasNextLevel => _index < _levels.length - 1;
  String? get selectedBottleId => _selectedBottleId;
  OfflineLevelDefinition get currentLevel => _levels[_index];

  String get statusLine {
    if (solved) {
      return 'Perfect split. Tap next level to continue the demo run.';
    }
    if (_lastInvalid != null) {
      return 'Move blocked: ${_reasonLabel(_lastInvalid!)}';
    }
    if (_selectedBottleId == null) {
      return 'Tap a source bottle, then tap a destination bottle.';
    }
    return 'Source selected: $_selectedBottleId';
  }

  void selectBottle(String bottleId) {
    if (solved) {
      return;
    }

    if (_selectedBottleId == null) {
      final BottleState source = _state.byId(bottleId);
      if (source.layers.isEmpty) {
        return;
      }
      _selectedBottleId = bottleId;
      _lastInvalid = null;
      notifyListeners();
      return;
    }

    if (_selectedBottleId == bottleId) {
      _selectedBottleId = null;
      _lastInvalid = null;
      notifyListeners();
      return;
    }

    final GameState previous = _state;
    final ReducerResult result = _reducer.applyMove(
      _state,
      MoveCommand(fromBottle: _selectedBottleId!, toBottle: bottleId),
      expectedChecksum: stateChecksum(_state),
    );

    if (!result.legal) {
      _lastInvalid = result.reason;
      notifyListeners();
      return;
    }

    _history.push(previous);
    _state = result.state;
    _selectedBottleId = null;
    _lastInvalid = null;
    notifyListeners();
  }

  void undo() {
    final HistorySnapshot? snapshot = _history.undo(_state);
    if (snapshot == null) {
      return;
    }
    _state = snapshot.state;
    _selectedBottleId = null;
    _lastInvalid = null;
    notifyListeners();
  }

  void redo() {
    final HistorySnapshot? snapshot = _history.redo(_state);
    if (snapshot == null) {
      return;
    }
    _state = snapshot.state;
    _selectedBottleId = null;
    _lastInvalid = null;
    notifyListeners();
  }

  void restart() {
    _loadLevel(_index);
    notifyListeners();
  }

  void nextLevel() {
    if (!hasNextLevel) {
      _loadLevel(0);
    } else {
      _loadLevel(_index + 1);
    }
    notifyListeners();
  }

  void goToLevel(int index) {
    if (index < 0 || index >= _levels.length || index == _index) {
      return;
    }
    _loadLevel(index);
    notifyListeners();
  }

  void _loadLevel(int index) {
    _index = index;
    _state = _levels[index].toGameState();
    _selectedBottleId = null;
    _lastInvalid = null;
    _history.clear();
  }

  String _reasonLabel(MoveReasonCode reason) {
    switch (reason) {
      case MoveReasonCode.ok:
        return 'OK';
      case MoveReasonCode.sourceEqualsTarget:
        return 'same source and target';
      case MoveReasonCode.sourceEmpty:
        return 'source is empty';
      case MoveReasonCode.targetFull:
        return 'target is full';
      case MoveReasonCode.colorMismatch:
        return 'colors do not match';
      case MoveReasonCode.bottleLocked:
        return 'bottle is locked';
      case MoveReasonCode.bottleNotFound:
        return 'bottle not found';
      case MoveReasonCode.staleChecksum:
        return 'state checksum mismatch';
      case MoveReasonCode.invalidColor:
        return 'invalid color token';
    }
  }
}

Color _tokenColor(String token) {
  const Map<String, Color> palette = <String, Color>{
    'COLOR_1': Color(0xFFFF5E5B),
    'COLOR_2': Color(0xFF2DD4BF),
    'COLOR_3': Color(0xFF60A5FA),
    'COLOR_4': Color(0xFFFBBF24),
    'COLOR_5': Color(0xFFEC4899),
    'COLOR_6': Color(0xFF22C55E),
    'COLOR_7': Color(0xFFA78BFA),
    'COLOR_8': Color(0xFFF97316),
    'COLOR_9': Color(0xFF14B8A6),
    'COLOR_10': Color(0xFFE879F9),
  };

  final Color? mapped = palette[token];
  if (mapped != null) {
    return mapped;
  }

  final int hash = token.codeUnits.fold<int>(0, (int acc, int value) => acc + value);
  final double hue = (hash % 360).toDouble();
  final HSVColor hsv = HSVColor.fromAHSV(1, hue, 0.64, 0.94);
  return hsv.toColor();
}

Color _mix(Color a, Color b, double t) {
  final double clamped = t.clamp(0, 1).toDouble();
  return Color.fromARGB(
    (a.alpha + (b.alpha - a.alpha) * clamped).round(),
    (a.red + (b.red - a.red) * clamped).round(),
    (a.green + (b.green - a.green) * clamped).round(),
    (a.blue + (b.blue - a.blue) * clamped).round(),
  );
}
