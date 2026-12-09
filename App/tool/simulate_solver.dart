import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../lib/domain/puzzle.dart';

// Enumerate raw sticker arrangements in order of their minimum distance.
// Neither state indexing nor the shipped distance table determines discovery.
List<int> breadthFirst(
  Puzzle puzzle,
  List<Move> moves,
  void Function(List<int> state, int distance) visit, {
  int? maxDepth,
}) {
  final origins = <List<int>>[];
  for (final move in moves) {
    final perm = puzzle.perms[move.axis + (move.tip ? 4 : 0)];
    final source = List<int>.filled(36, 0);
    for (var i = 0; i < 36; i++) {
      source[perm[i]] = i;
    }
    origins.add(move.inverse ? perm : source);
  }
  final solved = String.fromCharCodes(puzzle.solved);
  var frontier = [solved];
  final seen = {solved};
  final histogram = <int>[];
  final nextColors = Uint8List(36);
  while (frontier.isNotEmpty) {
    final depth = histogram.length;
    histogram.add(frontier.length);
    final next = <String>[];
    for (final key in frontier) {
      visit(key.codeUnits, depth);
      if (depth == maxDepth) continue;
      for (final source in origins) {
        for (var i = 0; i < 36; i++) {
          nextColors[i] = key.codeUnitAt(source[i]);
        }
        final child = String.fromCharCodes(nextColors);
        if (seen.add(child)) next.add(child);
      }
    }
    frontier = next;
  }
  return histogram;
}

void main() {
  File asset(String name) =>
      File.fromUri(Platform.script.resolve('../assets/$name'));
  final geometry = asset('geometry.json').readAsStringSync();
  final puzzle = Puzzle(jsonDecode(geometry));
  final table = asset('distances.bin').readAsBytesSync();
  final bodyMoves = [
    for (var a = 0; a < 4; a++) ...[Move(a), Move(a, inverse: true)],
  ];
  final moves = [
    ...bodyMoves,
    for (var a = 0; a < 4; a++) ...[
      Move(a, tip: true),
      Move(a, tip: true, inverse: true),
    ],
  ];
  final goal = String.fromCharCodes(puzzle.solved);
  var routesChecked = 0;
  var longest = 0;

  void checkRoute(List<int> state, List<Move> route, int minimum) {
    final result = puzzle.applyAll(state, route);
    if (route.length != minimum || String.fromCharCodes(result) != goal) {
      throw StateError(
        'Stickers ${state.join()}, expected $minimum turns, '
        'returned ${route.map((m) => m.notation).join(' ')}; '
        'final stickers ${result.join()}',
      );
    }
    routesChecked++;
    longest = max(longest, route.length);
  }

  final bodyDistance = Uint8List(933120)..fillRange(0, 933120, 255);
  if (table.length != bodyDistance.length) throw StateError('Bad table size');
  final bodyHistogram = breadthFirst(puzzle, bodyMoves, (state, depth) {
    final index = puzzle.index(state);
    if (bodyDistance[index] != 255 || table[index] != depth) {
      throw StateError('Body index $index: BFS $depth, table ${table[index]}');
    }
    bodyDistance[index] = depth;
  });
  if (bodyDistance.contains(255)) throw StateError('Missing body states');
  final bodyMaximum = bodyHistogram.length - 1;
  stdout.writeln(
    'All ${bodyDistance.length} body distances match BFS. '
    'Maximum: $bodyMaximum.',
  );

  final shallowHistogram = breadthFirst(puzzle, moves, (state, depth) {
    checkRoute(state, puzzle.solve(state, table), depth);
  }, maxDepth: 5);
  stdout.writeln(
    'All full-puzzle routes at depths 0..5 passed: $shallowHistogram',
  );

  // Body turns keep each tip aligned with its axis if they start aligned.
  // A tip turn commutes with every body turn and moves only its own three
  // stickers. Each independent misalignment therefore costs exactly one turn.
  final labels = List.generate(36, (i) => i);
  int misalignedTips(List<int> state) {
    var count = 0;
    for (var a = 0; a < 4; a++) {
      for (var i = 0; i < 3; i++) {
        if (state[puzzle.tips[a][i]] != state[puzzle.axes[a][i]]) {
          count++;
          break;
        }
      }
    }
    return count;
  }

  for (final tip in moves.where((m) => m.tip)) {
    final afterTip = puzzle.apply(labels, tip);
    for (var i = 0; i < labels.length; i++) {
      if ((afterTip[i] != i) != puzzle.tips[tip.axis].contains(i)) {
        throw StateError('Unexpected support for ${tip.notation}');
      }
    }
    for (final body in bodyMoves) {
      final first = puzzle.applyAll(labels, [tip, body]);
      final second = puzzle.applyAll(labels, [body, tip]);
      if (String.fromCharCodes(first) != String.fromCharCodes(second) ||
          misalignedTips(puzzle.apply(puzzle.solved, body)) != 0) {
        throw StateError(
          'Incompatible turns ${tip.notation}, ${body.notation}',
        );
      }
    }
  }

  int minimum(List<int> state) =>
      bodyDistance[puzzle.index(state)] + misalignedTips(state);

  var hardestRoutes = 0;
  var maximumLengthCases = 0;
  for (var id = 0; id < bodyDistance.length; id++) {
    if (bodyDistance[id] != bodyMaximum) continue;
    final state = puzzle.stateFor(id ~/ 81, id % 81);
    for (var variant = 0; variant < 81; variant++) {
      var turns = variant;
      var input = state;
      for (var a = 0; a < 4; a++) {
        final twist = turns % 3;
        turns ~/= 3;
        if (twist != 0) {
          input = puzzle.apply(input, Move(a, tip: true, inverse: twist == 2));
        }
      }
      final expected = minimum(input);
      checkRoute(input, puzzle.solve(input, table), expected);
      if (expected == bodyMaximum + 4) maximumLengthCases++;
      hardestRoutes++;
    }
  }

  const seed = 20261208;
  final random = Random(seed);
  final batches = <String, Object>{};
  void batch(String name, List<Move> Function() scramble) {
    var low = 1 << 30, high = 0;
    for (var i = 0; i < 200; i++) {
      final turns = scramble();
      final state = puzzle.applyAll(puzzle.solved, turns);
      final expected = minimum(state);
      if (expected > turns.length) throw StateError('Scramble bound exceeded');
      checkRoute(state, puzzle.solve(state, table), expected);
      low = min(low, expected);
      high = max(high, expected);
    }
    batches[name] = {'cases': 200, 'shortest': low, 'longest': high};
  }

  for (final length in [1, 2, 5, 10, 20, 50, 100, 400]) {
    batch(
      '$length',
      () => List.generate(length, (_) => moves[random.nextInt(moves.length)]),
    );
  }
  batch('Practice', () => puzzle.scramble(random));

  // Check the serialized worker entry point used by Solve and Practice.
  final examples = <Map<String, Object>>[];
  for (final notation in ["U L R B u", "U U' R R' l", "U U'"]) {
    final scramble = notation
        .split(' ')
        .map((token) => moves.singleWhere((move) => move.notation == token));
    final state = puzzle.applyAll(puzzle.solved, scramble);
    final route = solveWorker({
      'geometry': geometry,
      'state': state,
      'table': table,
    }).map(Move.fromJson).toList();
    checkRoute(state, route, minimum(state));
    examples.add({
      'scramble': notation,
      'minimum': route.length,
      'solution': route.map((m) => m.notation).join(' '),
    });
  }

  final report = {
    'status': 'passed',
    'metric':
        'One 120-degree turn of a body section or single tip in either direction costs one move.',
    'bodyStatesComparedToStickerBfs': bodyDistance.length,
    'bodyCountsByMinimumDistance': bodyHistogram,
    'fullPuzzleCountsByMinimumDistanceThroughFive': shallowHistogram,
    'hardestBodyStatesWithAll81TipOrientations': hardestRoutes,
    'fullPuzzleMaximum': bodyMaximum + 4,
    'casesVerifiedAtFullMaximum': maximumLengthCases,
    'seed': seed,
    'randomScramblesByInputLength': batches,
    'workerExamples': examples,
    'routesReplayed': routesChecked,
    'longestRouteReplayed': longest,
  };
  final output = File.fromUri(
    Platform.script.resolve('../../Data/SOLVER_SIMULATION.json'),
  );
  output.writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(report)}\n',
  );
  stdout.writeln(
    '$routesChecked routes replayed. Longest: $longest. '
    'Report: ${output.path}',
  );
}
