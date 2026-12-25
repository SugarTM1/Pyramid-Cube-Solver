import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'domain/puzzle.dart';
import 'model_view.dart';
import 'premium.dart';
import 'ios_lifetime.dart';

const premiumPalettes = <String, List<Color>>{
  'Ocean': [
    Color(0xffff6b6b),
    Color(0xffffc84c),
    Color(0xff3977f4),
    Color(0xff16bfa5),
  ],
  'Sorbet': [
    Color(0xffee6489),
    Color(0xffffcb72),
    Color(0xff8d7af0),
    Color(0xff71cb99),
  ],
  'Arcade': [
    Color(0xffff5481),
    Color(0xffffd94b),
    Color(0xff35a1f4),
    Color(0xff39c474),
  ],
};

class WelcomeFlow extends StatefulWidget {
  const WelcomeFlow({
    super.key,
    required this.puzzle,
    required this.premium,
    required this.onDone,
    this.offerOnly = false,
    this.showOffer = true,
    this.beforeOffer,
    this.reduceMotion = false,
  });

  final Puzzle puzzle;
  final Premium premium;
  final VoidCallback onDone;
  final bool offerOnly;
  final bool showOffer;
  final Future<bool> Function()? beforeOffer;
  final bool reduceMotion;

  @override
  State<WelcomeFlow> createState() => _WelcomeFlowState();
}

class _WelcomeFlowState extends State<WelcomeFlow>
    with TickerProviderStateMixin {
  late int page;
  late final PageController pages;
  late final AnimationController motion;
  late final AnimationController entrance;
  Timer? closeTimer;
  bool closeVisible = false;
  bool openingOffer = false;
  int get pageCount => widget.showOffer ? 3 : 2;

  void changePage(int index) {
    closeTimer?.cancel();
    setState(() {
      page = index;
      closeVisible = false;
    });
    if (reduce) {
      entrance.value = 1;
    } else {
      entrance.forward(from: 0);
    }
    if (index == 2) {
      if (!reduce) {
        motion.value = 0;
        motion.repeat();
      }
      closeTimer = Timer(const Duration(seconds: 10), () {
        if (mounted && page == 2) setState(() => closeVisible = true);
      });
    }
  }

  static const _ink = Color(0xff102952);
  static const _blue = Color(0xff1649ba);
  static const _midnight = Color(0xff080f25);
  static const _gold = Color(0xffffda82);
  static const _softWhite = Color(0xffc2d1ee);
  static const _playMoves = [
    Move(0),
    Move(2, inverse: true),
    Move(1, tip: true),
  ];
  static const _solvingMove = Move(0);
  late final List<int> _almostSolved = widget.puzzle.apply(
    widget.puzzle.solved,
    _solvingMove.undo,
  );
  late final List<int> _scrambled = widget.puzzle.applyAll(
    widget.puzzle.solved,
    const [Move(3), Move(1, inverse: true), Move(0), Move(2)],
  );
  late final List<List<int>> _solveFrames = _frames(_almostSolved, const [
    _solvingMove,
    Move(0, inverse: true),
  ]);
  late final List<Move> _playLoop = [
    ..._playMoves,
    ..._playMoves.reversed.map((move) => move.undo),
  ];
  late final List<List<int>> _playFrames = _frames(_scrambled, _playLoop);

  List<List<int>> _frames(List<int> start, List<Move> moves) {
    final frames = [start];
    for (final move in moves) {
      frames.add(widget.puzzle.apply(frames.last, move));
    }
    return frames;
  }

  @override
  void initState() {
    super.initState();
    page = widget.offerOnly ? 2 : 0;
    closeVisible = widget.offerOnly && widget.premium.apple == null;
    pages = PageController();
    motion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );
    entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
  }

  bool get reduce =>
      widget.reduceMotion || MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduce) {
      motion.stop();
      motion.value = 0;
      entrance.value = 1;
    } else if (!motion.isAnimating) {
      motion.repeat();
      entrance.forward();
    }
  }

  @override
  void dispose() {
    closeTimer?.cancel();
    motion.dispose();
    entrance.dispose();
    pages.dispose();
    super.dispose();
  }

  Future<void> next() async {
    if (openingOffer || page >= 2) return;
    if (page == pageCount - 1) {
      widget.onDone();
      return;
    }
    final nextPage = page + 1;
    final beforeOffer = nextPage == 2 ? widget.beforeOffer : null;
    setState(() => openingOffer = true);
    try {
      if (beforeOffer != null) await beforeOffer();
      if (!mounted || !pages.hasClients || page + 1 != nextPage) return;
      if (reduce) {
        pages.jumpToPage(nextPage);
      } else {
        await pages.animateToPage(
          nextPage,
          duration: const Duration(milliseconds: 360),
          curve: Curves.easeInOutCubic,
        );
      }
    } finally {
      if (mounted) setState(() => openingOffer = false);
    }
  }

  Widget reveal(int index, Widget child, {double start = 0}) {
    if (reduce || index != page) return child;
    return AnimatedBuilder(
      animation: entrance,
      child: child,
      builder: (context, child) {
        final value = Interval(
          start,
          1,
          curve: Curves.easeOutCubic,
        ).transform(entrance.value);
        return Opacity(
          opacity: .45 + .55 * value,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - value)),
            child: child,
          ),
        );
      },
    );
  }

  Widget stage(int index, double height) {
    final captions = ['GUIDED SOLVE', 'VIRTUAL PUZZLE', 'LIFETIME EDITION'];
    final icons = [
      Icons.route_rounded,
      Icons.sports_esports_rounded,
      Icons.auto_awesome_rounded,
    ];
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(36),
        boxShadow: const [
          BoxShadow(
            color: Color(0x192045a0),
            blurRadius: 30,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(36),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: const Color(0xffd9eaff)),
            AnimatedBuilder(
              animation: motion,
              child: Image.asset(
                'assets/onboarding/scene_${index + 1}.webp',
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
              builder: (context, child) => Transform.scale(
                scale: reduce ? 1 : 1.035 + .02 * sin(2 * pi * motion.value),
                child: child,
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x32ffffff),
                    Color(0x00ffffff),
                    Color(0x44ffffff),
                  ],
                ),
              ),
            ),
            RepaintBoundary(
              child: AnimatedBuilder(
                animation: motion,
                builder: (context, _) {
                  final time = motion.value;
                  final solve = index == 0;
                  final moves = solve
                      ? const [_solvingMove, Move(0, inverse: true)]
                      : _playLoop;
                  final position = time * moves.length;
                  final step = min(position.floor(), moves.length - 1);
                  final phase = position - step;
                  final frames = solve ? _solveFrames : _playFrames;
                  final moving = index != 2 && !reduce;
                  final turn = ((phase - .12) / (solve ? .38 : .70))
                      .clamp(0.0, 1.0)
                      .toDouble();
                  final angle = -0.68 + (reduce ? 0 : .25 * sin(2 * pi * time));
                  return Transform.translate(
                    offset: Offset(0, reduce ? 0 : -5 * sin(2 * pi * time)),
                    child: CustomPaint(
                      painter: PyramidPainter(
                        widget.puzzle,
                        frames[step],
                        angle,
                        index == 1 ? .23 : .16,
                        1.02,
                        moving ? moves[step] : null,
                        moving ? turn : 0,
                        false,
                        stickerColors,
                        const {},
                        (_) {},
                        showAxisLabels: false,
                      ),
                    ),
                  );
                },
              ),
            ),
            Positioned(
              top: 15,
              left: 15,
              child: pill(
                captions[index],
                icons[index],
                const Color(0xeaffffff),
              ),
            ),
            if (index == 0 && !reduce)
              Positioned(
                right: 15,
                bottom: 15,
                child: AnimatedBuilder(
                  animation: motion,
                  builder: (context, _) {
                    final solved = motion.value >= .25 && motion.value < .56;
                    return AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: solved
                          ? KeyedSubtree(
                              key: const ValueKey('matched'),
                              child: pill(
                                'Solved',
                                Icons.check_circle_rounded,
                                const Color(0xffe7fff2),
                                tint: const Color(0xff167048),
                              ),
                            )
                          : const SizedBox.shrink(),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget pill(
    String text,
    IconData icon,
    Color background, {
    Color tint = _ink,
  }) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(30),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: tint),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              color: tint,
              fontWeight: FontWeight.w800,
              fontSize: 11,
              letterSpacing: .45,
            ),
          ),
        ],
      ),
    ),
  );

  static const _premiumSolution = [
    Move(0),
    Move(2, inverse: true),
    Move(0, tip: true),
  ];

  late final List<List<int>> _premiumFrames = _frames(
    widget.puzzle.applyAll(
      widget.puzzle.solved,
      _premiumSolution.reversed.map((move) => move.undo),
    ),
    _premiumSolution,
  );

  Widget premiumContent() => LayoutBuilder(
    builder: (context, constraints) {
      final height =
          (constraints.maxHeight * (widget.premium.apple != null ? .35 : .47))
              .clamp(135.0, 285.0)
              .toDouble();
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 400,
              minHeight: max(0.0, constraints.maxHeight - 28),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                reveal(
                  2,
                  const Text(
                    'Lifetime Premium',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 36,
                      height: 1.05,
                      letterSpacing: -1.2,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: height,
                  width: double.infinity,
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: motion,
                      builder: (context, _) {
                        final t = motion.value;
                        final position =
                            ((t - .10) / .57).clamp(0.0, 1.0).toDouble() *
                            _premiumSolution.length;
                        final step = position.floor();
                        final turning =
                            !reduce &&
                            t >= .10 &&
                            step < _premiumSolution.length;
                        final alpha = reduce
                            ? 1.0
                            : min(
                                t / .08,
                                (1 - t) / .08,
                              ).clamp(0.0, 1.0).toDouble();
                        return Opacity(
                          opacity: alpha,
                          child: CustomPaint(
                            painter: PyramidPainter(
                              widget.puzzle,
                              reduce
                                  ? widget.puzzle.solved
                                  : _premiumFrames[step],
                              -.62,
                              .22,
                              1.06,
                              turning ? _premiumSolution[step] : null,
                              turning ? position - step : 0,
                              false,
                              stickerColors,
                              const {},
                              (_) {},
                              showAxisLabels: false,
                              showShadow: false,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                reveal(
                  2,
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: widget.premium.apple == null ? 280 : 338,
                    ),
                    child: widget.premium.apple == null
                        ? offer()
                        : LifetimeOffer(store: widget.premium.apple!),
                  ),
                  start: .15,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget content(int index) => LayoutBuilder(
    builder: (context, constraints) {
      const titles = ['Get your pyramid solved.', 'Play right on your phone.'];
      const descriptions = [
        'Enter your Pyraminx colors and follow a 3D solution, one turn at a time.',
        'Scramble and turn a virtual Pyraminx whenever you feel like playing.',
      ];
      final height = (constraints.maxHeight * .62)
          .clamp(175.0, 360.0)
          .toDouble();
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                reveal(index, stage(index, height)),
                const SizedBox(height: 24),
                reveal(
                  index,
                  Column(
                    children: [
                      Text(
                        titles[index],
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 34,
                          height: 1.03,
                          letterSpacing: -1.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        descriptions[index],
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xff476284),
                          fontSize: 15,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                  start: .15,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget primary(String label, IconData icon, VoidCallback? onPressed) =>
      FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 22),
        label: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: _blue,
          disabledBackgroundColor: const Color(0xffe1eafd),
          disabledForegroundColor: const Color(0xff475c82),
          minimumSize: const Size(double.infinity, 58),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
        ),
      );

  Widget offer() => ListenableBuilder(
    listenable: widget.premium,
    builder: (context, _) {
      final premium = widget.premium;
      final price = premium.product?.price;
      final notice = premium.notice;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (premium.owned)
            const Text(
              'Premium active',
              textAlign: TextAlign.center,
              style: TextStyle(color: _gold, fontWeight: FontWeight.w800),
            )
          else ...[
            Text(
              price ?? '\$5 USD',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w900,
                height: 1.05,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              price == null
                  ? 'Planned US price · One-time purchase'
                  : 'One-time purchase',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _softWhite, fontSize: 13),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: premium.canBuy ? premium.buy : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 54),
                  backgroundColor: _gold,
                  foregroundColor: _midnight,
                  disabledBackgroundColor: const Color(0xff293a56),
                  disabledForegroundColor: _softWhite,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(19),
                  ),
                ),
                child: Text(
                  premium.busy
                      ? 'Waiting for the store…'
                      : 'Buy Lifetime Premium',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
          if (notice != null || (!premium.owned && price == null)) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                notice ??
                    (premium.loading
                        ? 'Checking store price…'
                        : 'Purchase unavailable right now.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: _softWhite, fontSize: 12),
              ),
            ),
          ],
        ],
      );
    },
  );

  Widget indicator() => Semantics(
    label: 'Page ${page + 1} of $pageCount',
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (int i = 0; i < pageCount; i++)
          AnimatedContainer(
            duration: reduce
                ? Duration.zero
                : const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == page ? 31 : 8,
            height: 7,
            decoration: BoxDecoration(
              color: page == 2
                  ? (i == page ? _gold : const Color(0xff526483))
                  : (i == page ? _blue : const Color(0xffcbdaf4)),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AnimatedContainer(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 330),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: page == 2
              ? const [Color(0xff17284c), _midnight]
              : [
                  const [Color(0xffeaf4ff), Color(0xffeff0ff)][page],
                  Colors.white,
                ],
          stops: const [0, .78],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            if (page != 2 || widget.premium.apple == null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        child: !widget.offerOnly && page > 0 && !openingOffer
                            ? IconButton(
                                tooltip: 'Previous page',
                                onPressed: () {
                                  if (reduce) {
                                    pages.jumpToPage(page - 1);
                                  } else {
                                    pages.previousPage(
                                      duration: const Duration(
                                        milliseconds: 330,
                                      ),
                                      curve: Curves.easeOutCubic,
                                    );
                                  }
                                },
                                icon: Icon(
                                  Icons.arrow_back_rounded,
                                  color: page == 2 ? Colors.white : _ink,
                                ),
                              )
                            : null,
                      ),
                      Expanded(
                        child: Center(
                          child: widget.offerOnly ? null : indicator(),
                        ),
                      ),
                      SizedBox(
                        width: 48,
                        child: AnimatedSwitcher(
                          duration: reduce
                              ? Duration.zero
                              : const Duration(milliseconds: 240),
                          child: page == 2 && closeVisible
                              ? IconButton.filledTonal(
                                  tooltip: 'Close Premium offer',
                                  style: IconButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    backgroundColor: const Color(0xff263956),
                                  ),
                                  onPressed: widget.onDone,
                                  icon: const Icon(Icons.close_rounded),
                                )
                              : const SizedBox(width: 48, height: 48),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: widget.offerOnly
                  ? premiumContent()
                  : PageView.builder(
                      controller: pages,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: pageCount,
                      onPageChanged: changePage,
                      itemBuilder: (context, index) =>
                          index == 2 ? premiumContent() : content(index),
                    ),
            ),
            if (page != 2)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 6, 22, 14),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (page == 1 && widget.beforeOffer != null) ...[
                        Text(
                          openingOffer
                              ? 'Opening Premium…'
                              : 'A short ad may play before the offer.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xff476284),
                          ),
                        ),
                        const SizedBox(height: 7),
                      ],
                      primary(
                        page == 0 ? 'Continue' : 'See Lifetime Premium',
                        Icons.arrow_forward_rounded,
                        openingOffer ? null : next,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
