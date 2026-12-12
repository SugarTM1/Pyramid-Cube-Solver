import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'domain/puzzle.dart';

const stickerColors = [
  Color(0xffef534f),
  Color(0xffffd54b),
  Color(0xff4289ed),
  Color(0xff27af77),
];
const colorNames = ['Red', 'Yellow', 'Blue', 'Green'];

// Reserve the first part of guided playback for the view to orbit.
const practiceOrbitFraction = .34;

class V3 {
  final double x, y, z;
  const V3(this.x, this.y, this.z);
  factory V3.from(List p) => V3(
    (p[0] as num).toDouble(),
    (p[1] as num).toDouble(),
    (p[2] as num).toDouble(),
  );
  V3 operator +(V3 b) => V3(x + b.x, y + b.y, z + b.z);
  V3 operator -(V3 b) => V3(x - b.x, y - b.y, z - b.z);
  V3 operator *(double s) => V3(x * s, y * s, z * s);
  double dot(V3 b) => x * b.x + y * b.y + z * b.z;
  V3 cross(V3 b) => V3(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x);
  V3 rotate(V3 a, double t) =>
      this * cos(t) + a.cross(this) * sin(t) + a * (a.dot(this) * (1 - cos(t)));
}

class ModelView extends StatefulWidget {
  final Puzzle puzzle;
  final List<int> state;
  final Move? move;
  final double progress;
  final bool labels;
  final int? face;
  final List<Color> colors;
  final List<String> names;
  final Set<int> flagged;
  final ValueChanged<int>? onSticker;
  final Move? selectedPart;
  final bool showViewButtons;
  final bool followTurn;
  final bool reduceMotion;
  final Map<CustomSemanticsAction, VoidCallback>? partActions;
  const ModelView({
    super.key,
    required this.puzzle,
    required this.state,
    this.move,
    this.progress = 0,
    this.labels = false,
    this.face,
    this.onSticker,
    this.selectedPart,
    this.showViewButtons = true,
    this.followTurn = false,
    this.reduceMotion = false,
    this.partActions,
    this.colors = stickerColors,
    this.names = colorNames,
    this.flagged = const {},
  });
  @override
  State<ModelView> createState() => _ModelViewState();
}

class _ModelViewState extends State<ModelView> {
  @override
  void initState() {
    super.initState();
    focus();
  }

  double yaw = -0.85, pitch = 0.18, zoom = 1;
  Offset? last;
  double orbitStartYaw = 0, orbitStartPitch = 0;
  double orbitYawDelta = 0, orbitTargetPitch = 0;
  bool get trackingTurn => widget.followTurn && widget.move != null;
  List<(Path, int)> hits = [];
  @override
  void didUpdateWidget(ModelView old) {
    super.didUpdateWidget(old);
    if (old.face != widget.face) focus();
    final move = widget.move;
    if (!trackingTurn || move == null) return;
    if (!old.followTurn || old.move != move) {
      final axis = V3.from(widget.puzzle.geometry['vertices'][move.axis]);
      orbitStartYaw = yaw;
      orbitStartPitch = pitch;
      // Keep an oblique view so both the turning piece and the fixed body
      // remain visible. Preserve the current bearing for the upper vertex.
      final targetYaw = move.axis == 0 ? yaw : -atan2(axis.x, axis.z) + .45;
      orbitYawDelta = atan2(sin(targetYaw - yaw), cos(targetYaw - yaw));
      orbitTargetPitch = move.axis == 0 ? .80 : .25;
    }
    final orbitProgress = widget.reduceMotion
        ? 1.0
        : (widget.progress / practiceOrbitFraction).clamp(0.0, 1.0).toDouble();
    final eased = Curves.easeInOutCubic.transform(orbitProgress);
    yaw = orbitStartYaw + orbitYawDelta * eased;
    pitch = orbitStartPitch + (orbitTargetPitch - orbitStartPitch) * eased;
  }

  double get turnProgress => trackingTurn && !widget.reduceMotion
      ? ((widget.progress - practiceOrbitFraction) /
                (1 - practiceOrbitFraction))
            .clamp(0.0, 1.0)
            .toDouble()
      : widget.progress;

  void focus() {
    if (widget.face == null) {
      yaw = -0.85;
      pitch = 0.18;
      return;
    }
    final n = V3.from(widget.puzzle.geometry['vertices'][widget.face!]) * (-1);
    yaw = -atan2(n.x, n.z);
    pitch = atan2(n.y, sqrt(n.x * n.x + n.z * n.z));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => Stack(
      children: [
        Positioned.fill(
          child: Semantics(
            label:
                'Interactive solid Pyraminx. Drag to orbit, pinch to zoom. U top, L left, R right, B back.',
            customSemanticsActions: widget.partActions,
            child: GestureDetector(
              onScaleStart: (d) {
                last = d.localFocalPoint;
              },
              onScaleUpdate: (d) {
                if (trackingTurn) return;
                setState(() {
                  if (d.pointerCount > 1) {
                    zoom = d.scale.clamp(.7, 1.5);
                  } else {
                    final delta =
                        d.localFocalPoint - (last ?? d.localFocalPoint);
                    yaw += delta.dx * .009;
                    pitch = (pitch + delta.dy * .009).clamp(-1.3, 1.3);
                  }
                  last = d.localFocalPoint;
                });
              },
              onTapUp: (d) {
                for (final h in hits.reversed) {
                  if (h.$1.contains(d.localPosition)) {
                    widget.onSticker?.call(h.$2);
                    break;
                  }
                }
              },
              child: CustomPaint(
                painter: PyramidPainter(
                  widget.puzzle,
                  widget.state,
                  yaw,
                  pitch,
                  zoom,
                  widget.move,
                  turnProgress,
                  widget.labels,
                  widget.colors,
                  widget.flagged,
                  (v) => hits = v,
                  names: widget.names,
                  selectedPart: widget.selectedPart,
                ),
              ),
            ),
          ),
        ),
        if (widget.showViewButtons)
          Positioned(
            right: 8,
            top: 8,
            child: IconButton.filledTonal(
              tooltip: 'Reset view',
              onPressed: () => setState(() {
                focus();
                zoom = 1;
              }),
              icon: const Icon(Icons.center_focus_strong_rounded, size: 20),
            ),
          ),
        if (widget.showViewButtons)
          Positioned(
            right: 4,
            bottom: 0,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Orbit left',
                  onPressed: () => setState(() => yaw -= .4),
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  tooltip: 'Orbit right',
                  onPressed: () => setState(() => yaw += .4),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
        const Positioned(
          left: 12,
          bottom: 10,
          child: IgnorePointer(
            child: Text(
              'DRAG TO ROTATE',
              style: TextStyle(
                fontSize: 10,
                letterSpacing: 1.1,
                color: Color(0xff657895),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Poly {
  final List<V3> p;
  final Color color;
  final int id;
  final bool sticker;
  _Poly(this.p, this.color, this.id, {this.sticker = false});
  double get depth => p.fold(0.0, (s, v) => s + v.z) / p.length;
}

class PyramidPainter extends CustomPainter {
  final Puzzle puzzle;
  final List<int> state;
  final double yaw, pitch, zoom, progress;
  final Move? move;
  final bool labels;
  final List<Color> colors;
  final List<String> names;
  final Set<int> flagged;
  final void Function(List<(Path, int)>) saveHits;
  final Move? selectedPart;
  final bool showAxisLabels;
  final bool showShadow;
  PyramidPainter(
    this.puzzle,
    this.state,
    this.yaw,
    this.pitch,
    this.zoom,
    this.move,
    this.progress,
    this.labels,
    this.colors,
    this.flagged,
    this.saveHits, {
    this.names = colorNames,
    this.selectedPart,
    this.showAxisLabels = true,
    this.showShadow = true,
  });
  V3 camera(V3 p) =>
      p.rotate(const V3(0, 1, 0), yaw).rotate(const V3(1, 0, 0), pitch);
  @override
  void paint(Canvas canvas, Size size) {
    final scale = min(size.width * .40, size.height * .43) * zoom;
    Offset project(V3 p) {
      final perspective = 3.8 / (3.8 - p.z);
      return Offset(
        size.width / 2 + p.x * scale * perspective,
        size.height * .49 - p.y * scale * perspective,
      );
    }

    if (showShadow) {
      final shadow = Rect.fromCenter(
        center: Offset(size.width / 2, size.height * .85),
        width: scale * 1.5,
        height: scale * .2,
      );
      canvas.drawOval(
        shadow,
        Paint()
          ..color = const Color(0x18234c85)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
      );
    }
    final polys = <_Poly>[];
    final cells = puzzle.geometry['cells'] as List;
    final axis = move == null
        ? const V3(0, 1, 0)
        : V3.from(puzzle.geometry['vertices'][move!.axis]);
    final angle = move == null
        ? 0.0
        : (move!.inverse ? 1 : -1) *
              2 *
              pi /
              3 *
              Curves.easeInOutCubic.transform(progress);
    for (int i = 0; i < 36; i++) {
      final cell = cells[i];
      final active =
          move != null && cell['bary'][move!.axis] >= (move!.tip ? 7 : 4);
      final original = (cell['points'] as List).map((p) => V3.from(p)).toList();
      V3 transform(V3 v) => camera(active ? v.rotate(axis, angle) : v);
      final center = original.reduce((a, b) => a + b) * (1 / 3);
      final n = V3.from(puzzle.geometry['vertices'][cell['face']]) * (-1);
      final normal = camera(active ? n.rotate(axis, angle) : n);
      if (normal.dot(const V3(0, 0, 3.8) - transform(center)) <= 0) continue;
      final outer = original.map(transform).toList();
      polys.add(_Poly(outer, const Color(0xff182331), i));
      final inset = original
          .map((v) => transform(center + (v - center) * .91 + n * .002))
          .toList();
      var color = state[i] < 0 ? const Color(0xffcdd7e5) : colors[state[i]];
      final light =
          (.82 +
                  camera(
                        active ? n.rotate(axis, angle) : n,
                      ).dot(const V3(-.3, .5, .8)) *
                      .18)
              .clamp(.62, 1.0);
      color = Color.fromRGBO(
        (color.r * 255 * light).round(),
        (color.g * 255 * light).round(),
        (color.b * 255 * light).round(),
        1,
      );
      if (active && progress < .15) {
        color = Color.lerp(color, Colors.white, .3)!;
      }
      polys.add(_Poly(inset, color, i, sticker: true));
    }
    // Dark cut surfaces are actual planes of the rotating sub-tetrahedron.
    if (move != null) {
      final vs = (puzzle.geometry['vertices'] as List)
          .map<V3>((v) => V3.from(v))
          .toList();
      final cut = move!.tip ? 2 / 3 : 1 / 3;
      final cap = [
        for (int j = 0; j < 4; j++)
          if (j != move!.axis) vs[move!.axis] * cut + vs[j] * (1 - cut),
      ];
      polys.add(_Poly(cap.map(camera).toList(), const Color(0xff172231), -1));
      polys.add(
        _Poly(
          cap.map((p) => camera(p.rotate(axis, angle))).toList(),
          const Color(0xff223040),
          -1,
        ),
      );
    }
    polys.sort((a, b) => a.depth.compareTo(b.depth));
    final hits = <(Path, int)>[];
    for (final poly in polys) {
      final pts = poly.p.map(project).toList();
      final path = Path()..addPolygon(pts, true);
      canvas.drawPath(
        path,
        Paint()
          ..color = poly.color
          ..style = PaintingStyle.fill
          ..isAntiAlias = true,
      );
      if (poly.sticker) {
        if (flagged.contains(poly.id)) {
          canvas.drawPath(
            path,
            Paint()
              ..color = const Color(0xfff27d25)
              ..strokeWidth = 3
              ..style = PaintingStyle.stroke,
          );
        }
        final part = selectedPart;
        if (move == null &&
            part != null &&
            cells[poly.id]['bary'][part.axis] >= (part.tip ? 7 : 4)) {
          canvas.drawPath(
            path,
            Paint()
              ..color = Colors.white
              ..strokeWidth = 2.2
              ..style = PaintingStyle.stroke,
          );
        }
        hits.add((path, poly.id));
        if (labels) {
          final label = state[poly.id] < 0
              ? '?'
              : names[state[poly.id]].characters.first;
          final lightSticker =
              ThemeData.estimateBrightnessForColor(poly.color) == Brightness.light;
          final text = TextPainter(
            text: TextSpan(
              text: label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: lightSticker ? const Color(0xff182331) : Colors.white,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          final p = pts.reduce((a, b) => a + b) / 3;
          text.paint(canvas, p - Offset(text.width / 2, text.height / 2));
        }
      }
    }
    // The body axis names remain bound to the puzzle while orbiting.
    final vertices = puzzle.geometry['vertices'] as List;
    for (int a = 0; showAxisLabels && a < 4; a++) {
      final p = project(camera(V3.from(vertices[a]) * 1.10));
      final text = TextPainter(
        text: TextSpan(
          text: 'ULRB'[a],
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: Color(0xff385174),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, p - Offset(text.width / 2, text.height / 2));
    }
    saveHits(hits);
  }

  @override
  bool shouldRepaint(covariant PyramidPainter old) => true;
}
