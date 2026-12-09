import 'dart:convert';
import 'package:flutter/services.dart';

/// English source-key catalog; additional locale maps can use the same keys.
class AppStrings {
  static Map<String, dynamic> catalog = {};
  static Future<void> load() async {
    catalog = jsonDecode(await rootBundle.loadString('assets/en.json'));
  }
}

String t(String key) => AppStrings.catalog[key] as String? ?? key;
