import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

class Move {
  final int axis;
  final bool tip, inverse;
  const Move(this.axis, {this.tip = false, this.inverse = false});
  Move get undo => Move(axis, tip: tip, inverse: !inverse);
  String get notation =>
      '${(tip ? 'ulrb' : 'ULRB')[axis]}${inverse ? "'" : ''}';
  Map<String, dynamic> toJson() => {'a': axis, 't': tip, 'i': inverse};
  factory Move.fromJson(Map<String, dynamic> j) {
    if (j['a'] is! int ||
        j['a'] < 0 ||
        j['a'] > 3 ||
        j['t'] is! bool ||
        j['i'] is! bool) {
      throw const FormatException('Invalid move');
    }
    return Move(j['a'], tip: j['t'], inverse: j['i']);
  }
}

class Puzzle {
  final Map<String, dynamic> geometry;
  late final List<List<int>> perms, edges, axes, tips;
  late final List<int> solved;
  final List<List<int>> permutations = [];
  final Map<String, int> permutationIds = {};
  final List<List<List<int>>> axialColors = [];
  Puzzle(this.geometry) {
    List<List<int>> rows(String k) =>
        (geometry[k] as List).map((r) => List<int>.from(r)).toList();
    perms = rows('perms');
    edges = rows('edges');
    axes = rows('axes');
    tips = rows('tips');
    solved = (geometry['cells'] as List).map((c) => c['face'] as int).toList();
    void enumerate(List<int> p) {
      if (p.length == 6) {
        int inversions = 0;
        for (int i = 0; i < 6; i++) {
          for (int j = i + 1; j < 6; j++) {
            if (p[i] > p[j]) inversions++;
          }
        }
        if (inversions.isEven) {
          permutationIds[p.join(',')] = permutations.length;
          permutations.add(p);
        }
        return;
      }
      for (int i = 0; i < 6; i++) {
        if (!p.contains(i)) enumerate([...p, i]);
      }
    }

    enumerate([]);
    for (int a = 0; a < 4; a++) {
      var s = List<int>.from(solved);
      final colors = <List<int>>[];
      for (int o = 0; o < 3; o++) {
        colors.add(axes[a].map((i) => s[i]).toList());
        s = apply(s, Move(a));
      }
      axialColors.add(colors);
    }
  }
  List<int> apply(List<int> s, Move m) {
    var out = List<int>.from(s);
    final p = perms[m.axis + (m.tip ? 4 : 0)];
    for (int n = 0; n < (m.inverse ? 2 : 1); n++) {
      final next = List<int>.from(out);
      for (int i = 0; i < 36; i++) {
        next[p[i]] = out[i];
      }
      out = next;
    }
    return out;
  }

  List<int> applyAll(List<int> s, Iterable<Move> moves) =>
      moves.fold(List<int>.from(s), apply);
  bool isSolved(List<int> s) {
    if (validate(s) != null) return false;
    final normalized = canonical(s);
    return List.generate(36, (i) => normalized[i] == solved[i]).every((b) => b);
  }

  // Color names are labels, not a fixed physical handedness. Missing axial
  // colors identify any of the 24 face schemes without editing the input.
  // Piece orientation and parity are checked after this normalization.
  List<int> canonical(List<int> s) {
    final map = List<int>.filled(4, -1);
    for (int a = 0; a < 4; a++) {
      final present = axes[a].map((i) => s[i]).toSet();
      if (present.length != 3) {
        throw FormatException(
          'Axis ${'ULRB'[a]} repeats a color. Check its three stickers.',
        );
      }
      final missing = List.generate(
        4,
        (i) => i,
      ).where((c) => !present.contains(c)).single;
      if (map[missing] != -1) {
        throw const FormatException(
          'Axial pieces duplicate a color combination. Check the four axial pieces.',
        );
      }
      map[missing] = a;
    }
    return s.map((c) => map[c]).toList();
  }

  int edgeIndex(List<int> s) {
    final ep = <int>[];
    int bits = 0, parity = 0;
    for (int pos = 0; pos < 6; pos++) {
      final pair = edges[pos].map((i) => s[i]).toList();
      int found = -1, flip = 0;
      for (int piece = 0; piece < 6; piece++) {
        final p = edges[piece].map((i) => solved[i]).toList();
        if (pair[0] == p[0] && pair[1] == p[1]) {
          found = piece;
          break;
        }
        if (pair[0] == p[1] && pair[1] == p[0]) {
          found = piece;
          flip = 1;
          break;
        }
      }
      if (found < 0) {
        throw const FormatException(
          'An edge has an impossible color pair. Check its two stickers.',
        );
      }
      if (ep.contains(found)) {
        throw const FormatException(
          'An edge is duplicated. Check both copies of that color pair.',
        );
      }
      ep.add(found);
      parity ^= flip;
      if (pos < 5) bits |= flip << pos;
    }
    if (parity != 0) {
      throw const FormatException(
        'One edge is flipped illegally. Check the entered colors; do not force the puzzle.',
      );
    }
    final p = permutationIds[ep.join(',')];
    if (p == null) {
      throw const FormatException(
        'The edge permutation is odd. Check colors or a physically reassembled piece.',
      );
    }
    return p * 32 + bits;
  }

  int axisIndex(List<int> s) {
    int index = 0, mult = 1;
    for (int a = 0; a < 4; a++) {
      final c = axes[a].map((i) => s[i]).join(',');
      final o = axialColors[a].indexWhere((x) => x.join(',') == c);
      if (o < 0) {
        throw FormatException(
          'Axis ${'ULRB'[a]} has an incompatible color scheme or mirrored sticker order.',
        );
      }
      index += o * mult;
      mult *= 3;
    }
    return index;
  }

  int index(List<int> s) => edgeIndex(s) * 81 + axisIndex(s);
  List<int> rotateFace(int face, List<int> values) {
    if (values.length != 9) {
      throw const FormatException('A face needs nine cells.');
    }
    final cells = geometry['cells'] as List;
    final ids = [
      for (int i = 0; i < 36; i++)
        if (cells[i]['face'] == face) i,
    ];
    final corners = [
      for (int a = 0; a < 4; a++)
        if (a != face) a,
    ];
    final next = List<int>.from(values);
    for (int i = 0; i < 9; i++) {
      final b = cells[ids[i]]['bary'];
      final dest = ids.indexWhere((id) {
        final q = cells[id]['bary'];
        return q[corners[0]] == b[corners[2]] &&
            q[corners[1]] == b[corners[0]] &&
            q[corners[2]] == b[corners[1]];
      });
      next[dest] = values[i];
    }
    return next;
  }

  String? validate(List<int> s) {
    if (s.length != 36 || s.any((c) => c < 0 || c > 3)) {
      return 'Fill all 36 stickers before solving.';
    }
    for (int c = 0; c < 4; c++) {
      final n = s.where((x) => x == c).length;
      if (n != 9) {
        return 'Color ${c + 1} has $n stickers; exactly 9 are required.';
      }
    }
    try {
      s = canonical(s);
      index(s);
      for (int a = 0; a < 4; a++) {
        var t = List<int>.from(solved);
        bool valid = false;
        for (int o = 0; o < 3; o++) {
          if (tips[a].every((i) => t[i] == s[i])) valid = true;
          t = apply(t, Move(a, tip: true));
        }
        if (!valid) {
          return 'Tip ${'ulrb'[a]} has an incompatible color combination or mirrored order.';
        }
      }
    } on FormatException catch (e) {
      return e.message.toString();
    }
    return null;
  }

  Set<int> conflicts(List<int> input) {
    if (input.length != 36 || input.any((c) => c < 0 || c > 3)) return {};
    final badColors = [
      for (int c = 0; c < 4; c++)
        if (input.where((x) => x == c).length != 9) c,
    ];
    if (badColors.isNotEmpty) {
      return {
        for (int i = 0; i < 36; i++)
          if (badColors.contains(input[i])) i,
      };
    }
    late List<int> s;
    try {
      s = canonical(input);
    } on FormatException {
      return axes.expand((x) => x).toSet();
    }
    try {
      edgeIndex(s);
    } on FormatException {
      return edges.expand((x) => x).toSet();
    }
    try {
      axisIndex(s);
    } on FormatException {
      return axes.expand((x) => x).toSet();
    }
    if (validate(input) != null) return tips.expand((x) => x).toSet();
    return {};
  }

  List<int> stateFor(int edge, int axial) {
    final s = List<int>.from(solved);
    final p = permutations[edge ~/ 32];
    final bits = edge % 32;
    int parity = 0;
    for (int i = 0; i < 6; i++) {
      final flip = i == 5 ? parity : (bits >> i) & 1;
      if (i < 5) parity ^= flip;
      s[edges[i][0]] = solved[edges[p[i]][flip]];
      s[edges[i][1]] = solved[edges[p[i]][1 - flip]];
    }
    for (int a = 0; a < 4; a++) {
      final o = axial % 3;
      axial ~/= 3;
      for (int i = 0; i < 3; i++) {
        s[axes[a][i]] = axialColors[a][o][i];
      }
    }
    return s;
  }

  List<Move> solve(List<int> input, Uint8List distances) {
    final error = validate(input);
    if (error != null) throw FormatException(error);
    if (distances.length != 933120 || distances[0] != 0) {
      throw const FormatException(
        'Solver data is unavailable. Restart or reinstall the app.',
      );
    }
    var s = canonical(input);
    final path = <Move>[];
    while (index(s) != 0) {
      final d = distances[index(s)];
      if (d > 11) throw const FormatException('Solver data is damaged.');
      bool found = false;
      for (int a = 0; a < 4 && !found; a++) {
        for (final inv in [false, true]) {
          final m = Move(a, inverse: inv);
          final next = apply(s, m);
          if (distances[index(next)] == d - 1) {
            path.add(m);
            s = next;
            found = true;
            break;
          }
        }
      }
      if (!found) throw const FormatException('Solver data is damaged.');
    }
    for (int a = 0; a < 4; a++) {
      if (tips[a].every((i) => s[i] == solved[i])) continue;
      var m = Move(a, tip: true);
      var next = apply(s, m);
      if (!tips[a].every((i) => next[i] == solved[i])) {
        m = Move(a, tip: true, inverse: true);
        next = apply(s, m);
      }
      path.add(m);
      s = next;
    }
    if (!isSolved(s)) {
      throw const FormatException(
        'Solution verification failed. Check your color scheme.',
      );
    }
    return path;
  }

  List<Move> scramble(Random random) {
    final result = <Move>[];
    int last = -1;
    for (int i = 0; i < 15; i++) {
      int a;
      do {
        a = random.nextInt(4);
      } while (a == last);
      last = a;
      result.add(Move(a, inverse: random.nextBool()));
    }
    for (int a = 0; a < 4; a++) {
      final n = random.nextInt(3);
      if (n > 0) result.add(Move(a, tip: true, inverse: n == 2));
    }
    return result;
  }

  List<Move> beginnerSolve(List<int> input, Uint8List tables) {
    final error = validate(input);
    if (error != null) throw FormatException(error);
    if (tables.length != 23040) {
      throw const FormatException('Learning data is unavailable.');
    }
    var s = canonical(input);
    final result = <Move>[];
    void take(Move m) {
      result.add(m);
      s = apply(s, m);
    }

    // Independent tips are matched to their adjacent axial stickers first.
    for (int a = 0; a < 4; a++) {
      bool matched(List<int> x) => List.generate(
        3,
        (k) => x[tips[a][k]] == x[axes[a][k]],
      ).every((x) => x);
      if (!matched(s)) {
        final m = Move(a, tip: true);
        take(matched(apply(s, m)) ? m : m.undo);
      }
    }
    for (int a = 0; a < 4; a++) {
      final o = axialColors[a].indexWhere(
        (cs) => List.generate(3, (k) => cs[k] == s[axes[a][k]]).every((x) => x),
      );
      if (o != 0) take(Move(a, inverse: o == 1));
    }
    final macros = [
      for (int a = 0; a < 4; a++)
        for (int b = 0; b < 4; b++)
          if (a != b)
            [Move(a), Move(b), Move(a, inverse: true), Move(b, inverse: true)],
    ];
    for (final offset in [0, 11520]) {
      int guard = 0;
      while (tables[offset + edgeIndex(s)] != 0) {
        if (++guard > 20) {
          throw const FormatException('Learning data is damaged.');
        }
        final distance = tables[offset + edgeIndex(s)];
        bool found = false;
        for (final macro in macros) {
          final next = applyAll(s, macro);
          if (tables[offset + edgeIndex(next)] == distance - 1) {
            for (final m in macro) {
              take(m);
            }
            found = true;
            break;
          }
        }
        if (!found) throw const FormatException('Learning data is damaged.');
      }
    }
    if (!isSolved(s)) {
      throw const FormatException('Learning route verification failed.');
    }
    return result;
  }
}

List<Map<String, dynamic>> solveWorker(Map<String, dynamic> data) {
  final p = Puzzle(jsonDecode(data['geometry'] as String));
  final state = List<int>.from(data['state']);
  final table = data['table'] as Uint8List;
  return (data['beginner'] == true
          ? p.beginnerSolve(state, table)
          : p.solve(state, table))
      .map((m) => m.toJson())
      .toList();
}
