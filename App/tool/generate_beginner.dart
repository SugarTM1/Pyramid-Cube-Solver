import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:pyramid_cube_solver/domain/puzzle.dart';

void main() {
  final p = Puzzle(jsonDecode(File('assets/geometry.json').readAsStringSync()));
  final macros = [
    for (int a = 0; a < 4; a++)
      for (int b = 0; b < 4; b++)
        if (a != b)
          [Move(a), Move(b), Move(a, inverse: true), Move(b, inverse: true)],
  ];
  final transitions = Uint16List(11520 * 12);
  for (int e = 0; e < 11520; e++) {
    for (int m = 0; m < 12; m++) {
      final s = p.applyAll(p.stateFor(e, 0), macros[m]);
      if (p.axisIndex(s) != 0) throw StateError('Macro changed axes');
      transitions[e * 12 + m] = p.edgeIndex(s);
    }
  }
  Uint8List bfs(bool base) {
    final d = Uint8List(11520)..fillRange(0, 11520, 255);
    final q = Uint16List(11520);
    int head = 0, tail = 0;
    for (int e = 0; e < 11520; e++) {
      final s = p.stateFor(e, 0);
      if (base
          ? [
              3,
              4,
              5,
            ].every((edge) => p.edges[edge].every((i) => s[i] == p.solved[i]))
          : e == 0) {
        d[e] = 0;
        q[tail++] = e;
      }
    }
    while (head < tail) {
      final e = q[head++];
      for (int m = 0; m < 12; m++) {
        final n = transitions[e * 12 + m];
        if (d[n] == 255) {
          d[n] = d[e] + 1;
          q[tail++] = n;
        }
      }
    }
    if (tail != 11520) {
      throw StateError('Incomplete beginner move group: $tail');
    }
    for (int e = 0; e < 11520; e++) {
      bool downhill = d[e] == 0;
      for (int m = 0; m < 12; m++) {
        final n = transitions[e * 12 + m];
        if ((d[e] - d[n]).abs() > 1) throw StateError('Bad distance');
        if (d[n] == d[e] - 1) downhill = true;
      }
      if (!downhill) throw StateError('Missing route');
    }
    return d;
  }

  final base = bfs(true), finish = bfs(false);
  final bytes = Uint8List.fromList([...base, ...finish]);
  File('assets/beginner.bin').writeAsBytesSync(bytes);
  final report = {
    'version': 1,
    'edgeStates': 11520,
    'macros': 12,
    'baseGoals': base.where((d) => d == 0).length,
    'maximumBaseMacros': base.reduce((a, b) => a > b ? a : b),
    'maximumFinishMacros': finish.reduce((a, b) => a > b ? a : b),
    'bytes': bytes.length,
    'sha256': sha256.convert(bytes).toString(),
    'method':
        'Match tips to axes; align axes; solve the three base edges using 4-turn commutators; finish all edges using commutators. Each macro restores all axes and matched tips. Full edge group and all descending routes verified.',
  };
  File(
    '../Data/BEGINNER_TABLE.json',
  ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
  stdout.writeln(jsonEncode(report));
}
