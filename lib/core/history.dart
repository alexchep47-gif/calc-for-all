import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HistoryEntry {
  final String module;
  final String input;
  final String result;
  final DateTime at;
  const HistoryEntry(this.module, this.input, this.result, this.at);

  Map<String, dynamic> toJson() =>
      {'module': module, 'expression': input, 'result': result, 'timestamp': at.toIso8601String()};

  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        (j['module'] as String?) ?? 'calculator',
        (j['expression'] as String?) ?? '',
        (j['result'] as String?) ?? '',
        DateTime.tryParse(j['timestamp'] as String? ?? '') ?? DateTime.now(),
      );
}

/// Historique global (toutes rubriques), persisté.
class HistoryStore extends ChangeNotifier {
  static const _key = 'calculation_history';
  static const maxItems = 300;
  SharedPreferences? _p;
  List<HistoryEntry> _items = [];

  List<HistoryEntry> get items => List.unmodifiable(_items);

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final raw = _p!.getString(_key);
    if (raw != null) {
      try {
        _items = [
          for (final e in jsonDecode(raw) as List) HistoryEntry.fromJson(e as Map<String, dynamic>),
        ];
      } catch (_) {
        _items = [];
      }
    }
    notifyListeners();
  }

  Future<void> add(String module, String input, String result) async {
    if (input.trim().isEmpty) return;
    if (_items.isNotEmpty && _items.first.input == input && _items.first.result == result) return;
    _items.insert(0, HistoryEntry(module, input, result, DateTime.now()));
    if (_items.length > maxItems) _items = _items.sublist(0, maxItems);
    notifyListeners();
    await _save();
  }

  Future<void> remove(HistoryEntry e) async {
    _items.remove(e);
    notifyListeners();
    await _save();
  }

  Future<void> clear() async {
    _items.clear();
    notifyListeners();
    await _p?.remove(_key);
  }

  Future<void> _save() async =>
      _p?.setString(_key, jsonEncode([for (final e in _items) e.toJson()]));
}
