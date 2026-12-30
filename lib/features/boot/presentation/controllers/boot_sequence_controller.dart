import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../../core/config/app_env.dart';
import '../../../../core/providers/eds_provider.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../../core/services/notification_websocket_service.dart';
import '../../../licencia/providers/license_provider.dart';
import '../../../status_pump/presentation/providers/status_pump_provider.dart';

/// Fases visuales y operativas reales del arranque de Terpel POS.
enum BootPhase {
  /// Fase 1: Aparición del símbolo Terpel y del terminal POS.
  waking,

  /// Fase 2: Conexión activa con el servidor local (:8020).
  connecting,

  /// Fase 3: Validación de licencia del equipo.
  verifyingLicense,

  /// Fase 4: Carga real de estación (EDS), turno activo y surtidores.
  syncingStation,

  /// Fase 5: Encendido final y preparación del entorno de trabajo.
  preparing,

  /// Fase 6: Sistema listo para operar.
  ready,

  /// Estado terminal alternativo: servidor respondió pero el equipo no tiene licencia.
  needsLicense,

  /// Estado de espera/error: el servidor local aún no responde.
  connectionError,
}

/// Estado real de cada proceso de inicialización (sin porcentajes inventados).
enum BootStepState {
  pending,
  running,
  completed,
  error,
}

/// Controlador desacoplado de la UI que ejecuta los procesos reales de
/// inicialización respetando los servicios y providers existentes.
class BootSequenceController extends ChangeNotifier {
  BootPhase _phase = BootPhase.waking;
  BootStepState _serverState = BootStepState.pending;
  BootStepState _licenseState = BootStepState.pending;
  BootStepState _stationState = BootStepState.pending;

  String _headline = 'TERPEL POS';
  String _detail = 'Iniciando sistema de punto de venta';
  String? _errorMessage;
  int _connectionAttempts = 0;

  String _edsName = '';
  int _activeFacesCount = 0;

  bool _running = false;
  bool _disposed = false;
  Timer? _retryTimer;

  // Referencias a los providers existentes (no se modifican sus contratos)
  LicenseProvider? _licenseProvider;
  EdsProvider? _edsProvider;
  SessionProvider? _sessionProvider;
  StatusPumpProvider? _pumpProvider;
  VoidCallback? _onNavigateHome;
  VoidCallback? _onNavigateLicense;

  BootPhase get phase => _phase;
  BootStepState get serverState => _serverState;
  BootStepState get licenseState => _licenseState;
  BootStepState get stationState => _stationState;

  String get headline => _headline;
  String get detail => _detail;
  String? get errorMessage => _errorMessage;
  int get connectionAttempts => _connectionAttempts;
  String get edsName => _edsName;
  int get activeFacesCount => _activeFacesCount;
  String get serverEndpoint => '${AppEnv.hostConsultas}:${AppEnv.portConsultas}';

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  /// Arranca la secuencia completa enlazada a los providers reales.
  Future<void> start({
    required LicenseProvider licenseProvider,
    required EdsProvider edsProvider,
    required SessionProvider sessionProvider,
    required StatusPumpProvider pumpProvider,
    required VoidCallback onNavigateHome,
    required VoidCallback onNavigateLicense,
  }) async {
    _licenseProvider = licenseProvider;
    _edsProvider = edsProvider;
    _sessionProvider = sessionProvider;
    _pumpProvider = pumpProvider;
    _onNavigateHome = onNavigateHome;
    _onNavigateLicense = onNavigateLicense;

    // Fase 1 – Despertar (breve pausa de presentación mientras se monta el stage)
    _phase = BootPhase.waking;
    _headline = 'TERPEL POS';
    _detail = 'Inicializando entorno operativo';
    _safeNotify();

    await Future.delayed(const Duration(milliseconds: 750));
    if (_disposed) return;

    await runSequence();
  }

  /// Ejecuta (o reintenta) las validaciones reales en orden estricto.
  Future<void> runSequence() async {
    if (_running || _disposed) return;
    _running = true;
    _retryTimer?.cancel();
    _errorMessage = null;

    // ── FASE 2: CONEXIÓN CON SERVIDOR LOCAL ──
    _phase = BootPhase.connecting;
    _serverState = BootStepState.running;
    _licenseState = BootStepState.pending;
    _stationState = BootStepState.pending;
    _headline = 'Conectando con el servidor local';
    _detail = serverEndpoint;
    _safeNotify();

    final serverOk = await _verifyLocalServer();
    if (_disposed) return;

    if (!serverOk) {
      _connectionAttempts++;
      _phase = BootPhase.connectionError;
      _serverState = BootStepState.error;
      _headline = 'Sin conexión con el servidor local';
      _detail = 'No se recibió respuesta en $serverEndpoint';
      _errorMessage =
          'Verifique que el servicio local esté activo. Reintento automático #$_connectionAttempts en 3 s.';
      _running = false;
      _safeNotify();

      _retryTimer = Timer(const Duration(seconds: 3), runSequence);
      return;
    }

    _serverState = BootStepState.completed;
    _detail = 'Conexión establecida con $serverEndpoint';
    _safeNotify();
    await Future.delayed(const Duration(milliseconds: 420));
    if (_disposed) return;

    // ── FASE 3: SEGURIDAD Y LICENCIA ──
    _phase = BootPhase.verifyingLicense;
    _licenseState = BootStepState.running;
    _headline = 'Verificando licencia';
    _detail = 'Validando autorización del equipo';
    _safeNotify();

    try {
      await _licenseProvider!.checkLicense();
    } catch (_) {
      // LicenseProvider maneja su propio estado de error
    }
    if (_disposed) return;

    if (!_licenseProvider!.isLicensed) {
      // Si falló la red justo en este paso, tratar como error de conexión reintentable
      if (_licenseProvider!.sinConexionBackend) {
        _connectionAttempts++;
        _phase = BootPhase.connectionError;
        _licenseState = BootStepState.error;
        _headline = 'Error verificando licencia';
        _detail = 'Se perdió comunicación con $serverEndpoint';
        _errorMessage = 'Reintentando conexión automáticamente en 3 s.';
        _running = false;
        _safeNotify();
        _retryTimer = Timer(const Duration(seconds: 3), runSequence);
        return;
      }

      _phase = BootPhase.needsLicense;
      _licenseState = BootStepState.error;
      _headline = 'Activación requerida';
      _detail = 'Este equipo requiere código de licencia de la HO';
      _running = false;
      _safeNotify();

      await Future.delayed(const Duration(milliseconds: 700));
      if (!_disposed) _onNavigateLicense?.call();
      return;
    }

    _licenseState = BootStepState.completed;
    _detail = 'Licencia autorizada y vigente';
    _safeNotify();
    await Future.delayed(const Duration(milliseconds: 420));
    if (_disposed) return;

    // ── FASE 4: SINCRONIZACIÓN DE LA ESTACIÓN ──
    _phase = BootPhase.syncingStation;
    _stationState = BootStepState.running;
    _headline = 'Cargando datos de la estación';
    _detail = 'Sincronizando EDS, turno activo y surtidores';
    _safeNotify();

    await Future.wait([
      _edsProvider!.cargar(),
      _sessionProvider!.inicializar(),
      _pumpProvider!.cargarCarasConfiguradas(),
      Future.delayed(const Duration(milliseconds: 650)),
    ]);
    if (_disposed) return;

    _edsName = _edsProvider!.nombre.trim();
    _activeFacesCount = _pumpProvider!.carasConfiguradas.length;
    _stationState = BootStepState.completed;

    // ── FASE 5: PREPARACIÓN DEL ENTORNO ──
    _phase = BootPhase.preparing;
    _headline = 'Preparando tu entorno de trabajo';
    _detail = _edsName.isNotEmpty
        ? '$_edsName · $_activeFacesCount caras configuradas'
        : '$_activeFacesCount caras configuradas';
    _safeNotify();

    await Future.delayed(const Duration(milliseconds: 600));
    if (_disposed) return;

    // ── FASE 6: SISTEMA LISTO ──
    _phase = BootPhase.ready;
    _headline = '¡Tu estación está lista!';
    _detail = _edsName.isNotEmpty ? _edsName : 'Terpel POS operativo';
    _running = false;
    _safeNotify();

    await Future.delayed(const Duration(milliseconds: 650));
    if (!_disposed) _onNavigateHome?.call();
  }

  /// Pausa el temporizador automático mientras el usuario edita la IP del servidor.
  void pauseAutoRetry() {
    _retryTimer?.cancel();
  }

  /// Actualiza la IP del servidor POS en caliente, reconecta sockets y reintenta.
  Future<void> updateServerHost(String? rawHost) async {
    _retryTimer?.cancel();
    await AppEnv.setServerHost(rawHost);
    _connectionAttempts = 0;

    // Reconectar StatusPump (Flask :5000) y WebSocket de notificaciones (:8020)
    _pumpProvider?.initialize(
      host: AppEnv.urlFlask,
      port: AppEnv.portFlask,
    );
    NotificationWebSocketService().connect(
      host: AppEnv.hostConsultas,
      port: AppEnv.portConsultas,
    );

    _running = false;
    _safeNotify();
    await runSequence();
  }

  Future<bool> _verifyLocalServer() async {
    try {
      final uri = Uri.parse('${AppEnv.urlConsultas}/');
      final response = await http.get(uri).timeout(const Duration(seconds: 3));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    super.dispose();
  }
}
