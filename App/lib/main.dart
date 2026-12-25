import 'strings.dart';

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'android_ads.dart';
import 'button_tap_observer.dart';
import 'domain/puzzle.dart';
import 'lessons.dart';
import 'model_view.dart';
import 'premium.dart';
import 'welcome_flow.dart';
import 'storage.dart';
import 'durable.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PyramidApp());
}

class PyramidApp extends StatelessWidget {
  const PyramidApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Pyramid Cube Solver',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff2469df),
        surface: Colors.white,
      ).copyWith(primary: const Color(0xff2469df)),
      scaffoldBackgroundColor: const Color(0xfff6f9ff),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xfff6f9ff),
        foregroundColor: Color(0xff162d4d),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
          color: Color(0xff162d4d),
        ),
        titleLarge: TextStyle(
          fontWeight: FontWeight.w700,
          color: Color(0xff162d4d),
        ),
        bodyMedium: TextStyle(height: 1.5, color: Color(0xff536783)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    ),
    home: const Workspace(),
  );
}

class Workspace extends StatefulWidget {
  const Workspace({super.key});
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  Puzzle? p;
  LocalData? db;
  Premium? premium;
  final ads = AndroidAds();
  ButtonTapObserver? adButtonTaps;
  bool startupReady = false;
  bool welcomeFinished = false;
  String geometry = '', loadError = '';
  Uint8List? table, beginnerTable;
  bool solverAvailable = false;
  late AnimationController animation;
  Move? moving;
  bool calculating = false, autoplay = false;
  int generation = 0, tab = 0, face = 3, color = 0, step = 0, confirmed = 0;
  int? lesson;
  String mode = 'home', kind = 'manual', status = 'draft';
  String? sessionId;
  List<int> state = [], initial = [];
  List<Move> route = [], scramble = [];
  final undo = <List<int>>[], redo = <List<int>>[];
  Move practiceSelection = const Move(0);
  bool skipPracticeRequested = false;
  List<Color>? get activePremiumColors => premium?.owned == true
      ? premiumPalettes[db?.settings['premiumPalette']]
      : null;

  List<Color> get colors {
    final palette = activePremiumColors;
    if (palette != null) return palette;
    final r = db?.settings['colors'];
    return r is List && r.length == 4 && r.every((x) => x is int)
        ? r.map((x) => Color(x as int)).toList()
        : stickerColors;
  }

  List<String> get names {
    if (activePremiumColors != null) return List<String>.from(colorNames);
    final r = db?.settings['names'];
    return r is List &&
            r.length == 4 &&
            r.every((x) => x is String && x.trim().isNotEmpty && x.length < 30)
        ? List<String>.from(r)
        : List<String>.from(colorNames);
  }

  bool get labels => db?.settings['labels'] == true;
  bool get isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  bool get reduce =>
      db?.settings['reduce'] == true || MediaQuery.disableAnimationsOf(context);
  double get speed =>
      (db?.settings['speed'] is num
              ? (db!.settings['speed'] as num).toDouble()
              : 1.0)
          .clamp(.5, 2);
  @override
  void initState() {
    super.initState();
    animation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    )..addListener(() => setState(() {}));
    WidgetsBinding.instance.addObserver(this);
    if (AndroidAds.supported) {
      adButtonTaps = ButtonTapObserver(
        enabled: () =>
            mounted && startupReady && welcomeFinished && ads.canOfferAd,
        onTap: () {
          ads.daily();
        },
      )..attach();
    }
    load();
  }

  Future<void> load() async {
    Future<void>? consent;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final purchase = Premium(prefs)..addListener(premiumChanged);
      premium = purchase;
      welcomeFinished = prefs.getBool(purchase.introKey) == true;
      consent = ads.start(premium: purchase.owned);
      purchase.start();

      await AppStrings.load();
      geometry = await rootBundle.loadString('assets/geometry.json');
      p = Puzzle(jsonDecode(geometry));
      db = await LocalData.load(p!);
      state = List.from(p!.solved);
      initial = List.from(state);
      beginnerTable = (await rootBundle.load('assets/beginner.bin')).buffer
          .asUint8List();
      if (sha256.convert(beginnerTable!).toString() !=
          'c72c46d1d8149a34b1c2c675df8ec2d7dcd8a306feaf8cc5a04347645976c18f') {
        throw const FormatException('Learning data failed integrity check.');
      }
      try {
        table = (await rootBundle.load('assets/distances.bin')).buffer
            .asUint8List();
        solverAvailable =
            sha256.convert(table!).toString() ==
            'c88f6d79e203d24b0234b04f1b5e1852473ec504f3013d7904e89153518525ab';
      } catch (_) {
        solverAvailable = false;
      }
      if (!solverAvailable) {
        loadError = 'Solver data could not be verified. Restart or reinstall to restore solving.';
      }
      if (db!.data['recovery'] != null) loadError = db!.data['recovery'];
    } catch (e) {
      loadError = 'Could not start: $e';
    }
    await consent;
    if (mounted) setState(() => startupReady = true);
  }

  bool hadAccess = false;
  void premiumChanged() {
    if (mounted && hadAccess && isIOS && premium?.owned != true) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      welcomeFinished = true;
      generation++;
      autoplay = false;
      animation.stop();
    }
    hadAccess = premium?.owned == true;
    ads.updatePremium(premium?.owned == true);
    if (mounted) setState(() {});
  }

  void finishWelcome() {
    setState(() => welcomeFinished = true);
    db?.prefs.setBool(premium!.introKey, true);
  }

  Future<void> showPremium() async {
    final purchase = premium;
    if (purchase == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (c) => WelcomeFlow(
          puzzle: p!,
          premium: purchase,
          offerOnly: true,
          reduceMotion: reduce,
          onDone: () => Navigator.pop(c),
        ),
      ),
    );
  }

  @override
  void dispose() {
    generation++;
    autoplay = false;
    adButtonTaps?.dispose();
    premium?.dispose();
    animation.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) premium?.syncPurchases();
    if (s == AppLifecycleState.inactive || s == AppLifecycleState.paused) {
      autoplay = false;
      checkpoint();
    }
  }

  void message(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
    }
  }

  Future<void> persist() async {
    try {
      await db?.save();
    } catch (_) {
      message('Local save failed. Export your work before closing.');
    }
  }

  Future<void> checkpoint() async {
    if (db == null || p == null) return;
    if (tab == 0 && mode != 'home') {
      sessionId ??= DateTime.now().microsecondsSinceEpoch.toString();
      final old = db!.sessions.indexWhere((s) => s['id'] == sessionId);
      final record = {
        'id': sessionId,
        'date': old < 0
            ? DateTime.now().toIso8601String()
            : db!.sessions[old]['date'],
        'initial': mode == 'edit'
            ? List<int>.from(state)
            : List<int>.from(initial),
        'moves': route.map((m) => m.toJson()).toList(),
        'step': step,
        'confirmed': confirmed,
        'kind': kind,
        'status': mode == 'edit' ? 'draft' : status,
        'note': old < 0 ? '' : db!.sessions[old]['note'] ?? '',
      };
      if (old < 0) {
        db!.sessions.insert(0, record);
      } else {
        db!.sessions[old] = record;
      }
    }
    if (tab == 2) {
      db!.data['practiceDraft'] = {
        'state': List.from(state),
        'initial': List.from(initial),
        'scramble': scramble.map((m) => m.toJson()).toList(),
        'lesson': lesson,
      };
    }
    await persist();
  }

  Future<bool> ask(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(t('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(t('Continue')),
            ),
          ],
        ),
      ) ??
      false;
  void editor({List<int>? input}) {
    generation++;
    autoplay = false;
    setState(() {
      tab = 0;
      mode = 'edit';
      kind = 'manual';
      face = 3;
      sessionId = null;
      status = 'draft';
      route = [];
      step = confirmed = 0;
      state = input == null ? List.filled(36, -1) : List.from(input);
      initial = List.from(state);
      undo.clear();
      redo.clear();
    });
    checkpoint();
  }

  void edit(int id) {
    if (moving != null || calculating) return;
    undo.add(List.from(state));
    redo.clear();
    generation++;
    setState(() => state[id] = color);
    checkpoint();
  }

  Future<void> solve({bool beginner = false}) async {
    final source = beginner && mode == 'player'
        ? List<int>.from(initial)
        : List<int>.from(state);
    final error = p!.validate(source);
    if (error != null) {
      message(error);
      return;
    }
    if (!solverAvailable) {
      message(loadError);
      return;
    }
    final token = ++generation;
    setState(() => calculating = true);
    try {
      final result = await compute(solveWorker, {
        'geometry': geometry,
        'state': source,
        'table': beginner ? beginnerTable! : table!,
        'beginner': beginner,
      });
      if (!mounted || token != generation) return;
      setState(() {
        initial = List.from(source);
        state = List.from(source);
        route = result.map(Move.fromJson).toList();
        step = confirmed = 0;
        mode = 'player';
        status = 'in progress';
        calculating = false;
      });
      await checkpoint();
      if (route.isEmpty) message('Already solved. All four faces match.');
    } catch (e) {
      if (mounted && token == generation) {
        setState(() => calculating = false);
        message(e.toString());
      }
    }
  }

  Future<void> turn(
    Move m, {
    bool save = true,
    bool practicePlayback = false,
  }) async {
    if (moving != null) return;
    if (db?.settings['haptics'] == true && !kIsWeb) {
      HapticFeedback.selectionClick();
    }
    setState(() => moving = m);
    animation.duration = Duration(
      milliseconds: reduce
          ? 90
          : practicePlayback
          ? (900 / (1 - practiceOrbitFraction)).round()
          : (850 / speed).round(),
    );
    if (!reduce && !practicePlayback) {
      await Future<void>.delayed(const Duration(milliseconds: 160));
    }
    if (!mounted || (practicePlayback && skipPracticeRequested)) return;
    try {
      await animation.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted) return;
    setState(() {
      state = p!.apply(state, m);
      moving = null;
      animation.value = 0;
    });
    if (save) await checkpoint();
  }

  Future<void> next({bool manual = true}) async {
    if (step >= route.length || moving != null) return;
    await turn(route[step], save: false);
    if (!mounted) return;
    setState(() {
      step++;
      if (manual) confirmed = step;
    });
    await checkpoint();
  }

  Future<void> previous() async {
    autoplay = false;
    if (step == 0 || moving != null) return;
    await turn(route[step - 1].undo, save: false);
    if (!mounted) return;
    setState(() => step--);
    await checkpoint();
  }

  Future<void> play() async {
    if (autoplay) {
      setState(() => autoplay = false);
      return;
    }
    setState(() => autoplay = true);
    while (mounted &&
        autoplay &&
        step < route.length &&
        tab == 0 &&
        mode == 'player') {
      await next(manual: false);
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    if (mounted) setState(() => autoplay = false);
  }

  void jump(int n) {
    if (moving != null) return;
    setState(() {
      autoplay = false;
      step = n;
      state = p!.applyAll(initial, route.take(n));
    });
    checkpoint();
  }

  void practice({int? exercise, bool resume = false}) {
    generation++;
    autoplay = false;
    setState(() {
      tab = 2;
      mode = 'practice';
      lesson = exercise;
      sessionId = null;
      route = [];
      undo.clear();
      redo.clear();
      if (resume && db!.data['practiceDraft'] is Map) {
        final d = db!.data['practiceDraft'];
        state = List<int>.from(d['state']);
        initial = List<int>.from(d['initial']);
        scramble = (d['scramble'] as List)
            .map((j) => Move.fromJson(Map<String, dynamic>.from(j)))
            .toList();
        lesson = d['lesson'];
      } else {
        scramble = exercise == null
            ? p!.scramble(Random())
            : lessons[exercise].setup;
        state = p!.applyAll(p!.solved, scramble);
        initial = List.from(state);
      }
      final first =
          (lesson != null ? scramble.firstOrNull : null) ?? const Move(0);
      practiceSelection = Move(first.axis, tip: first.tip);
    });
    checkpoint();
  }

  void selectPracticePart(int axis, {bool tip = false}) {
    if (moving != null || calculating) return;
    setState(() => practiceSelection = Move(axis, tip: tip));
  }

  void selectPracticeSticker(int id) {
    final bary = List<int>.from(p!.geometry['cells'][id]['bary']);
    final maxWeight = bary.reduce(max);
    if (maxWeight >= 4) {
      selectPracticePart(bary.indexOf(maxWeight), tip: maxWeight >= 7);
    }
  }

  Future<void> practiceTurn(bool inverse) async {
    if (moving != null || calculating) return;
    final selection = practiceSelection;
    undo.add(List.from(state));
    await turn(Move(selection.axis, tip: selection.tip, inverse: inverse));
    if (!mounted || tab != 2 || !p!.isSolved(state)) return;
    final exercise = lesson;
    if (exercise != null && !db!.lessons.contains(exercise)) {
      setState(() => db!.lessons.add(exercise));
      await persist();
      if (mounted) message('Exercise complete. Lesson progress saved.');
    } else {
      message('Solved!');
    }
  }

  void skipPracticeSolution() {
    if (!calculating || skipPracticeRequested) return;
    setState(() => skipPracticeRequested = true);
    if (animation.isAnimating) animation.stop();
  }

  Future<void> solvePractice() async {
    if (!solverAvailable || moving != null || calculating) return;
    final source = List<int>.from(state);
    setState(() {
      calculating = true;
      skipPracticeRequested = false;
    });
    try {
      final result = await compute(solveWorker, {
        'geometry': geometry,
        'state': source,
        'table': table!,
      });
      if (!mounted || result.isEmpty) return;
      final moves = result.map(Move.fromJson).toList();
      final solved = p!.applyAll(source, moves);
      undo.add(source);
      for (final move in moves) {
        if (skipPracticeRequested) break;
        setState(() => practiceSelection = move);
        await turn(move, save: false, practicePlayback: true);
        if (!mounted) return;
      }
      if (skipPracticeRequested) {
        setState(() {
          state = solved;
          moving = null;
          animation.value = 0;
        });
      }
      await checkpoint();
      if (mounted) message('Solved!');
    } catch (e) {
      message(e.toString());
    } finally {
      if (mounted) {
        setState(() {
          calculating = false;
          skipPracticeRequested = false;
        });
      }
    }
  }

  void switchTab(int n) {
    if (moving != null || calculating) return;
    checkpoint();
    autoplay = false;
    if (n == 2) {
      practice(resume: db!.data['practiceDraft'] != null);
      return;
    }
    setState(() {
      tab = n;
      if (n == 0) {
        mode = 'home';
        state = List.from(p!.solved);
        sessionId = null;
        route = [];
      }
    });
  }

  String description(Move m) =>
      'Turn the ${['upper', 'left', 'right', 'back'][m.axis]} ${m.tip ? 'tip only' : 'two-level section'} ${m.inverse ? 'counterclockwise' : 'clockwise'} by 120°, looking straight at that vertex.';
  Widget title(String a, String b) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 8, 22, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(a, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 6),
        Text(b),
      ],
    ),
  );
  Widget model({
    bool editable = false,
    bool practicing = false,
    int? focus,
  }) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    height: practicing || MediaQuery.sizeOf(context).height < 700 ? 280 : 340,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(28),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xffedf5ff), Color(0xffe0ecfe)],
      ),
    ),
    child: ModelView(
      puzzle: p!,
      state: state,
      move: moving,
      progress: animation.value,
      labels: labels || editable,
      face: focus,
      colors: colors,
      names: names,
      flagged: editable ? p!.conflicts(state) : {},
      onSticker: editable
          ? edit
          : practicing
          ? selectPracticeSticker
          : null,
      selectedPart: practicing ? practiceSelection : null,
      showViewButtons: !practicing,
      followTurn: practicing && calculating,
      reduceMotion: reduce,
      partActions: !practicing || moving != null || calculating
          ? null
          : {
              for (var axis = 0; axis < 4; axis++)
                for (final tip in [false, true])
                  CustomSemanticsAction(
                    label:
                        'Select ${['upper', 'left', 'right', 'back'][axis]} ${tip ? 'tip' : 'section'}',
                  ): () =>
                      selectPracticePart(axis, tip: tip),
            },
    ),
  );
  Widget panel(List<Widget> children) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
  Widget action(String text, IconData icon, VoidCallback? fn) =>
      FilledButton.icon(onPressed: fn, icon: Icon(icon), label: Text(text));
  @override
  Widget build(BuildContext context) {
    if (!startupReady ||
        p == null ||
        db == null ||
        premium == null ||
        premium!.checkingAccess) {
      return Scaffold(
        body: Center(
          child: loadError.isEmpty
              ? const CircularProgressIndicator()
              : Text(loadError),
        ),
      );
    }
    if (premium!.needsWelcome(welcomeFinished)) {
      final locked = isIOS && welcomeFinished;
      return WelcomeFlow(
        key: ValueKey(locked),
        offerOnly: locked,
        puzzle: p!,
        premium: premium!,
        showOffer: !isIOS || locked,
        reduceMotion: reduce,
        onDone: finishWelcome,
        beforeOffer: ads.canOfferAd ? ads.onboarding : null,
      );
    }
    return PopScope(
      canPop: tab == 0 && mode == 'home',
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && moving == null) switchTab(0);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            tab == 1
                ? 'Learn'
                : tab == 2
                ? 'Practice'
                : mode == 'edit'
                ? 'Enter colors'
                : mode == 'player'
                ? 'Follow the turns'
                : 'Solve',
          ),
          leading: mode != 'home' && tab == 0
              ? IconButton(
                  tooltip: 'Back to Solve',
                  onPressed: moving == null ? () => switchTab(0) : null,
                  icon: const Icon(Icons.arrow_back),
                )
              : null,
          actions: [
            if (tab == 0)
              IconButton(
                tooltip: 'History',
                onPressed: moving == null ? history : null,
                icon: const Icon(Icons.history_rounded),
              ),
            IconButton(
              tooltip: 'Settings',
              onPressed: moving == null ? settings : null,
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: reduce ? 0 : 280),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, .025),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: ListView(
                key: ValueKey('$tab/$mode'),
                padding: const EdgeInsets.only(bottom: 24),
                children: tab == 1
                    ? learnView()
                    : tab == 2
                    ? practiceView()
                    : mode == 'edit'
                    ? editView()
                    : mode == 'player'
                    ? playerView()
                    : homeView(),
              ),
            ),
          ),
        ),
        bottomNavigationBar: tab == 0 && mode == 'edit'
            ? null
            : Container(
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: const Color(0xffe0ebff)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x122469df),
                      blurRadius: 24,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: NavigationBarTheme(
                    data: NavigationBarThemeData(
                      backgroundColor: Colors.white,
                      surfaceTintColor: Colors.transparent,
                      elevation: 0,
                      indicatorColor: const Color(0xff2469df),
                      indicatorShape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      iconTheme: WidgetStateProperty.resolveWith(
                        (states) => IconThemeData(
                          color: states.contains(WidgetState.selected)
                              ? Colors.white
                              : const Color(0xff2469df),
                          size: 25,
                        ),
                      ),
                      labelTextStyle: WidgetStateProperty.resolveWith(
                        (states) => TextStyle(
                          color: const Color(0xff2469df),
                          fontSize: 12,
                          fontWeight: states.contains(WidgetState.selected)
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                      overlayColor: const WidgetStatePropertyAll(
                        Color(0x142469df),
                      ),
                    ),
                    child: NavigationBar(
                      height: 76,
                      animationDuration: Duration(
                        milliseconds: reduce ? 0 : 320,
                      ),
                      selectedIndex: tab,
                      onDestinationSelected: switchTab,
                      destinations: [
                        for (final entry in [
                          (
                            Icons.view_in_ar_outlined,
                            Icons.view_in_ar,
                            'Solve',
                          ),
                          (Icons.school_outlined, Icons.school, 'Learn'),
                          (
                            Icons.extension_outlined,
                            Icons.extension,
                            'Practice',
                          ),
                        ].indexed)
                          NavigationDestination(
                            icon: AnimatedScale(
                              scale: tab == entry.$1 ? 1.08 : 1,
                              duration: Duration(
                                milliseconds: reduce ? 0 : 260,
                              ),
                              curve: Curves.easeOutCubic,
                              child: Icon(
                                tab == entry.$1 ? entry.$2.$2 : entry.$2.$1,
                              ),
                            ),
                            label: t(entry.$2.$3),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  List<Widget> homeView() => [
    title(
      'Your puzzle. Every turn.',
      'Enter four faces, then follow a solution in 3D.',
    ),
    model(),
    panel([
      FilledButton.icon(
        onPressed: () => editor(),
        icon: const Icon(Icons.palette_outlined),
        label: Text(t('Enter colors on the 3D model')),
      ),
      const SizedBox(height: 14),
      if (db!.sessions.isNotEmpty)
        Card(
          child: ListTile(
            leading: const Icon(Icons.play_circle_outline),
            title: Text(t('Continue your last session')),
            subtitle: Text(
              '${db!.sessions.first['status']} · ${db!.sessions.first['moves'].length} turns',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openSession(db!.sessions.first),
          ),
        ),
      TextButton.icon(
        onPressed: hold,
        icon: const Icon(Icons.help_outline),
        label: Text(t('Is this my puzzle? How to hold it')),
      ),
      if (loadError.isNotEmpty)
        Text(loadError, style: const TextStyle(color: Colors.deepOrange)),
    ]),
  ];
  List<Widget> editView() {
    final error = p!.validate(state);
    final ids = [
      for (int i = 0; i < 36; i++)
        if (p!.geometry['cells'][i]['face'] == face) i,
    ];
    return [
      title(
        'Paint what you see',
        'Choose a color, then tap a sticker. Reveal hidden sides with the face controls.',
      ),
      panel([
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (int f = 0; f < 4; f++)
              ChoiceChip(
                label: Text(['Base', 'Right side', 'Left side', 'Front'][f]),
                selected: face == f,
                onSelected: (_) => setState(() => face = f),
              ),
          ],
        ),
      ]),
      model(editable: true, focus: face),
      panel([
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (int c = 0; c < 4; c++)
              ChoiceChip(
                avatar: CircleAvatar(backgroundColor: colors[c], radius: 9),
                label: Text(
                  '${names[c]} ${state.where((x) => x == c).length}/9',
                ),
                selected: color == c,
                onSelected: (_) => setState(() => color = c),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          children: [
            IconButton(
              tooltip: 'Undo color edit',
              onPressed: undo.isEmpty
                  ? null
                  : () {
                      redo.add(List.from(state));
                      setState(() => state = undo.removeLast());
                      generation++;
                      checkpoint();
                    },
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              tooltip: 'Redo color edit',
              onPressed: redo.isEmpty
                  ? null
                  : () {
                      undo.add(List.from(state));
                      setState(() => state = redo.removeLast());
                      generation++;
                      checkpoint();
                    },
              icon: const Icon(Icons.redo),
            ),
            TextButton(
              onPressed: () async {
                if (await ask(
                  'Clear this face?',
                  'Undo can restore its nine colors.',
                )) {
                  undo.add(List.from(state));
                  redo.clear();
                  setState(() {
                    for (final i in ids) {
                      state[i] = -1;
                    }
                  });
                  checkpoint();
                }
              },
              child: Text(t('Clear face')),
            ),
            TextButton(
              onPressed: () async {
                if (await ask(
                  'Reset colors?',
                  'The current session stays in History. A new empty input will start.',
                )) {
                  editor();
                }
              },
              child: Text(t('Reset')),
            ),
          ],
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(t('Accessible sticker controls')),
          subtitle: Text(t('Same 3D state · larger tap targets')),
          children: [
            for (final i in ids)
              ListTile(
                title: Text(
                  'Sticker ${i + 1} · ${state[i] < 0 ? 'Unset' : names[state[i]]}',
                ),
                trailing: const Icon(Icons.palette),
                onTap: () => edit(i),
              ),
          ],
        ),
        Card(
          color: error == null
              ? const Color(0xffe9f7f0)
              : const Color(0xfffff4df),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  error == null
                      ? Icons.check_circle_outline
                      : Icons.info_outline,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    error ?? 'All pieces and counts are valid. Ready to solve.',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        action(
          calculating ? 'Finding your turns…' : 'Solve this state',
          Icons.auto_awesome_outlined,
          error == null && !calculating && solverAvailable ? solve : null,
        ),
        if (calculating)
          TextButton(
            onPressed: () {
              generation++;
              setState(() => calculating = false);
            },
            child: Text(t('Cancel calculation')),
          ),
        TextButton(
          onPressed: hold,
          child: Text(t('Check orientation and color scheme')),
        ),
      ]),
    ];
  }

  List<Widget> playerView() => [
    title(
      step == route.length
          ? 'Check your puzzle'
          : '${step + 1} of ${route.length} turns',
      step == route.length
          ? 'All four model faces are now uniform.'
          : description(route[step]),
    ),
    model(),
    panel([
      LinearProgressIndicator(
        value: route.isEmpty ? 1 : step / route.length,
        minHeight: 5,
        borderRadius: BorderRadius.circular(8),
      ),
      const SizedBox(height: 16),
      if (step < route.length)
        Text(
          route[step].notation,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
      Row(
        children: [
          IconButton(
            tooltip: 'Previous turn',
            onPressed: step > 0 && moving == null ? previous : null,
            icon: const Icon(Icons.skip_previous_rounded),
          ),
          Expanded(
            child: action(
              autoplay ? 'Pause demo' : 'Play demo',
              autoplay ? Icons.pause : Icons.play_arrow,
              step < route.length || autoplay ? play : null,
            ),
          ),
          IconButton(
            tooltip: 'Replay previous turn',
            onPressed: step > 0 && moving == null
                ? () async {
                    await previous();
                    if (mounted) await next(manual: false);
                  }
                : null,
            icon: const Icon(Icons.replay),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (step < route.length)
        OutlinedButton.icon(
          onPressed: moving == null ? () => next() : null,
          icon: const Icon(Icons.check),
          label: const Text("I've done it · next turn"),
        ),
      const SizedBox(height: 8),
      Text(
        'Demo is a preview. $confirmed of ${route.length} turns confirmed by you.',
        style: const TextStyle(fontSize: 12),
      ),
      if (step == route.length) ...[
        const SizedBox(height: 12),
        action(
          status == 'completed'
              ? 'Solved · saved'
              : 'My physical puzzle is solved',
          Icons.check_circle_outline,
          status == 'completed'
              ? null
              : () async {
                  setState(() {
                    status = 'completed';
                    confirmed = route.length;
                  });
                  final completedSession = sessionId;
                  await checkpoint();
                  if (!mounted ||
                      tab != 0 ||
                      mode != 'player' ||
                      sessionId != completedSession ||
                      status != 'completed') {
                    return;
                  }
                  message('Your confirmation was saved.');
                },
        ),
        TextButton(
          onPressed: () {
            final input = List<int>.from(initial);
            editor(input: input);
            message(
              'Compare the entered colors with your physical puzzle. The old session remains in History.',
            );
          },
          child: Text(t('My puzzle looks different · review input')),
        ),
      ],
      Wrap(
        spacing: 5,
        runSpacing: 5,
        children: [
          for (int i = 0; i < route.length; i++)
            ActionChip(
              label: Text('${i + 1}  ${route[i].notation}'),
              backgroundColor: i < step
                  ? const Color(0xffe4efff)
                  : Colors.white,
              onPressed: moving == null ? () => jump(i) : null,
            ),
        ],
      ),
      Row(
        children: [
          Text(t('Demo speed')),
          Expanded(
            child: Slider(
              value: speed,
              min: .5,
              max: 2,
              divisions: 3,
              label: '$speed×',
              onChanged: (v) {
                setState(() => db!.settings['speed'] = v);
                persist();
              },
            ),
          ),
        ],
      ),
      Wrap(
        spacing: 8,
        children: [
          TextButton(onPressed: hold, child: Text(t('How to hold'))),
          TextButton(
            onPressed: () => lessonDetail(1),
            child: Text(t('How to read moves')),
          ),
          TextButton(
            onPressed: () => jump(0),
            child: Text(t('Start from entered state')),
          ),
          TextButton(
            onPressed: moving == null && !calculating
                ? () async {
                    if (await ask(
                      'Use the staged learning route?',
                      'Restart this input with tip matching, axial alignment, base-edge insertion and final-edge commutators. This route is longer than the exact body solution. Completed edges can move temporarily within a restoring sequence.',
                    )) {
                      await solve(beginner: true);
                    }
                  }
                : null,
            child: Text(t('Show staged learning route')),
          ),
        ],
      ),
    ]),
  ];
  List<Widget> learnView() => [
    title(
      'Learn by turning',
      'Six hands-on lessons. Every exercise uses the real 3D puzzle.',
    ),
    Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          for (int i = 0; i < lessons.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xffe8f1ff),
                    child: db!.lessons.contains(i)
                        ? const Icon(Icons.check)
                        : Text('${i + 1}'),
                  ),
                  title: Text(lessons[i].title),
                  subtitle: Text(lessons[i].subtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => lessonDetail(i),
                ),
              ),
            ),
        ],
      ),
    ),
  ];
  Future<void> lessonDetail(int i) async {
    final exercise = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => LessonScreen(
          puzzle: p!,
          lesson: lessons[i],
          colors: colors,
          names: names,
          reduce: reduce,
          speed: speed,
          beginnerTable: beginnerTable!,
        ),
      ),
    );
    if (mounted && exercise == true) practice(exercise: i);
  }

  Widget practiceDirectionButton(
    String label,
    IconData icon,
    VoidCallback? onPressed,
  ) => FilledButton.tonal(
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 78),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      backgroundColor: const Color(0xffe5efff),
      foregroundColor: const Color(0xff174b9d),
    ),
    onPressed: onPressed,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 27),
        const SizedBox(height: 5),
        Text(
          t(label),
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  List<Widget> practiceView() {
    final busy = moving != null || calculating;
    final part = practiceSelection;
    final selectedName =
        '${['Upper', 'Left', 'Right', 'Back'][part.axis]} ${part.tip ? 'tip' : 'section'}';
    return [
      title(
        lesson == null ? 'Practice turns' : lessons[lesson!].title,
        lesson == null
            ? 'Tap a tip or a sticker just below it to choose what turns.'
            : lessons[lesson!].goal,
      ),
      model(practicing: true),
      panel([
        Center(
          child: Text(
            calculating ? 'Solving…' : '$selectedName selected',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: practiceDirectionButton(
                'Counterclockwise',
                Icons.rotate_left,
                busy ? null : () => practiceTurn(true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: practiceDirectionButton(
                'Clockwise',
                Icons.rotate_right,
                busy ? null : () => practiceTurn(false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (calculating)
          action(
            'Skip',
            Icons.skip_next_rounded,
            skipPracticeRequested ? null : skipPracticeSolution,
          )
        else
          action(
            'Solve',
            Icons.auto_awesome_outlined,
            busy || !solverAvailable || p!.isSolved(state)
                ? null
                : solvePractice,
          ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: busy || undo.isEmpty
                  ? null
                  : () {
                      setState(() => state = undo.removeLast());
                      checkpoint();
                    },
              icon: const Icon(Icons.undo),
              label: const Text('Undo'),
            ),
            TextButton.icon(
              onPressed: busy ? null : () => practice(),
              icon: const Icon(Icons.shuffle),
              label: const Text('Scramble'),
            ),
            TextButton.icon(
              onPressed: busy
                  ? null
                  : () {
                      undo.clear();
                      setState(() => state = List.from(initial));
                      checkpoint();
                    },
              icon: const Icon(Icons.restart_alt),
              label: const Text('Reset'),
            ),
          ],
        ),
      ]),
    ];
  }

  void openSession(dynamic s) {
    generation++;
    autoplay = false;
    setState(() {
      tab = 0;
      sessionId = s['id'];
      initial = List<int>.from(s['initial']);
      route = (s['moves'] as List)
          .map((m) => Move.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      step = s['status'] == 'completed' ? route.length : s['confirmed'];
      confirmed = s['confirmed'];
      status = s['status'];
      kind = s['kind'] ?? 'manual';
      mode = status == 'draft' ? 'edit' : 'player';
      state = mode == 'edit'
          ? List.from(initial)
          : p!.applyAll(initial, route.take(step));
      face = 3;
      undo.clear();
      redo.clear();
    });
    message(
      'Conventional view restored. Check your physical puzzle before continuing.',
    );
  }

  Future<void> history() async {
    await checkpoint();
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(c).height * .75,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    t('Your sessions'),
                    style: Theme.of(c).textTheme.titleLarge,
                  ),
                ),
                Expanded(
                  child: db!.sessions.isEmpty
                      ? Center(
                          child: Text(
                            t('Saved inputs and solutions will appear here.'),
                          ),
                        )
                      : ListView(
                          children: [
                            for (final s in List<dynamic>.from(db!.sessions))
                              ListTile(
                                title: Text(
                                  s['note'].toString().isEmpty
                                      ? '${s['status']} · ${s['moves'].length} turns'
                                      : s['note'],
                                ),
                                subtitle: Text(
                                  '${s['date'].toString().substring(0, 10)} · ${s['confirmed']} confirmed',
                                ),
                                onTap: () {
                                  Navigator.pop(c);
                                  openSession(s);
                                },
                                trailing: PopupMenuButton<String>(
                                  onSelected: (v) async {
                                    if (v == 'delete') {
                                      final index = db!.sessions.indexOf(s);
                                      db!.sessions.remove(s);
                                      if (sessionId == s['id']) {
                                        setState(() {
                                          sessionId = null;
                                          mode = 'home';
                                          state = List.from(p!.solved);
                                        });
                                      }
                                      await persist();
                                      update(() {});
                                      if (mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(t('Session deleted')),
                                            action: SnackBarAction(
                                              label: 'Undo',
                                              onPressed: () {
                                                db!.sessions.insert(
                                                  min(
                                                    index,
                                                    db!.sessions.length,
                                                  ),
                                                  s,
                                                );
                                                persist();
                                                if (c.mounted) update(() {});
                                              },
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                    if (v == 'duplicate' && c.mounted) {
                                      Navigator.pop(c);
                                      editor(
                                        input: List<int>.from(s['initial']),
                                      );
                                    }
                                    if (v == 'note') {
                                      final text = await editText(
                                        t('Session note'),
                                        s['note'] ?? '',
                                        500,
                                      );
                                      if (text != null) {
                                        s['note'] = text;
                                        await persist();
                                        if (c.mounted) update(() {});
                                      }
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                      value: 'duplicate',
                                      child: Text(t('Duplicate input')),
                                    ),
                                    PopupMenuItem(
                                      value: 'note',
                                      child: Text(t('Add / edit note')),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text(t('Delete')),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<String?> editText(String title, String value, int limit) async {
    final controller = TextEditingController(text: value);
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(controller: controller, maxLength: limit),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, controller.text),
            child: Text(t('Save')),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    controller.dispose();
    return result;
  }

  Future<void> exportData() async {
    await checkpoint();
    try {
      final bytes = Uint8List.fromList(utf8.encode(db!.export()));
      await SharePlus.instance.share(
        ShareParams(
          sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1),
          files: [XFile.fromData(bytes, mimeType: 'application/json')],
          fileNameOverrides: ['pyramid-backup.json'],
          subject: 'Puzzle backup',
        ),
      );
    } catch (e) {
      message('Export failed: $e');
    }
  }

  Future<void> importData() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Pyramid backup',
            extensions: ['json'],
            uniformTypeIdentifiers: ['public.json'],
          ),
        ],
      );
      if (file == null) return;
      if (await file.length() > 2 * 1024 * 1024) {
        throw const FormatException('Choose a JSON backup smaller than 2 MB.');
      }
      final source = utf8.decode(await file.readAsBytes());
      db!.checkImport(source, p!);
      final conflicts = await db!.import(source, p!);
      if (mounted) setState(() {});
      message('Backup merged. $conflicts matching sessions kept unchanged.');
    } catch (e) {
      message('Import rejected. Existing data is unchanged. $e');
    }
  }

  Future<void> hold() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('Keep the same orientation'),
                  style: Theme.of(c).textTheme.titleLarge,
                ),
                SizedBox(
                  height: 260,
                  child: ModelView(
                    puzzle: p!,
                    state: p!.solved,
                    labels: true,
                    colors: colors,
                    names: names,
                  ),
                ),
                Text(
                  t(
                    'U above · L left · R right · B points away. Keep the base horizontal. Clockwise means looking straight at the named vertex from outside. Orbiting never changes these names.',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  t(
                    'Standard Pyraminx only: four triangular faces, nine stickers per face, six two-color edges, four axial pieces and four small independent tips. Other cuts need a different solver.',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  t(
                    'Match the physical axial/tip combinations to the 3D reference before entering colors. Settings can change color appearance and labels; face IDs and chirality stay fixed.',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.pop(c),
                  child: Text(t('Got it')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> settings() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(c).height * .83,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  t('Settings'),
                  style: Theme.of(c).textTheme.headlineMedium,
                ),
                if (!isIOS)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.auto_awesome_rounded),
                    title: const Text('Lifetime Premium'),
                    subtitle: Text(
                      premium?.owned == true
                          ? 'Unlocked • Three exclusive palettes'
                          : 'Explore three exclusive palettes',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.pop(c);
                      showPremium();
                    },
                  ),
                if (!isIOS && premium != null)
                  ListenableBuilder(
                    listenable: premium!,
                    builder: (context, _) {
                      final purchase = premium!;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.restore_rounded),
                        title: const Text('Restore purchases'),
                        subtitle: purchase.notice == null
                            ? null
                            : Text(purchase.notice!),
                        onTap: purchase.canRestore ? purchase.restore : null,
                      );
                    },
                  ),
                if (!isIOS && premium?.owned == true)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        for (final option in [
                          'Standard',
                          ...premiumPalettes.keys,
                        ])
                          ChoiceChip(
                            label: Text(option),
                            selected:
                                (db!.settings['premiumPalette'] ??
                                    'Standard') ==
                                option,
                            onSelected: (_) {
                              setState(() {
                                if (option == 'Standard') {
                                  db!.settings.remove('premiumPalette');
                                } else {
                                  db!.settings['premiumPalette'] = option;
                                }
                              });
                              update(() {});
                              persist();
                            },
                          ),
                      ],
                    ),
                  ),
                if (ads.canOfferAd && ads.privacyRequired)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: const Text('Ad privacy choices'),
                    onTap: () async {
                      if (!await ads.privacy() && mounted) {
                        message(
                          'Ad privacy choices are unavailable right now.',
                        );
                      }
                    },
                  ),
                SwitchListTile(
                  title: Text(t('Color labels')),
                  value: labels,
                  onChanged: (v) {
                    setState(() => db!.settings['labels'] = v);
                    update(() {});
                    persist();
                  },
                ),
                SwitchListTile(
                  title: Text(t('Reduce motion')),
                  subtitle: Text(t('Short before / after turns')),
                  value: reduce,
                  onChanged: (v) {
                    setState(() => db!.settings['reduce'] = v);
                    update(() {});
                    persist();
                  },
                ),
                SwitchListTile(
                  title: Text(t('Haptic turn feedback')),
                  value: db!.settings['haptics'] == true,
                  onChanged: (v) {
                    db!.settings['haptics'] = v;
                    update(() {});
                    persist();
                  },
                ),
                const SizedBox(height: 12),
                Text(
                  t('Puzzle colors'),
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  t(
                    'Change appearance and labels. Face IDs stay fixed; confirm your physical scheme in the 3D reference.',
                  ),
                ),
                for (int i = 0; i < 4; i++)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: colors[i],
                      child: Text('${i + 1}'),
                    ),
                    title: Text(names[i]),
                    trailing: const Icon(Icons.edit),
                    onTap: () async {
                      final label = await editText(
                        'Color ID ${i + 1}: label',
                        names[i],
                        24,
                      );
                      if (label == null || label.trim().isEmpty) return;
                      final hex = await editText(
                        t('RGB hex · e.g. EF534F'),
                        colors[i].toARGB32().toRadixString(16).substring(2),
                        6,
                      );
                      if (hex == null) return;
                      final value = int.tryParse(hex, radix: 16);
                      if (value == null || hex.length != 6) {
                        message('Enter six hexadecimal digits.');
                        return;
                      }
                      final cs = colors.map((c) => c.toARGB32()).toList(),
                          ns = names;
                      cs[i] = 0xff000000 | value;
                      ns[i] = label.trim();
                      setState(() {
                        db!.settings.remove('premiumPalette');
                        db!.settings['colors'] = cs;
                        db!.settings['names'] = ns;
                      });
                      persist();
                      if (c.mounted) update(() {});
                    },
                  ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.ios_share),
                  title: Text(t('Export local backup')),
                  onTap: exportData,
                ),
                ListTile(
                  leading: const Icon(Icons.file_open_outlined),
                  title: Text(t('Import and merge backup')),
                  subtitle: Text(t('Existing sessions are preserved')),
                  onTap: () {
                    if (isIOS) Navigator.pop(c);
                    importData();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: Text(t('Delete all local progress')),
                  onTap: () async {
                    if (await ask(
                      'Delete all progress?',
                      'This removes inputs, solutions, lessons and practice records. Export a backup first if needed.',
                    )) {
                      db!.data.remove('practiceDraft');
                      db!.sessions.clear();
                      db!.lessons.clear();
                      db!.practice.clear();
                      sessionId = null;
                      mode = 'home';
                      await persist();
                      await purgeDurableHistory();
                      if (c.mounted) Navigator.pop(c);
                      switchTab(0);
                    }
                  },
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(c);
                    hold();
                  },
                  child: Text(t('Puzzle and move help')),
                ),
                TextButton(
                  onPressed: () => showLicensePage(
                    context: c,
                    applicationName: 'Pyramid Cube Solver',
                    applicationVersion: isIOS ? '1.2.3' : '1.2.1',
                  ),
                  child: Text(t('Open-source licenses')),
                ),
                if (isIOS) ...[
                  const SelectableText('Support\nsugardevteam@gmail.com'),
                  TextButton(
                    onPressed: () async {
                      const channel = MethodChannel('pyramid/ios_support');
                      try {
                        if (await channel.invokeMethod<bool>(
                              'openPrivacyPolicy',
                            ) ==
                            true) {
                          return;
                        }
                      } on PlatformException {
                        // Keep the support address visible if Safari cannot open.
                      }
                      if (c.mounted) {
                        message('Privacy policy could not be opened.');
                      }
                    },
                    child: const Text('Privacy policy'),
                  ),
                ],
                Text(
                  t(
                    isIOS
                        ? 'Version 1.2.3 · geometry v1'
                        : 'Version 1.2.1 · geometry v1',
                  ),
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LessonScreen extends StatefulWidget {
  final Puzzle puzzle;
  final Lesson lesson;
  final List<Color> colors;
  final List<String> names;
  final bool reduce;
  final double speed;
  final Uint8List beginnerTable;
  const LessonScreen({
    super.key,
    required this.puzzle,
    required this.lesson,
    required this.colors,
    required this.names,
    required this.reduce,
    required this.speed,
    required this.beginnerTable,
  });
  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController animation;
  late List<int> state;
  Move? move;
  int step = 0;
  bool playing = false;
  late final List<Move> route;
  @override
  void initState() {
    super.initState();
    state = widget.puzzle.applyAll(widget.puzzle.solved, widget.lesson.setup);
    route = identical(widget.lesson, lessons.last)
        ? widget.puzzle.beginnerSolve(state, widget.beginnerTable)
        : widget.lesson.setup.reversed.map((m) => m.undo).toList();
    animation = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: widget.reduce ? 90 : (850 / widget.speed).round(),
      ),
    )..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  Future<void> demo() async {
    if (playing) return;
    setState(() => playing = true);
    if (step == route.length) {
      step = 0;
      state = widget.puzzle.applyAll(widget.puzzle.solved, widget.lesson.setup);
    }
    while (mounted && step < route.length) {
      setState(() => move = route[step]);
      try {
        await animation.forward(from: 0).orCancel;
      } on TickerCanceled {
        return;
      }
      if (!mounted) return;
      setState(() {
        state = widget.puzzle.apply(state, move!);
        move = null;
        step++;
      });
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    if (mounted) setState(() => playing = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.lesson.title)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            SizedBox(
              height: 340,
              child: ModelView(
                puzzle: widget.puzzle,
                state: state,
                move: move,
                progress: animation.value,
                colors: widget.colors,
                names: widget.names,
                labels: true,
              ),
            ),
            FilledButton.icon(
              onPressed: playing ? null : demo,
              icon: const Icon(Icons.play_arrow),
              label: Text(
                playing
                    ? 'Demonstrating turn ${step + 1}'
                    : 'Watch the 3D demonstration',
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.lesson.subtitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(widget.lesson.instruction),
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(widget.lesson.goal),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: playing ? null : () => Navigator.pop(context, true),
              child: Text(t('Start hands-on exercise')),
            ),
          ],
        ),
      ),
    ),
  );
}
