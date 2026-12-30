import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/services/api_consultas_service.dart';
import '../../../../core/services/notification_websocket_service.dart';
import 'datafono_fintech_components.dart';

/// Resultado devuelto por [DatafonoTefDialog] al finalizar la operación TEF.
class DatafonoTefResult {
  final bool aprobado;
  final String tefId;
  final String autorizacion;
  final String franquicia;
  final String ultimosDigitos;
  final String mensaje;
  final bool fueContingencia;

  const DatafonoTefResult({
    required this.aprobado,
    required this.tefId,
    this.autorizacion = '',
    this.franquicia = '',
    this.ultimosDigitos = '',
    this.mensaje = '',
    this.fueContingencia = false,
  });
}

enum _TefStep {
  modalidad,
  enviando,
  esperandoOnline,
  contingenciaQr,
  resultado,
}

/// Módulo especial de Datáfono Credibanco TEF para Terpel POS.
/// Soporta:
/// - Pago Único y Pago Mixto (dividir el total entre varias tarjetas)
/// - Modo Online (envía a ms-pos-payment-service :8090 y espera resultado WS :8091/MQTT)
/// - Modo Sin Internet / Contingencia QR (renderiza QR cifrado para escaneo en NEXGO N86
///   y confirma ACEPTADA/CANCELADA vía :8090)
class DatafonoTefDialog extends StatefulWidget {
  final int cara;
  final int movimientoId;
  final double totalVenta;
  final String producto;
  final double galones;
  final String businessType; // COMBUSTIBLE | CANASTILLA | KIOSCO

  const DatafonoTefDialog({
    super.key,
    required this.cara,
    required this.movimientoId,
    required this.totalVenta,
    this.producto = '',
    this.galones = 0.0,
    this.businessType = 'COMBUSTIBLE',
  });

  static Future<DatafonoTefResult?> show(
    BuildContext context, {
    required int cara,
    required int movimientoId,
    required double totalVenta,
    String producto = '',
    double galones = 0.0,
    String businessType = 'COMBUSTIBLE',
  }) {
    return showDialog<DatafonoTefResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DatafonoTefDialog(
        cara: cara,
        movimientoId: movimientoId,
        totalVenta: totalVenta,
        producto: producto,
        galones: galones,
        businessType: businessType,
      ),
    );
  }

  @override
  State<DatafonoTefDialog> createState() => _DatafonoTefDialogState();
}

class _DatafonoTefDialogState extends State<DatafonoTefDialog> {
  final ApiConsultasService _api = ApiConsultasService();
  final NumberFormat _fmtMoney =
      NumberFormat.currency(locale: 'es_CO', symbol: r'$ ', decimalDigits: 0);

  _TefStep _step = _TefStep.modalidad;

  // Conectividad
  bool _verificandoRed = true;
  bool _hayInternet = true;
  bool _paymentServiceOk = true;

  // Selector de datáfono desde PostgreSQL (habilitado solo si hay > 1 terminal)
  List<Map<String, dynamic>> _terminales = [];
  String _terminalSeleccionado = '';

  // Modalidad: Pago Único vs Pago Mixto
  bool _esPagoMixto = false;
  final List<TextEditingController> _montosCtrls = [];
  int _campoActivoIdx = 0;

  // Estado TEF activo y protección contra envíos duplicados
  bool _enviandoSolicitud = false;
  String _tefId = '';
  String _qrContenido = '';
  int _expiredAtMs = 0;
  int _segundosRestantes = 0;
  bool _confirmandoContingencia = false;
  String? _errorMensaje;

  // Resultado final
  DatafonoTefResult? _resultado;

  Timer? _countdownTimer;
  StreamSubscription<BackendNotification>? _wsSub;

  @override
  void initState() {
    super.initState();
    _inicializarMontosMixtos();
    _consultarConectividad();
    _suscribirResultadosTef();
  }

  void _inicializarMontosMixtos() {
    for (final c in _montosCtrls) {
      c.dispose();
    }
    _montosCtrls.clear();
    final mitad = (widget.totalVenta / 2).roundToDouble();
    final resto = (widget.totalVenta - mitad).clamp(0.0, double.infinity);
    _montosCtrls.add(TextEditingController(text: mitad.toStringAsFixed(0)));
    _montosCtrls.add(TextEditingController(text: resto.toStringAsFixed(0)));
    _campoActivoIdx = 0;
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _wsSub?.cancel();
    for (final c in _montosCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _consultarConectividad() async {
    final results = await Future.wait([
      _api.getEstadoConectividadDatafono(),
      _api.getTerminalesDatafono(),
    ]);
    if (!mounted) return;
    final resRed = results[0];
    final resTerm = results[1];
    final listaTerm = (resTerm['terminales'] is List)
        ? List<Map<String, dynamic>>.from(resTerm['terminales'])
        : <Map<String, dynamic>>[];
    final defTerm = resTerm['default_terminal']?.toString() ?? '';

    setState(() {
      _verificandoRed = false;
      _hayInternet = resRed['internet'] == true;
      _paymentServiceOk = resRed['payment_service'] == true;
      _terminales = listaTerm;
      if (_terminalSeleccionado.isEmpty) {
        _terminalSeleccionado = defTerm.isNotEmpty
            ? defTerm
            : (listaTerm.isNotEmpty
                ? (listaTerm.first['codigo_terminal']?.toString() ?? '')
                : '');
      }
    });
  }

  Future<void> _mostrarSelectorDatafonos() async {
    if (_terminales.length <= 1) return;

    final elegido = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DatafonoFintechColors.surface,
        surfaceTintColor: DatafonoFintechColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.point_of_sale_rounded, color: DatafonoFintechColors.terpelRed),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Seleccionar Datáfono',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: DatafonoFintechColors.inkPrimary,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Seleccione uno de los datáfonos configurados en la estación:',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: DatafonoFintechColors.inkSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                ..._terminales.map((t) {
                  final cod = t['codigo_terminal']?.toString() ?? '';
                  final desc = t['descripcion']?.toString() ?? cod;
                  final serial = t['serial']?.toString() ?? '';
                  final selected = cod == _terminalSeleccionado;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(ctx).pop(cod),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? DatafonoFintechColors.terpelRedSoft
                              : DatafonoFintechColors.canvas,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? DatafonoFintechColors.terpelRed
                                : DatafonoFintechColors.border,
                            width: selected ? 1.6 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              selected
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              color: selected
                                  ? DatafonoFintechColors.terpelRed
                                  : DatafonoFintechColors.inkMuted,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    desc,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: DatafonoFintechColors.inkPrimary,
                                    ),
                                  ),
                                  Text(
                                    serial.isNotEmpty
                                        ? 'Terminal: $cod · Serial: $serial'
                                        : 'Terminal: $cod',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: DatafonoFintechColors.inkSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text(
              'CERRAR',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (!mounted || elegido == null || elegido.trim().isEmpty) return;
    setState(() => _terminalSeleccionado = elegido.trim());
  }

  void _suscribirResultadosTef() {
    _wsSub = NotificationWebSocketService().notificationStream.listen((notif) {
      if (!mounted) return;
      if (notif.type != 'tef_result') return;

      final raw = notif.rawData;
      final incomingTefId = raw['tef_id']?.toString() ?? '';
      if (_tefId.isNotEmpty && incomingTefId.isNotEmpty && incomingTefId != _tefId) {
        return;
      }
      if (_step != _TefStep.esperandoOnline && _step != _TefStep.contingenciaQr) {
        return;
      }

      _countdownTimer?.cancel();
      final aprobado = raw['aprobado'] == true || notif.isSuccess;
      setState(() {
        _resultado = DatafonoTefResult(
          aprobado: aprobado,
          tefId: incomingTefId.isNotEmpty ? incomingTefId : _tefId,
          autorizacion: raw['autorizacion']?.toString() ?? '',
          franquicia: raw['franquicia']?.toString() ?? '',
          ultimosDigitos: raw['ultimos_digitos']?.toString() ?? '',
          mensaje: raw['mensaje_respuesta']?.toString() ?? notif.message,
          fueContingencia: _step == _TefStep.contingenciaQr,
        );
        _step = _TefStep.resultado;
      });
    });
  }

  double get _sumaMixta {
    double sum = 0;
    for (final c in _montosCtrls) {
      final cleaned = c.text.replaceAll(RegExp(r'[^0-9.]'), '');
      sum += double.tryParse(cleaned) ?? 0;
    }
    return sum;
  }

  double get _restanteMixto => widget.totalVenta - _sumaMixta;

  bool get _cuadreValido {
    if (!_esPagoMixto) return widget.totalVenta > 0;
    return _restanteMixto.abs() < 1.0 &&
        _montosCtrls.every((c) {
          final v = double.tryParse(c.text.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;
          return v > 0;
        });
  }

  bool get _puedeEnviar =>
      _cuadreValido && !_enviandoSolicitud && !_verificandoRed && _paymentServiceOk;

  Future<void> _enviarADatafono() async {
    if (_enviandoSolicitud) return;
    if (!_cuadreValido) {
      setState(() => _errorMensaje = 'El total asignado debe coincidir con el valor de la venta.');
      return;
    }

    final montos = _esPagoMixto
        ? _montosCtrls
            .map((c) => double.tryParse(c.text.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0.0)
            .where((v) => v > 0)
            .toList()
        : <double>[widget.totalVenta];

    setState(() {
      _enviandoSolicitud = true;
      _errorMensaje = null;
      _step = _TefStep.enviando;
    });

    final res = await _api.crearTefDatafono(
      cara: widget.cara,
      movimientoId: widget.movimientoId,
      monto: widget.totalVenta,
      montosDetallePago: montos,
      producto: widget.producto,
      galones: widget.galones,
      businessType: widget.businessType,
      forzarContingencia: !_hayInternet,
      terminalId: _terminalSeleccionado.isNotEmpty ? _terminalSeleccionado : null,
    );

    if (!mounted) return;

    if (res['exito'] == true) {
      final tefId = res['tef_id']?.toString() ?? '';
      final isCont = res['is_contingencia'] == true;
      final qr = res['qr_contenido']?.toString() ?? '';
      final expiredAt = (res['expired_at'] is int)
          ? res['expired_at'] as int
          : DateTime.now().add(const Duration(minutes: 4)).millisecondsSinceEpoch;

      setState(() {
        _enviandoSolicitud = false;
        _tefId = tefId;
        _qrContenido = qr;
        _expiredAtMs = expiredAt > 0
            ? expiredAt
            : DateTime.now().add(const Duration(minutes: 4)).millisecondsSinceEpoch;
        _step = isCont ? _TefStep.contingenciaQr : _TefStep.esperandoOnline;
      });
      _iniciarCronometro();
    } else {
      setState(() {
        _enviandoSolicitud = false;
        _step = _TefStep.modalidad;
        _errorMensaje = res['mensaje']?.toString() ?? 'No se pudo iniciar la transacción TEF';
      });
    }
  }

  void _iniciarCronometro() {
    _countdownTimer?.cancel();
    _actualizarSegundos();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _actualizarSegundos();
      if (_segundosRestantes <= 0) {
        _countdownTimer?.cancel();
        if (_step == _TefStep.contingenciaQr) {
          _confirmarContingencia('CANCELADA');
        } else if (_step == _TefStep.esperandoOnline) {
          setState(() {
            _resultado = DatafonoTefResult(
              aprobado: false,
              tefId: _tefId,
              mensaje: 'Tiempo de espera agotado en el datáfono',
            );
            _step = _TefStep.resultado;
          });
        }
      }
    });
  }

  void _actualizarSegundos() {
    final diff = ((_expiredAtMs - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
    setState(() => _segundosRestantes = diff > 0 ? diff : 0);
  }

  Future<void> _confirmarContingencia(String accion) async {
    if (_confirmandoContingencia) return;
    setState(() => _confirmandoContingencia = true);
    _countdownTimer?.cancel();

    final res = await _api.confirmarContingenciaTef(
      tefId: _tefId,
      accion: accion,
      cara: widget.cara,
      movimientoId: widget.movimientoId,
    );

    if (!mounted) return;
    setState(() => _confirmandoContingencia = false);

    final aceptada = accion == 'ACEPTADA' && res['exito'] == true;
    setState(() {
      _resultado = DatafonoTefResult(
        aprobado: aceptada,
        tefId: _tefId,
        autorizacion: aceptada
            ? 'QR-${_tefId.length >= 8 ? _tefId.substring(0, 8).toUpperCase() : _tefId}'
            : '',
        franquicia: aceptada ? 'DATAFONO' : '',
        mensaje: res['mensaje']?.toString() ??
            (aceptada ? 'Pago en contingencia confirmado' : 'Transacción cancelada'),
        fueContingencia: true,
      );
      _step = _TefStep.resultado;
    });
  }

  void _onTeclaNumerica(String tecla) {
    if (_montosCtrls.isEmpty) return;
    final idx = _campoActivoIdx.clamp(0, _montosCtrls.length - 1);
    final ctrl = _montosCtrls[idx];
    String actual = ctrl.text.replaceAll(RegExp(r'[^0-9]'), '');

    if (tecla == 'C') {
      actual = '';
    } else if (tecla == 'BACK') {
      actual = actual.isNotEmpty ? actual.substring(0, actual.length - 1) : '';
    } else if (tecla == 'RESTANTE') {
      double sumaOtros = 0;
      for (int i = 0; i < _montosCtrls.length; i++) {
        if (i == idx) continue;
        final cleaned = _montosCtrls[i].text.replaceAll(RegExp(r'[^0-9.]'), '');
        sumaOtros += double.tryParse(cleaned) ?? 0;
      }
      final faltante = (widget.totalVenta - sumaOtros).clamp(0.0, widget.totalVenta);
      actual = faltante.round().toString();
    } else {
      if (actual == '0') actual = '';
      if (actual.length < 9) {
        actual += tecla;
      }
    }

    setState(() {
      ctrl.text = actual;
      ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
      _errorMensaje = null;
    });
  }

  String _formatTiempo(int seg) {
    final m = (seg ~/ 60).toString().padLeft(2, '0');
    final s = (seg % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final bool isWide = size.width >= 760;
    final bool isCompact = size.width < 520;
    final bool useTwoColumns = isWide && _esPagoMixto && _step == _TefStep.modalidad;
    final double maxW = useTwoColumns
        ? 840.0
        : (isCompact ? size.width * 0.95 : 540.0);

    return Dialog(
      backgroundColor: DatafonoFintechColors.surface,
      surfaceTintColor: DatafonoFintechColors.surface,
      elevation: 16,
      shadowColor: Colors.black.withValues(alpha: 0.22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 24,
        vertical: isCompact ? 12 : 20,
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        constraints: BoxConstraints(
          maxWidth: maxW,
          maxHeight: size.height * 0.92,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DatafonoModalHeader(
              cara: widget.cara,
              businessType: widget.businessType,
              totalFormateado: _fmtMoney.format(widget.totalVenta),
              puedeCerrar: _step == _TefStep.modalidad && !_enviandoSolicitud,
              onCerrar: () => Navigator.of(context).pop(null),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  isCompact ? 14 : 22,
                  isCompact ? 14 : 18,
                  isCompact ? 14 : 22,
                  isCompact ? 14 : 18,
                ),
                child: _buildBody(useTwoColumns: useTwoColumns, isCompact: isCompact),
              ),
            ),
            if (_step == _TefStep.modalidad) _buildFooterActions(isCompact: isCompact),
          ],
        ),
      ),
    );
  }

  Widget _buildBody({required bool useTwoColumns, required bool isCompact}) {
    switch (_step) {
      case _TefStep.modalidad:
        return _buildModalidadStep(
          useTwoColumns: useTwoColumns,
          isCompact: isCompact,
        );
      case _TefStep.enviando:
        return _buildEnviandoStep();
      case _TefStep.esperandoOnline:
        return _buildEsperandoOnlineStep();
      case _TefStep.contingenciaQr:
        return _buildContingenciaQrStep();
      case _TefStep.resultado:
        return _buildResultadoStep();
    }
  }

  Widget _buildModalidadStep({required bool useTwoColumns, required bool isCompact}) {
    final bool usarQr = !_verificandoRed && !_hayInternet;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DatafonoConnectionBanner(
          verificandoRed: _verificandoRed,
          hayInternet: _hayInternet,
          paymentServiceOk: _paymentServiceOk,
          terminalSeleccionado: _terminalSeleccionado,
          cantidadTerminales: _terminales.length,
          onSeleccionarTerminal: _mostrarSelectorDatafonos,
        ),
        const SizedBox(height: 14),
        DatafonoModeSegmentedSelector(
          esPagoMixto: _esPagoMixto,
          onChanged: (mixto) => setState(() {
            _esPagoMixto = mixto;
            _errorMensaje = null;
          }),
        ),
        const SizedBox(height: 16),
        if (!_esPagoMixto)
          _buildPagoUnicoCard(usarQr: usarQr)
        else if (useTwoColumns)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 11,
                child: _buildMixtoLeftColumn(),
              ),
              const SizedBox(width: 18),
              Expanded(
                flex: 9,
                child: DatafonoNumericKeypad(
                  onKeyTap: _onTeclaNumerica,
                  tarjetaActivaNumero: _campoActivoIdx + 1,
                ),
              ),
            ],
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildMixtoLeftColumn(),
              const SizedBox(height: 12),
              DatafonoNumericKeypad(
                onKeyTap: _onTeclaNumerica,
                tarjetaActivaNumero: _campoActivoIdx + 1,
                compact: isCompact,
              ),
            ],
          ),
        if (_errorMensaje != null) ...[
          const SizedBox(height: 14),
          DatafonoProviderAlertBanner(message: _errorMensaje!),
        ],
      ],
    );
  }

  Widget _buildPagoUnicoCard({required bool usarQr}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      decoration: BoxDecoration(
        color: DatafonoFintechColors.canvas,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: DatafonoFintechColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: DatafonoFintechColors.terpelRedSoft,
              shape: BoxShape.circle,
              border: Border.all(color: DatafonoFintechColors.terpelRedBorder),
            ),
            child: Icon(
              usarQr ? Icons.qr_code_2_rounded : Icons.contactless_rounded,
              size: 28,
              color: DatafonoFintechColors.terpelRed,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'VALOR A COBRAR',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: DatafonoFintechColors.inkMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _fmtMoney.format(widget.totalVenta),
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w900,
              color: DatafonoFintechColors.inkPrimary,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            usarQr
                ? 'Sin conexión a internet. Se generará un código QR cifrado para contingencia.'
                : 'El cobro completo se enviará directamente al datáfono Credibanco de la isla.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: DatafonoFintechColors.inkSecondary,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMixtoLeftColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < _montosCtrls.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DatafonoMixtoCardItem(
              index: i,
              controller: _montosCtrls[i],
              isActive: _campoActivoIdx == i,
              puedeEliminar: _montosCtrls.length > 2,
              onTap: () => setState(() => _campoActivoIdx = i),
              onChanged: (_) => setState(() {
                _campoActivoIdx = i;
                _errorMensaje = null;
              }),
              onEliminar: _montosCtrls.length > 2
                  ? () {
                      setState(() {
                        _montosCtrls.removeAt(i).dispose();
                        if (_campoActivoIdx >= _montosCtrls.length) {
                          _campoActivoIdx = _montosCtrls.length - 1;
                        }
                      });
                    }
                  : null,
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: _montosCtrls.length < 4
                  ? () => setState(() {
                        _montosCtrls.add(TextEditingController(text: '0'));
                        _campoActivoIdx = _montosCtrls.length - 1;
                      })
                  : null,
              icon: const Icon(Icons.add_circle_outline_rounded, size: 17),
              label: const Text(
                'Agregar tarjeta',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              style: TextButton.styleFrom(
                foregroundColor: DatafonoFintechColors.inkPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
            ),
            TextButton.icon(
              onPressed: () => _onTeclaNumerica('RESTANTE'),
              icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
              label: Text(
                'Completar Tarjeta ${_campoActivoIdx + 1}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              style: TextButton.styleFrom(
                foregroundColor: DatafonoFintechColors.terpelRed,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        DatafonoCuadreSummaryCard(
          totalOperacion: widget.totalVenta,
          totalAsignado: _sumaMixta,
          diferencia: _restanteMixto,
          cuadreValido: _cuadreValido,
          fmtMoney: _fmtMoney,
        ),
      ],
    );
  }

  Widget _buildFooterActions({required bool isCompact}) {
    final bool usarQr = !_verificandoRed && !_hayInternet;

    return Container(
      padding: EdgeInsets.fromLTRB(
        isCompact ? 14 : 22,
        12,
        isCompact ? 14 : 22,
        isCompact ? 14 : 18,
      ),
      decoration: const BoxDecoration(
        color: DatafonoFintechColors.surface,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
        border: Border(
          top: BorderSide(color: DatafonoFintechColors.border, width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 1,
            child: OutlinedButton(
              onPressed: _enviandoSolicitud
                  ? null
                  : () => Navigator.of(context).pop(null),
              style: OutlinedButton.styleFrom(
                foregroundColor: DatafonoFintechColors.inkSecondary,
                side: const BorderSide(color: DatafonoFintechColors.borderStrong),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'CANCELAR',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              onPressed: _puedeEnviar ? _enviarADatafono : null,
              icon: _enviandoSolicitud
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      usarQr ? Icons.qr_code_2_rounded : Icons.send_rounded,
                      size: 18,
                    ),
              label: Text(
                usarQr ? 'GENERAR QR CONTINGENCIA' : 'ENVIAR AL DATÁFONO',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  letterSpacing: 0.3,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: DatafonoFintechColors.terpelRed,
                foregroundColor: Colors.white,
                disabledBackgroundColor: DatafonoFintechColors.border,
                disabledForegroundColor: DatafonoFintechColors.inkMuted,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEnviandoStep() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 12),
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: DatafonoFintechColors.terpelRedSoft,
              shape: BoxShape.circle,
              border: Border.all(color: DatafonoFintechColors.terpelRedBorder),
            ),
            child: const Center(
              child: SizedBox(
                width: 34,
                height: 34,
                child: CircularProgressIndicator(
                  color: DatafonoFintechColors.terpelRed,
                  strokeWidth: 3.2,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Procesando transacción...',
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: DatafonoFintechColors.inkPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _terminalSeleccionado.isNotEmpty
                ? 'Enviando solicitud al terminal $_terminalSeleccionado'
                : 'Conectando con el datáfono Credibanco',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: DatafonoFintechColors.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEsperandoOnlineStep() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        children: [
          Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              color: DatafonoFintechColors.terpelRedSoft,
              shape: BoxShape.circle,
              border: Border.all(color: DatafonoFintechColors.terpelRedBorder),
            ),
            child: const Center(
              child: SizedBox(
                width: 40,
                height: 40,
                child: CircularProgressIndicator(
                  color: DatafonoFintechColors.terpelRed,
                  strokeWidth: 3.4,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Esperando respuesta del datáfono',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: DatafonoFintechColors.inkPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Indique al cliente que acerque, inserte o deslice la tarjeta en el datáfono Credibanco.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: DatafonoFintechColors.inkSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: DatafonoFintechColors.canvas,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: DatafonoFintechColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.timer_outlined,
                  size: 18,
                  color: DatafonoFintechColors.terpelRed,
                ),
                const SizedBox(width: 8),
                Text(
                  'Tiempo restante: ${_formatTiempo(_segundosRestantes)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: DatafonoFintechColors.inkPrimary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'TEF: $_tefId',
            style: const TextStyle(
              fontSize: 11.5,
              color: DatafonoFintechColors.inkMuted,
            ),
          ),
          const SizedBox(height: 18),
          OutlinedButton(
            onPressed: () {
              _countdownTimer?.cancel();
              Navigator.of(context).pop(null);
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: DatafonoFintechColors.inkSecondary,
              side: const BorderSide(color: DatafonoFintechColors.borderStrong),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Cancelar espera',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContingenciaQrStep() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: DatafonoFintechColors.warningSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: DatafonoFintechColors.warningBorder),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.qr_code_scanner_rounded, size: 18, color: Color(0xFF9A3412)),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'SIN INTERNET · ESCANEE EL CÓDIGO CON EL DATÁFONO',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF9A3412),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: DatafonoFintechColors.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: _qrContenido.isNotEmpty
              ? QrImageView(
                  data: _qrContenido,
                  version: QrVersions.auto,
                  size: 210,
                  backgroundColor: Colors.white,
                )
              : const SizedBox(
                  width: 210,
                  height: 210,
                  child: Center(child: Text('No se recibió QR de contingencia')),
                ),
        ),
        const SizedBox(height: 12),
        Text(
          'Vence en ${_formatTiempo(_segundosRestantes)}',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: DatafonoFintechColors.inkPrimary,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'TEF: $_tefId',
          style: const TextStyle(fontSize: 11.5, color: DatafonoFintechColors.inkMuted),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _confirmandoContingencia
                    ? null
                    : () => _confirmarContingencia('CANCELADA'),
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('CANCELADO', style: TextStyle(fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: DatafonoFintechColors.terpelRed,
                  side: const BorderSide(color: DatafonoFintechColors.terpelRed),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: (_confirmandoContingencia || _qrContenido.isEmpty)
                    ? null
                    : () => _confirmarContingencia('ACEPTADA'),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('ACEPTADO', style: TextStyle(fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: DatafonoFintechColors.success,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildResultadoStep() {
    final res = _resultado!;
    final bool ok = res.aprobado;
    final Color accent = ok ? DatafonoFintechColors.success : DatafonoFintechColors.danger;
    final Color softBg = ok ? DatafonoFintechColors.successSoft : DatafonoFintechColors.dangerSoft;
    final Color border = ok ? DatafonoFintechColors.successBorder : DatafonoFintechColors.dangerBorder;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Container(
            width: 74,
            height: 74,
            decoration: BoxDecoration(
              color: softBg,
              shape: BoxShape.circle,
              border: Border.all(color: border),
            ),
            child: Icon(
              ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
              size: 44,
              color: accent,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            ok ? 'Transacción aprobada' : 'Transacción rechazada',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              color: accent,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: DatafonoFintechColors.canvas,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: DatafonoFintechColors.border),
            ),
            child: Column(
              children: [
                Text(
                  res.mensaje,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: DatafonoFintechColors.inkPrimary,
                  ),
                ),
                if (ok && (res.franquicia.isNotEmpty || res.autorizacion.isNotEmpty)) ...[
                  const SizedBox(height: 8),
                  Text(
                    [
                      if (res.franquicia.isNotEmpty) res.franquicia,
                      if (res.ultimosDigitos.isNotEmpty) '****${res.ultimosDigitos}',
                      if (res.autorizacion.isNotEmpty) 'Auth: ${res.autorizacion}',
                    ].join('  ·  '),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: DatafonoFintechColors.inkSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              if (!ok)
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() {
                      _step = _TefStep.modalidad;
                      _resultado = null;
                    }),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: DatafonoFintechColors.inkPrimary,
                      side: const BorderSide(color: DatafonoFintechColors.borderStrong),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('REINTENTAR', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              if (!ok) const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(res),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ok
                        ? DatafonoFintechColors.success
                        : DatafonoFintechColors.inkPrimary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    ok ? 'CONTINUAR' : 'CERRAR',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
