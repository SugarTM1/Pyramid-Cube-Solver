import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:pyramid_cube_solver/domain/puzzle.dart';

void main() {
  final watch = Stopwatch()..start();
  final p = Puzzle(jsonDecode(File('assets/geometry.json').readAsStringSync()));
  final moves = [
    for (int a = 0; a < 4; a++)
      for (final inv in [false, true]) Move(a, inverse: inv),
  ];
  final et = Uint16List(11520 * 8), at = Uint8List(81 * 8);
  for (int e = 0; e < 11520; e++) {
    final s = p.stateFor(e, 0);
    for (int m = 0; m < 8; m++) {
      et[e * 8 + m] = p.edgeIndex(p.apply(s, moves[m]));
    }
  }
  for (int a = 0; a < 81; a++) {
    final s = p.stateFor(0, a);
    for (int m = 0; m < 8; m++) {
      at[a * 8 + m] = p.axisIndex(p.apply(s, moves[m]));
    }
  }
  final d = Uint8List(933120)..fillRange(0, 933120, 255),
      queue = Uint32List(933120);
  d[0] = 0;
  queue[0] = 0;
  int head = 0, tail = 1;
  while (head < tail) {
    final s = queue[head++], e = s ~/ 81, a = s % 81;
    for (int m = 0; m < 8; m++) {
      final n = et[e * 8 + m] * 81 + at[a * 8 + m];
      if (d[n] == 255) {
        d[n] = d[s] + 1;
        queue[tail++] = n;
      }
    }
  }
  if (tail != 933120) throw StateError('Only $tail legal states reached');
  final histogram = List<int>.filled(12, 0);
  for (int s = 0; s < 933120; s++) {
    final depth = d[s];
    if (depth > 11) throw StateError('Bad distance');
    histogram[depth]++;
    bool downhill = s == 0;
    for (int m = 0; m < 8; m++) {
      final n = et[(s ~/ 81) * 8 + m] * 81 + at[(s % 81) * 8 + m];
      if ((d[n] - depth).abs() > 1) throw StateError('Invalid distance');
      if (d[n] == depth - 1) downhill = true;
    }
    if (!downhill) throw StateError('No solution');
  }
  const expected = [
    1,
    8,
    48,
    288,
    1728,
    9896,
    51808,
    220111,
    480467,
    166276,
    2457,
    32,
  ];
  if (histogram.join(',') != expected.join(',')) {
    throw StateError('Independent published histogram mismatch: $histogram');
  }
  File('assets/distances.bin').writeAsBytesSync(d);
  final report = {
    'generatorVersion': 1,
    'states': tail,
    'bytes': d.length,
    'maximum': 11,
    'histogram': histogram,
    'sha256': sha256.convert(d).toString(),
    'generationMilliseconds': watch.elapsedMilliseconds,
    'metric':
        '120-degree body turns, either direction costs 1; tips solved separately',
    'exhaustiveChecks':
        'Every transition is Lipschitz; every nonzero state has a distance-decreasing move; published histogram matched.',
  };
  File(
    '../Data/SOLVER_TABLE.json',
  ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
  stdout.writeln(jsonEncode(report));
}
