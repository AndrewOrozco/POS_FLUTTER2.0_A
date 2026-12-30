import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Configuración central de la aplicación Terpel POS.
///
/// Prioridad de host del servidor POS:
/// 1. IP configurada y guardada en el dispositivo ([setServerHost]) — ideal para
///    celulares, tablets y datáfonos conectados por Wi-Fi a la estación.
/// 2. Variables del archivo `.env` (`127.0.0.1` por defecto en Windows local).
class AppEnv {
  AppEnv._(); // No instanciar

  static const String _prefKeyServerHost = 'terpel_pos_server_host';
  static String? _overrideHost;

  /// Carga la IP guardada localmente en el dispositivo (llamar al inicio en main).
  static Future<void> loadSavedHost() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKeyServerHost)?.trim();
      _overrideHost = (saved != null && saved.isNotEmpty) ? saved : null;
    } catch (_) {
      _overrideHost = null;
    }
  }

  /// Guarda (o limpia si es vacío/null) la IP del servidor POS en el dispositivo.
  static Future<void> setServerHost(String? rawHost) async {
    final cleaned = _sanitizeHost(rawHost);
    _overrideHost = cleaned;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (cleaned == null) {
        await prefs.remove(_prefKeyServerHost);
      } else {
        await prefs.setString(_prefKeyServerHost, cleaned);
      }
    } catch (_) {
      // Mantiene el valor en memoria aunque falle persistencia
    }
  }

  /// Limpia protocolo (`http://`), rutas (`/`) o puerto (`:8020`) si el usuario los pega.
  static String? _sanitizeHost(String? raw) {
    if (raw == null) return null;
    var value = raw.trim();
    if (value.isEmpty) return null;
    value = value.replaceFirst(RegExp(r'^https?://', caseSensitive: false), '');
    value = value.split('/').first.trim();
    if (value.contains(':')) {
      value = value.split(':').first.trim();
    }
    return value.isEmpty ? null : value;
  }

  /// Indica si el dispositivo está usando una IP personalizada en lugar del `.env`.
  static bool get hasCustomHost =>
      _overrideHost != null && _overrideHost!.isNotEmpty;

  // ── Hosts por servicio ───────────────────────────────────────

  /// Backend Python FastAPI (api-consultas-flutter)
  static String get hostConsultas =>
      _overrideHost ?? dotenv.env['HOST_CONSULTAS'] ?? '127.0.0.1';

  /// LazoExpress Go/Java — corre en el mismo servidor de la estación
  static String get hostLazoExpress =>
      _overrideHost ?? dotenv.env['HOST_LAZOEXPRESS'] ?? '127.0.0.1';

  /// Flask / Socket.IO Status Pump — corre en el mismo servidor de la estación
  static String get hostFlask =>
      _overrideHost ?? dotenv.env['HOST_FLASK'] ?? '127.0.0.1';

  /// Orquestador de Pagos WebSocket — puede estar en otro equipo
  static String get hostPagos =>
      dotenv.env['HOST_PAGOS'] ?? '127.0.0.1';

  // ── Puertos ─────────────────────────────────────────────────

  static int get portConsultas =>
      int.tryParse(dotenv.env['PORT_CONSULTAS'] ?? '8020') ?? 8020;

  static int get portLazoExpress =>
      int.tryParse(dotenv.env['PORT_LAZOEXPRESS'] ?? '8010') ?? 8010;

  static int get portFlask =>
      int.tryParse(dotenv.env['PORT_FLASK'] ?? '5000') ?? 5000;

  static int get portPagos =>
      int.tryParse(dotenv.env['PORT_PAGOS'] ?? '5555') ?? 5555;

  // ── URLs completas pre-armadas ───────────────────────────────

  /// Base URL para la API de consultas Python FastAPI
  static String get urlConsultas =>
      'http://$hostConsultas:$portConsultas';

  /// WebSocket de notificaciones del backend FastAPI
  static String get urlNotificacionesWs =>
      'ws://$hostConsultas:$portConsultas/ws/notifications';

  /// Base URL para LazoExpress (con protocolo http://)
  static String get urlLazoExpress =>
      'http://$hostLazoExpress:$portLazoExpress';

  /// Host con protocolo para Socket.IO Flask
  static String get urlFlask =>
      'http://$hostFlask';

  /// Host con protocolo para Socket.IO LazoExpress
  static String get urlLazoExpressSocket =>
      'http://$hostLazoExpress';
}
