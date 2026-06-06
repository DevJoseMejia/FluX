import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class HistoryService {
  static const String _key = 'flux_history_data';

  // Guardar un nuevo registro matemático
  static Future<void> saveRecord(Map<String, dynamic> record) async {
    final prefs = await SharedPreferences.getInstance();
    List<String> historyStrings = prefs.getStringList(_key) ?? [];

    // Agregamos la fecha exacta de la consulta
    record['timestamp'] = DateTime.now().toIso8601String();

    // Insertamos al inicio de la lista para que el más nuevo salga primero
    historyStrings.insert(0, jsonEncode(record));

    await prefs.setStringList(_key, historyStrings);
  }

  // Obtener todo el historial
  static Future<List<Map<String, dynamic>>> getHistory() async {
    final prefs = await SharedPreferences.getInstance();
    List<String> historyStrings = prefs.getStringList(_key) ?? [];

    return historyStrings
        .map((e) => jsonDecode(e) as Map<String, dynamic>)
        .toList();
  }

  // Limpiar todo el historial
  static Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
