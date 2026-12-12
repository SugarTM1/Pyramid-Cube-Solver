import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'domain/puzzle.dart';
import 'durable.dart';

class LocalData {
  final SharedPreferences prefs;
  Map<String, dynamic> data;
  final bool durable;
  LocalData(this.prefs, this.data, {this.durable = false});
  static Future<LocalData> load(Puzzle model) async {
    final p = await SharedPreferences.getInstance();
    final raw = kIsWeb ? p.getString('pyramid.v1') : await readDurable();
    Map<String, dynamic> d = {
      'version': 1,
      'sessions': <dynamic>[],
      'lessons': <dynamic>[],
      'practice': <dynamic>[],
      'settings': <String, dynamic>{},
    };
    if (raw != null) {
      try {
        final j = jsonDecode(raw);
        LocalData(p, d).checkImport(raw, model);
        d = Map<String, dynamic>.from(j);
        final draft = d['practiceDraft'];
        if (draft is Map) {
          final state = List<int>.from(draft['state']);
          final initial = List<int>.from(draft['initial']);
          if (model.validate(state) != null ||
              model.validate(initial) != null ||
              (draft['lesson'] != null &&
                  (draft['lesson'] is! int ||
                      draft['lesson'] < 0 ||
                      draft['lesson'] > 5))) {
            d.remove('practiceDraft');
          } else {
            final moves = (draft['scramble'] as List).map(
              (m) => Move.fromJson(Map<String, dynamic>.from(m)),
            );
            if (!listEquals(model.applyAll(model.solved, moves), initial)) {
              d.remove('practiceDraft');
            }
          }
        }
      } catch (_) {
        d.remove('practiceDraft');
        d['recovery'] =
            'Saved data could not be read. The original is preserved in local recovery storage.';
        await p.setString('pyramid.recovery', raw);
      }
    }
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        d['defaultPaletteOrder'] == null &&
        d['recovery'] == null) {
      final settings = d['settings'] as Map<String, dynamic>;
      if (!settings.containsKey('colors') && !settings.containsKey('names')) {
        // The published iOS build used green at index 1 and yellow at 3.
        // Relabel entered colors without changing pieces or saved turns.
        for (final session in d['sessions'] as List) {
          final colors = session['initial'] as List;
          session['initial'] = colors
              .map(
                (color) => switch (color) {
                  1 => 3,
                  3 => 1,
                  _ => color,
                },
              )
              .toList();
        }
      }
      d['defaultPaletteOrder'] = 2;
    }
    return LocalData(p, d, durable: !kIsWeb);
  }

  List<dynamic> get sessions => data['sessions'] as List<dynamic>;
  List<dynamic> get lessons => data['lessons'] as List<dynamic>;
  List<dynamic> get practice => data['practice'] as List<dynamic>;
  Map<String, dynamic> get settings => data['settings'] as Map<String, dynamic>;
  Future<void> _writes = Future.value();
  Future<void> save() {
    final snapshot = jsonEncode(data);
    _writes = _writes.catchError((_) {}).then((_) async {
      if (durable) {
        await writeDurable(snapshot);
        return;
      }
      if (!await prefs.setString('pyramid.v1', snapshot)) {
        throw StateError('Unable to save data');
      }
    });
    return _writes;
  }

  String export() => const JsonEncoder.withIndent('  ').convert(data);
  Map<String, dynamic> checkImport(String source, Puzzle p) {
    if (utf8.encode(source).length > 2 * 1024 * 1024) {
      throw const FormatException('Backup exceeds 2 MB.');
    }
    final j = jsonDecode(source);
    if (j is! Map<String, dynamic> ||
        j['version'] != 1 ||
        j['sessions'] is! List ||
        j['lessons'] is! List ||
        j['practice'] is! List ||
        j['settings'] is! Map<String, dynamic>) {
      throw const FormatException('Unsupported backup format.');
    }
    if (j['sessions'].length > 1000 ||
        j['practice'].length > 1000 ||
        j['lessons'].length > 6) {
      throw const FormatException('Backup has too many entries.');
    }
    final ids = <String>{};
    for (final s in j['sessions']) {
      if (s is! Map<String, dynamic> ||
          s['id'] is! String ||
          !ids.add(s['id']) ||
          s['date'] is! String ||
          DateTime.tryParse(s['date']) == null ||
          !['draft', 'in progress', 'completed'].contains(s['status']) ||
          s['initial'] is! List ||
          s['initial'].length != 36 ||
          s['initial'].any((x) => x is! int || x < -1 || x > 3) ||
          s['moves'] is! List ||
          s['moves'].length > 100 ||
          s['step'] is! int ||
          s['confirmed'] is! int) {
        throw const FormatException('Invalid session.');
      }
      final moves = (s['moves'] as List)
          .map((m) => Move.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      if (s['step'] < 0 ||
          s['step'] > moves.length ||
          s['confirmed'] < 0 ||
          s['confirmed'] > moves.length) {
        throw const FormatException('Invalid confirmed step.');
      }
      if (s['status'] != 'draft') {
        final state = List<int>.from(s['initial']);
        final error = p.validate(state);
        if (error != null || !p.isSolved(p.applyAll(state, moves))) {
          throw const FormatException(
            'A saved solution does not match its state.',
          );
        }
      }
      if (s['note'] != null &&
          (s['note'] is! String || s['note'].length > 500)) {
        throw const FormatException('Invalid note.');
      }
    }
    if ((j['lessons'] as List).any((x) => x is! int || x < 0 || x > 5)) {
      throw const FormatException('Invalid lesson progress.');
    }
    for (final r in j['practice']) {
      if (r is! Map ||
          r['milliseconds'] is! int ||
          r['milliseconds'] < 0 ||
          r['milliseconds'] > 86400000 ||
          r['date'] is! String ||
          DateTime.tryParse(r['date']) == null ||
          !['virtual', 'physical self-reported'].contains(r['kind']) ||
          r['assisted'] is! bool) {
        throw const FormatException('Invalid practice record.');
      }
    }
    // Settings are validated separately and imports never change device preferences.
    return j;
  }

  Future<int> import(String source, Puzzle p) async {
    final j = checkImport(source, p);
    final before = Map<String, dynamic>.from(jsonDecode(export()));
    int conflicts = 0;
    for (final s in j['sessions']) {
      if (sessions.any((e) => e['id'] == s['id'])) {
        conflicts++;
      } else {
        sessions.add(s);
      }
    }
    for (final l in j['lessons']) {
      if (!lessons.contains(l)) lessons.add(l);
    }
    for (final r in j['practice']) {
      if (!practice.any((x) => jsonEncode(x) == jsonEncode(r))) practice.add(r);
    }
    try {
      await save();
    } catch (_) {
      data = before;
      rethrow;
    }
    return conflicts;
  }
}
