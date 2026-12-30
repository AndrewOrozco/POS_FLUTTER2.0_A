import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/api_consultas_service.dart';

/// Estado de la licencia del equipo.
/// Value Object — inmutable (SOLID SRP).
class LicenseStatus {
  final bool licenciado;
  final String? fingerprint;
  final String mensaje;
  final bool sinConexionBackend;

  const LicenseStatus({
    required this.licenciado,
    required this.mensaje,
    this.fingerprint,
    this.sinConexionBackend = false,
  });

  factory LicenseStatus.noLicenciado(String fingerprint) => LicenseStatus(
        licenciado: false,
        mensaje: 'Equipo no autorizado',
        fingerprint: fingerprint,
      );

  factory LicenseStatus.error() => const LicenseStatus(
        licenciado: false,
        mensaje: 'Esperando conexión con el servidor local...',
        sinConexionBackend: true,
      );
}

/// Provider de licencias — Open/Closed: extensible sin modificar la validación.
/// SRP: solo gestiona el estado de la licencia.
class LicenseProvider extends ChangeNotifier {
  final ApiConsultasService _api = ApiConsultasService();

  LicenseStatus _status = const LicenseStatus(
    licenciado: false,
    mensaje: 'Verificando...',
  );

  bool _cargando = true;
  bool _activando = false;
  bool _restaurando = false;
  String? _errorActivacion;
  String? _exitoActivacion;
  Timer? _retryTimer;
  bool _verificandoSilencioso = false;

  LicenseStatus get status => _status;
  bool get isLicensed => _status.licenciado;
  bool get sinConexionBackend => _status.sinConexionBackend;
  bool get cargando => _cargando;
  bool get activando => _activando;
  bool get restaurando => _restaurando;
  String? get errorActivacion => _errorActivacion;
  String? get exitoActivacion => _exitoActivacion;

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  /// Verifica el estado de la licencia al arrancar la app.
  /// Si el backend aún no responde, inicia un auto-reintento silencioso cada 4 s
  /// para entrar al Home automáticamente apenas levante el servidor.
  Future<void> checkLicense({bool silencioso = false}) async {
    if (silencioso) {
      if (_verificandoSilencioso || _activando || _restaurando) return;
      _verificandoSilencioso = true;
    } else {
      _cargando = true;
      notifyListeners();
    }

    try {
      final result = await _api.getLicenciaStatus();
      final tieneFingerprint = (result['fingerprint']?.toString() ?? '').trim().isNotEmpty;
      final licenciado = result['licenciado'] == true;
      // Si el backend no respondió, getLicenciaStatus devuelve licenciado=false y sin fingerprint
      final sinConexion = !licenciado && !tieneFingerprint;

      final nuevoEstado = LicenseStatus(
        licenciado: licenciado,
        mensaje: sinConexion
            ? 'Esperando conexión con el servidor local...'
            : (result['mensaje'] ?? ''),
        fingerprint: tieneFingerprint ? result['fingerprint'].toString() : null,
        sinConexionBackend: sinConexion,
      );

      final cambio = nuevoEstado.licenciado != _status.licenciado ||
          nuevoEstado.fingerprint != _status.fingerprint ||
          nuevoEstado.sinConexionBackend != _status.sinConexionBackend;

      _status = nuevoEstado;

      if (_status.licenciado) {
        _detenerAutoReintento();
      } else {
        _iniciarAutoReintento();
      }

      if (!silencioso || cambio) {
        notifyListeners();
      }
    } catch (e) {
      _status = LicenseStatus.error();
      _iniciarAutoReintento();
      if (!silencioso) {
        notifyListeners();
      }
    } finally {
      if (silencioso) {
        _verificandoSilencioso = false;
      } else {
        _cargando = false;
        notifyListeners();
      }
    }
  }

  void _iniciarAutoReintento() {
    if (_retryTimer != null && _retryTimer!.isActive) return;
    _retryTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (_status.licenciado) {
        _detenerAutoReintento();
        return;
      }
      checkLicense(silencioso: true);
    });
  }

  void _detenerAutoReintento() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  /// Activa la licencia con el código ingresado.
  Future<bool> activate(String code) async {
    _activando = true;
    _errorActivacion = null;
    _exitoActivacion = null;
    notifyListeners();

    try {
      final result = await _api.activarLicencia(code);
      if (result['exito'] == true) {
        _exitoActivacion = result['mensaje'] ?? 'Licencia activada';
        await checkLicense();
        return true;
      } else {
        _errorActivacion = result['mensaje'] ?? 'Código inválido';
        return false;
      }
    } catch (e) {
      _errorActivacion = 'Error de conexión: $e';
      return false;
    } finally {
      _activando = false;
      notifyListeners();
    }
  }

  /// Restaura el equipo a estado no licenciado (para re-activar o probar).
  Future<void> restaurarLicencia() async {
    _restaurando = true;
    _errorActivacion = null;
    _exitoActivacion = null;
    notifyListeners();
    try {
      await _api.restaurarLicencia();
      await checkLicense(); // Refrescar estado
    } catch (e) {
      _errorActivacion = 'Error al restaurar: $e';
    } finally {
      _restaurando = false;
      notifyListeners();
    }
  }
}
