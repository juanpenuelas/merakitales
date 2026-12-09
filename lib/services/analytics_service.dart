import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Analítica propia y anónima: cada evento es un documento en `eventos` de
/// nuestro Firestore. Sin SDK de terceros, sin identificadores de usuario,
/// de instalación ni del dispositivo (categoría Niños de Apple y Familias
/// de Google). La retención sale de `d`: días desde el primer arranque.
class AnalyticsService {
  /// Solo en la versión publicada del móvil: ni pruebas ni depuración ni web.
  static bool enabled = kReleaseMode && !kIsWeb;

  static Future<void> Function(Map<String, Object?> data) writer =
      (data) => FirebaseFirestore.instance.collection('eventos').add(data);

  static const firstDayKey = 'analitica_primer_dia';
  static const lastDayKey = 'analitica_ultimo_dia';

  /// Claves de parámetros permitidas. Las mismas que valida firestore.rules.
  static const allowedParams = {'id', 'pt', 'pu', 'src', 'plan', 'cancel', 'media'};

  /// Registra el evento sin esperar y sin fallar nunca.
  static void log(String name, [Map<String, Object?> params = const {}]) {
    if (enabled) unawaited(_send(name, params));
  }

  static Future<void> _send(String name, Map<String, Object?> params) async {
    try {
      // El primer evento de cada día manda también `day_open`: un aviso por
      // móvil y día activo. Con `d`, da la retención exacta sin identificar.
      final prefs = await SharedPreferences.getInstance();
      final today = _day(DateTime.now()).toIso8601String();
      if (prefs.getString(lastDayKey) != today) {
        prefs.setString(lastDayKey, today).ignore(); // la caché cambia ya
        unawaited(_write('day_open', const {}));
      }
    } catch (e) {
      debugPrint('Analitica: $e');
    }
    await _write(name, params);
  }

  static Future<void> _write(String name, Map<String, Object?> params) async {
    try {
      await writer(await payload(name, params));
    } catch (e) {
      debugPrint('Analitica: $e');
    }
  }

  static Future<Map<String, Object?>> payload(
    String name,
    Map<String, Object?> params, {
    DateTime? now,
  }) async {
    final today = _day(now ?? DateTime.now());
    final prefs = await SharedPreferences.getInstance();
    final first = DateTime.tryParse(prefs.getString(firstDayKey) ?? '');
    if (first == null) await prefs.setString(firstDayKey, today.toIso8601String());
    return {
      'n': name,
      't': FieldValue.serverTimestamp(),
      'p': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      'l': PlatformDispatcher.instance.locale.languageCode,
      'd': first == null ? 0 : today.difference(first).inDays.clamp(0, 9999),
      'x': {
        for (final e in params.entries)
          if (allowedParams.contains(e.key))
            if (e.value is bool || e.value is int)
              e.key: e.value
            else if (e.value is String)
              e.key: (e.value as String).length > 80
                  ? (e.value as String).substring(0, 80)
                  : e.value,
      },
    };
  }

  // El día local como fecha UTC: los cambios de hora no descuadran la resta.
  static DateTime _day(DateTime t) => DateTime.utc(t.year, t.month, t.day);
}
