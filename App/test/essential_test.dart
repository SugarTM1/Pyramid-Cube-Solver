import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pyramid_cube_solver/domain/puzzle.dart';
import 'package:pyramid_cube_solver/model_view.dart';
import 'package:pyramid_cube_solver/lessons.dart';
import 'package:pyramid_cube_solver/storage.dart';

void main() {
  final p = Puzzle(jsonDecode(File('assets/geometry.json').readAsStringSync()));
  final table = File('assets/distances.bin').readAsBytesSync();
  final beginner = File('assets/beginner.bin').readAsBytesSync();
  test(
    'Mathematics: legal state conversion, parity, routes, rotated schemes',
    () {
      final ids = List.generate(36, (i) => i);
      for (int a = 0; a < 4; a++) {
        for (final tip in [false, true]) {
          final m = Move(a, tip: tip);
          expect(p.applyAll(ids, [m, m, m]), ids);
          expect(p.applyAll(ids, [m, m.undo]), ids);
        }
      }
      final random = Random(8317);
      for (int i = 0; i < 1500; i++) {
        var s = p.stateFor(random.nextInt(11520), random.nextInt(81));
        for (int a = 0; a < 4; a++) {
          s = p.apply(s, Move(a, tip: true, inverse: random.nextBool()));
        }
        expect(p.validate(s), null);
        expect(p.index(p.stateFor(p.edgeIndex(s), p.axisIndex(s))), p.index(s));
        final route = p.solve(s, table);
        expect(route.length, lessThanOrEqualTo(15));
        if (i < 500) {
          final staged = p.beginnerSolve(s, beginner);
          expect(staged.length, lessThanOrEqualTo(56));
          expect(p.isSolved(p.applyAll(s, staged)), true);
        }
        expect(p.isSolved(p.applyAll(s, route)), true);
        expect(
          p.applyAll(p.applyAll(s, route), route.reversed.map((m) => m.undo)),
          s,
        );
      }
      var bad = List<int>.from(p.solved);
      final e = p.edges[0];
      final temp = bad[e[0]];
      bad[e[0]] = bad[e[1]];
      bad[e[1]] = temp;
      expect(p.validate(bad), contains('flipped'));
      bad = List.from(p.solved);
      for (int i = 0; i < 2; i++) {
        bad[p.edges[0][i]] = p.solved[p.edges[1][i]];
        bad[p.edges[1][i]] = p.solved[p.edges[0][i]];
      }
      expect(p.validate(bad), contains('odd'));
      expect(p.validate(List.filled(36, -1)), contains('Fill'));
      final rotated = p.solved.map((c) => [1, 2, 0, 3][c]).toList();
      expect(p.validate(rotated), null);
      expect(p.solve(rotated, table), isEmpty);
      final reflected = p.solved.map((c) => [1, 0, 2, 3][c]).toList();
      expect(p.validate(reflected), null);
      expect(p.solve(reflected, table), isEmpty);
      for (final l in lessons) {
        final s = p.applyAll(p.solved, l.setup);
        expect(p.validate(s), null);
        expect(
          p.isSolved(p.applyAll(s, l.setup.reversed.map((m) => m.undo))),
          true,
        );
        expect(p.isSolved(p.applyAll(s, p.solve(s, table))), true);
      }
    },
  );
  test('All 24 color schemes solve without changing entered colors', () {
    final scrambled = p.applyAll(p.solved, [
      const Move(0),
      const Move(2, inverse: true),
      const Move(3),
      const Move(1),
      const Move(0, tip: true),
      const Move(2, tip: true, inverse: true),
    ]);
    int checked = 0;
    void check(List<int> colors) {
      if (colors.length < 4) {
        for (int c = 0; c < 4; c++) {
          if (!colors.contains(c)) check([...colors, c]);
        }
        return;
      }
      checked++;
      final solved = p.solved.map((c) => colors[c]).toList();
      expect(p.validate(solved), null);
      expect(p.isSolved(solved), true);
      expect(p.solve(solved, table), isEmpty);
      expect(p.beginnerSolve(solved, beginner), isEmpty);
      final input = scrambled.map((c) => colors[c]).toList();
      final original = List<int>.from(input);
      expect(p.validate(input), null);
      expect(p.conflicts(input), isEmpty);
      for (final route in [
        p.solve(input, table),
        p.beginnerSolve(input, beginner),
      ]) {
        expect(p.applyAll(input, route), solved);
      }
      expect(input, original);
      // Reflecting just one piece is still invalid; relabeling all colors is valid.
      for (final piece in [p.axes[0], p.tips[0]]) {
        final invalid = List<int>.from(solved);
        final saved = invalid[piece[0]];
        invalid[piece[0]] = invalid[piece[1]];
        invalid[piece[1]] = saved;
        expect(p.validate(invalid), isNotNull);
        expect(p.conflicts(invalid), isNotEmpty);
      }
    }

    check([]);
    expect(checked, 24);
  });
  test(
    'Geometry: independent clockwise vertex cycle, tracked asymmetric facets',
    () {
      // Looking down the U axis, clockwise transports L -> B -> R -> L.
      const vertexMap = [0, 3, 1, 2];
      final cells = p.geometry['cells'] as List;
      for (int f = 0; f < 4; f++) {
        final ids = List.generate(9, (i) => i);
        expect(p.rotateFace(f, p.rotateFace(f, p.rotateFace(f, ids))), ids);
        expect(p.rotateFace(f, ids).toSet().length, 9);
      }
      for (int i = 0; i < 36; i++) {
        if (cells[i]['bary'][0] < 4) {
          expect(p.perms[0][i], i);
          continue;
        }
        final target = List<int>.filled(4, 0);
        for (int a = 0; a < 4; a++) {
          target[vertexMap[a]] = cells[i]['bary'][a];
        }
        final expected = cells.indexWhere(
          (c) =>
              c['face'] == vertexMap[cells[i]['face']] &&
              List.generate(
                4,
                (a) => c['bary'][a] == target[a],
              ).every((x) => x),
        );
        expect(p.perms[0][i], expected);
      }
      final vs = (p.geometry['vertices'] as List)
          .map((v) => V3.from(v))
          .toList();
      for (int a = 0; a < 4; a++) {
        for (final tip in [false, true]) {
          for (int i = 0; i < 36; i++) {
            final pts = (cells[i]['points'] as List)
                .map((v) => V3.from(v))
                .toList();
            final c = pts.reduce((x, y) => x + y) * (1 / 3);
            final rotated = cells[i]['bary'][a] >= (tip ? 7 : 4)
                ? c.rotate(vs[a], -2 * pi / 3)
                : c;
            final destination = cells[p.perms[a + (tip ? 4 : 0)][i]];
            final ds =
                (destination['points'] as List)
                    .map((v) => V3.from(v))
                    .reduce((x, y) => x + y) *
                (1 / 3);
            expect((rotated - ds).dot(rotated - ds), lessThan(1e-16));
          }
        }
      }
    },
  );
  test(
    'Persistence: valid merge, corrupt route rejection without data loss',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = LocalData(prefs, {
        'version': 1,
        'sessions': [],
        'lessons': [],
        'practice': [],
        'settings': {},
      });
      final s = p.apply(p.solved, const Move(0));
      final route = p.solve(s, table);
      db.sessions.add({
        'id': 'essential',
        'date': '2026-10-10T12:00:00Z',
        'initial': s,
        'moves': route.map((m) => m.toJson()).toList(),
        'step': 0,
        'confirmed': 0,
        'kind': 'manual',
        'status': 'in progress',
        'note': 'test',
      });
      await db.save();
      final backup = db.export();
      expect(await db.import(backup, p), 1);
      expect(db.sessions.length, 1);
      final corrupt = jsonDecode(backup);
      corrupt['sessions'][0]['moves'] = [];
      await expectLater(
        db.import(jsonEncode(corrupt), p),
        throwsFormatException,
      );
      expect(db.export(), backup);
      expect(() => db.checkImport('{broken', p), throwsFormatException);
      final loaded = jsonDecode(prefs.getString('pyramid.v1')!);
      expect(loaded['sessions'][0]['initial'], s);
    },
  );
  testWidgets('3D model remains usable at phone size and large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.7)),
          child: Scaffold(
            body: SizedBox(
              height: 340,
              child: ModelView(puzzle: p, state: p.solved, labels: true),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(CustomPaint), findsWidgets);
    await tester.drag(find.byType(ModelView), const Offset(90, 30));
    await tester.pump();
    expect(tester.takeException(), null);
    int? hit;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 340,
            child: ModelView(
              puzzle: p,
              state: p.solved,
              face: 3,
              onSticker: (id) => hit = id,
            ),
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(180, 100));
    await tester.pump();
    expect(hit, isNotNull);
    expect(p.geometry['cells'][hit!]['face'], 3);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  });
}
