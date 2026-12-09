import 'dart:convert';
import 'dart:io';
import 'package:pyramid_cube_solver/domain/puzzle.dart';

void main() {
  final p = Puzzle(jsonDecode(File('assets/geometry.json').readAsStringSync()));
  final s = p.applyAll(p.solved, const [
    Move(0),
    Move(1, inverse: true),
    Move(2),
    Move(3),
    Move(0, inverse: true),
    Move(0, tip: true),
    Move(2, tip: true, inverse: true),
  ]);
  final fixture = {
    'version': 1,
    'sessions': [
      {
        'id': 'qa-only-20261010',
        'date': '2026-10-10T12:00:00Z',
        'initial': s,
        'moves': [],
        'step': 0,
        'confirmed': 0,
        'kind': 'manual',
        'status': 'draft',
        'note': 'QA synthetic input',
      },
    ],
    'lessons': [],
    'practice': [],
    'settings': {},
  };
  File(
    '../Data/QA/synthetic-input.json',
  ).writeAsStringSync(jsonEncode(fixture));
  stdout.writeln('QA-only input generated. Not seeded in production.');
}
