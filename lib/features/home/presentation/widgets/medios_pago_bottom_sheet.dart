import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/top_notification.dart';
import '../../../../core/services/api_consultas_service.dart';
import '../../../../core/services/payment_websocket_service.dart';
import '../../../datafono/presentation/widgets/datafono_tef_dialog.dart';
import '../../../status_pump/presentation/providers/status_pump_provider.dart';
import '../../../status_pump/domain/entities/surtidor_estado.dart';

/// Función reutilizable para mostrar el bottom sheet de medios de pago.
/// Si el promotor intenta cerrarlo por error (tocando fuera o deslizando),
/// muestra una confirmación Sí / No para evitar dejar ventas mal cobradas.
void showMediosPagoBottomSheet(BuildContext context, SurtidorEstado surtidor) {
  final pumpProvider = context.read<StatusPumpProvider>();
  pumpProvider.pausarExpiracion(surtidor.cara);

  showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => MediosPagoBottomSheet(surtidor: surtidor),
  ).then((guardado) async {
    if (guardado == true || !context.mounted) {
      pumpProvider.reanudarExpiracion(surtidor.cara);
      return;
    }

    final confirmarSalir = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700, size: 30),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                '¿Dejar en EFECTIVO?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: Text(
          'No seleccionaste otro medio de pago para la Cara ${surtidor.cara}.\n\n'
          'Si sales ahora, la venta se cerrará en EFECTIVO y no podrás modificarlo desde pista.',
          style: const TextStyle(fontSize: 14.5, height: 1.35),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(dialogCtx, false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.terpeRed,
                      side: const BorderSide(color: AppTheme.terpeRed, width: 1.6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('NO, VOLVER', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(dialogCtx, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.terpeRed,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('SÍ, DEJAR ASÍ', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (!context.mounted) {
      pumpProvider.reanudarExpiracion(surtidor.cara);
      return;
    }
    if (confirmarSalir != true) {
      // El promotor tocó "NO, VOLVER" -> reabrir el selector manteniendo el contador congelado
      showMediosPagoBottomSheet(context, surtidor);
      return;
    }

    pumpProvider.reanudarExpiracion(surtidor.cara);
    TopNotification.show(
      context,
      message: 'Venta cerrada en EFECTIVO',
      subtitle: 'Cara ${surtidor.cara} • Registro completado',
      type: NotificationType.warning,
      duration: const Duration(seconds: 4),
    );
  });
}

// ============================================================
// BOTTOM SHEET COMPACTO DE MEDIOS DE PAGO
// ============================================================
// Maneja: EFECTIVO, TARJETA, GOPASS (con placas), APP TERPEL (con QR),
// y cualquier otro medio de pago configurado en la BD.
// ============================================================

class MediosPagoBottomSheet extends StatefulWidget {
  final SurtidorEstado surtidor;

  const MediosPagoBottomSheet({super.key, required this.surtidor});

  @override
  State<MediosPagoBottomSheet> createState() => _MediosPagoBottomSheetState();
}

class _MediosPagoBottomSheetState extends State<MediosPagoBottomSheet> {
  final ApiConsultasService _apiService = ApiConsultasService();
  List<MedioPagoConsulta> _medios = [];
  bool _isLoading = true;
  MedioPagoConsulta? _seleccionado;
  bool _guardando = false;

  // GOPASS - Estado de placas
  bool _esGopass = false;
  bool _cargandoPlacas = false;
  List<PlacaGopass> _placas = [];
  PlacaGopass? _placaSeleccionada;
  String? _errorPlacas;
  
  // APP TERPEL
  bool _esAppTerpel = false;

  // Voucher asociado a la venta (ej. UUID de Predeterminado)
  String? _voucher;

  @override
  void initState() {
    super.initState();
    _cargarMedios();
  }

  Future<void> _cargarMedios() async {
    final results = await Future.wait([
      _apiService.getMediosPago(traerEfectivo: true),
      _apiService.getVentaActivaPorCara(widget.surtidor.cara),
    ]);
    final rawMedios = results[0] as List<MedioPagoConsulta>;
    final ventaActiva = results[1] as VentaActivaCara;
    // Deduplicar por nombre normalizado (evita mostrar APP TERPEL dos veces)
    final vistos = <String>{};
    final medios = <MedioPagoConsulta>[];
    for (final m in rawMedios) {
      final key = m.nombre.trim().toUpperCase();
      if (vistos.add(key)) {
        medios.add(m);
      }
    }
    if (!mounted) return;
    setState(() {
      _medios = medios;
      _voucher = (ventaActiva.voucher != null && ventaActiva.voucher!.trim().isNotEmpty)
          ? ventaActiva.voucher!.trim()
          : null;
      _seleccionado = medios.firstWhere(
        (m) => m.nombre.toUpperCase().contains('EFECTIVO'),
        orElse: () => medios.isNotEmpty ? medios.first : MedioPagoConsulta(id: 1, codigo: '01', nombre: 'EFECTIVO', codigoDian: 10, requiereVoucher: false),
      );
      _isLoading = false;
    });
  }

  bool _esMedioFrecuente(MedioPagoConsulta medio) {
    final n = medio.nombre.toUpperCase();
    return n.contains('EFECTIVO') ||
        n.contains('DATAFONO') ||
        n.contains('APP TERPEL') ||
        n.contains('APPTERPEL') ||
        n.contains('GOPASS') ||
        n.contains('TRANSFER') ||
        n.contains('CREDITO');
  }

  // ============================================================
  // Selección de medio de pago
  // ============================================================

  /// Seleccionar un medio de pago. Si es GOPASS, iniciar consulta de placas.
  /// Si es APP TERPEL, mostrar sección con instrucciones QR.
  void _seleccionarMedio(MedioPagoConsulta medio) {
    final nombre = medio.nombre.toUpperCase();
    final esGopass = nombre.contains('GOPASS');
    final esAppTerpel = nombre.contains('APP TERPEL') || nombre.contains('APPTERPEL');
    
    setState(() {
      _seleccionado = medio;
      _esGopass = esGopass;
      _esAppTerpel = esAppTerpel;
      
      if (!esGopass) {
        _placas = [];
        _placaSeleccionada = null;
        _errorPlacas = null;
        _cargandoPlacas = false;
      }
    });
    
    if (esGopass && _placas.isEmpty && !_cargandoPlacas) {
      _consultarPlacas();
    }
  }

  // ============================================================
  // GOPASS - Consulta de placas
  // ============================================================

  Future<void> _consultarPlacas() async {
    setState(() {
      _cargandoPlacas = true;
      _errorPlacas = null;
      _placaSeleccionada = null;
    });
    
    final response = await _apiService.consultarPlacasGoPass(
      cara: widget.surtidor.cara,
    );
    
    if (!mounted) return;
    
    setState(() {
      _cargandoPlacas = false;
      if (response.success) {
        _placas = response.placas;
        if (_placas.isEmpty) {
          _errorPlacas = 'No se encontraron placas para esta cara';
        }
      } else {
        _errorPlacas = response.message;
        _placas = [];
      }
    });
  }

  // ============================================================
  // Validaciones y texto del botón
  // ============================================================

  bool get _puedeGuardar {
    if (_guardando || _seleccionado == null) return false;
    if (_esGopass && _placaSeleccionada == null) return false;
    return true;
  }

  String get _textoBotonGuardar {
    if (_guardando) return 'GUARDANDO...';
    if (_seleccionado == null) return 'SELECCIONE UN MEDIO';
    if (_esGopass) {
      if (_placaSeleccionada != null) {
        return 'GUARDAR GOPASS - ${_placaSeleccionada!.placa}';
      }
      return 'SELECCIONE UNA PLACA';
    }
    if (_esAppTerpel) {
      return 'CONFIRMAR APP TERPEL';
    }
    return 'GUARDAR ${_seleccionado!.nombre}';
  }

  // ============================================================
  // Guardar medio de pago
  // ============================================================

  Future<void> _guardar() async {
    if (!_puedeGuardar) return;
    
    // Módulo especial DATÁFONO CREDIBANCO (Online vía :8090/:8091 o Contingencia QR sin internet)
    final esDatafono = _seleccionado!.id == 155 ||
        _seleccionado!.nombre.toUpperCase().contains('DATAFONO');
    if (esDatafono) {
      final pumpProvider = context.read<StatusPumpProvider>();
      final surtidorActual =
          pumpProvider.getSurtidor(widget.surtidor.cara) ?? widget.surtidor;

      // Si la venta sigue despachando, NO abrir aún el diálogo de datáfono:
      // se guarda en ventas_curso y el diálogo se abrirá automáticamente al finalizar el despacho
      // con el monto definitivo.
      if (!surtidorActual.esFinDespacho) {
        setState(() => _guardando = true);
        final response = await _apiService.guardarMedioVentaCurso(
          cara: surtidorActual.cara,
          medioPagoId: _seleccionado!.id,
          descripcion: _seleccionado!.nombre,
        );
        if (!mounted) return;
        setState(() => _guardando = false);

        if (response.success) {
          pumpProvider.marcarDatafonoPendiente(surtidorActual.cara);
          Navigator.pop(context, true);
          TopNotification.show(
            context,
            message: 'DATÁFONO asignado • Cara ${surtidorActual.cara}',
            subtitle: 'El cobro en datáfono se abrirá al finalizar el despacho',
            type: NotificationType.info,
            duration: const Duration(seconds: 4),
          );
        } else {
          TopNotification.show(
            context,
            message: response.message.isNotEmpty
                ? response.message
                : 'No se pudo asignar Datáfono a la venta en curso',
            type: NotificationType.error,
            duration: const Duration(seconds: 4),
          );
        }
        return;
      }

      // Venta finalizada (monto definitivo) -> abrir diálogo TEF de inmediato
      pumpProvider.consumirDatafonoPendiente(surtidorActual.cara);
      int movId = surtidorActual.idMovimiento;
      if (movId <= 0) {
        final activa = await _apiService.getVentaActivaPorCara(surtidorActual.cara);
        movId = activa.movimientoId ?? 0;
      }
      if (!mounted) return;
      final tefRes = await DatafonoTefDialog.show(
        context,
        cara: surtidorActual.cara,
        movimientoId: movId,
        totalVenta: surtidorActual.monto,
        producto: surtidorActual.producto,
        galones: surtidorActual.volumen,
        businessType: 'COMBUSTIBLE',
      );
      if (!mounted) return;
      if (tefRes == null || !tefRes.aprobado) {
        return;
      }
      // TEF aprobado (online o contingencia QR): ya quedó persistido en backend
      // Bloquear edición de medio de pago para esta cara
      pumpProvider.marcarDatafonoAprobado(surtidorActual.cara);
      Navigator.pop(context, true);
      TopNotification.show(
        context,
        message: tefRes.fueContingencia
            ? 'Datáfono confirmado (Contingencia QR)'
            : 'Pago Datáfono aprobado',
        subtitle: tefRes.autorizacion.isNotEmpty
            ? '${tefRes.franquicia.isNotEmpty ? '${tefRes.franquicia} • ' : ''}Auth ${tefRes.autorizacion}'
            : tefRes.mensaje,
        type: NotificationType.success,
        duration: const Duration(seconds: 4),
      );
      return;
    }

    // Confirmación GOPASS
    if (_esGopass && _placaSeleccionada != null) {
      final confirmar = await _confirmarGopass();
      if (confirmar != true) return;
    }
    
    // Confirmación APP TERPEL
    if (_esAppTerpel) {
      final confirmar = await _confirmarAppTerpel();
      if (confirmar != true) return;
    }
    
    setState(() => _guardando = true);

    final surtidorVivo = context.read<StatusPumpProvider>().getSurtidor(widget.surtidor.cara) ?? widget.surtidor;

    // Si la venta ya terminó (Fin despacho), ya está en ct_movimientos -> actualizar medio definitivo en BD
    if (surtidorVivo.esFinDespacho && !_esAppTerpel && !_esGopass) {
      int? movId = surtidorVivo.idMovimiento > 0 ? surtidorVivo.idMovimiento : null;
      if (movId == null) {
        final activa = await _apiService.getVentaActivaPorCara(surtidorVivo.cara);
        movId = activa.movimientoId;
      }
      if (movId != null) {
        final upd = await _apiService.actualizarMediosPago(
          movimientoId: movId,
          mediosPagos: [
            MedioPagoParaGuardar(
              ctMediosPagosId: _seleccionado!.id,
              descripcion: _seleccionado!.nombre,
              valorTotal: surtidorVivo.monto,
              valorRecibido: surtidorVivo.monto,
              codigoDian: _seleccionado!.codigoDian,
            ),
          ],
        );
        if (!mounted) return;
        Navigator.pop(context, true);
        TopNotification.show(
          context,
          message: upd.success ? 'Pago guardado: ${_seleccionado!.nombre}' : upd.message,
          subtitle: upd.success ? 'Mov #$movId • \$ ${_formatNumber(surtidorVivo.monto)}' : null,
          type: upd.success ? NotificationType.success : NotificationType.error,
          duration: const Duration(seconds: 4),
        );
        return;
      }
    }

    // Venta en curso -> guardar en ventas_curso (igual que Java desde Status Pump)
    final response = await _apiService.guardarMedioVentaCurso(
      cara: widget.surtidor.cara,
      medioPagoId: _seleccionado!.id,
      descripcion: _seleccionado!.nombre,
      placa: _esGopass ? _placaSeleccionada?.placa : null,
      esGopass: _esGopass,
      esAppTerpel: _esAppTerpel,
    );
    
    if (!mounted) return;
    
    // Actualizar provider para que la tarjeta del surtidor refleje el cambio
    if (_esGopass && response.success && _placaSeleccionada != null) {
      context.read<StatusPumpProvider>().asignarPlaca(
        widget.surtidor.cara,
        _placaSeleccionada!.placa,
        clienteNombre: _placaSeleccionada!.nombreUsuario.isNotEmpty
            ? _placaSeleccionada!.nombreUsuario
            : null,
      );
    }
    
    if (_esAppTerpel && response.success) {
      context.read<StatusPumpProvider>().asignarMedioPagoEspecial(
        widget.surtidor.cara,
        'APP TERPEL',
      );
      
      // Solo guardar el medio y cerrar. El envío al orquestador se hace cuando
      // la venta termina de despachar (StatusPumpProvider emite appTerpelTerminadaStream)
      Navigator.pop(context, true);
      TopNotification.show(
        context,
        message: 'APP TERPEL asignado',
        subtitle: 'Se enviará al finalizar el despacho',
        type: NotificationType.info,
        duration: const Duration(seconds: 4),
      );
      return;
    }
    
    Navigator.pop(context, true);
    
    // Mensaje de éxito personalizado
    String mensajeExito;
    if (_esGopass && response.success) {
      mensajeExito = 'GOPASS asignado - Placa: ${_placaSeleccionada?.placa}';
    } else {
      mensajeExito = response.message;
    }
    
    TopNotification.show(
      context,
      message: mensajeExito,
      type: response.success ? NotificationType.success : NotificationType.error,
      duration: const Duration(seconds: 4),
    );
  }
  
  // ============================================================
  // APP TERPEL - Enviar al orquestador (puerto 5555) y countdown
  // ============================================================
  // Java: EnviandoMedioPago.java → POST http://localhost:5555/v1/payments/
  // Muestra diálogo con countdown mientras se espera respuesta
  
  Future<void> _enviarPagoOrquestadorYMostrarCountdown() async {
    // Obtener movimiento_id de la venta activa
    final ventaActiva = await _apiService.getVentaActivaPorCara(widget.surtidor.cara);
    
    if (!ventaActiva.found || ventaActiva.movimientoId == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('APP TERPEL asignado, pero no se encontró movimiento activo para enviar al orquestador'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    
    if (!mounted) return;
    
    // Mostrar diálogo de countdown y enviar al orquestador en paralelo
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AppTerpelCountdownDialog(
        apiService: _apiService,
        movimientoId: ventaActiva.movimientoId!,
        cara: widget.surtidor.cara,
        monto: widget.surtidor.monto,
      ),
    );
  }

  // ============================================================
  // Diálogos de confirmación
  // ============================================================

  Future<bool?> _confirmarGopass() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.directions_car, color: AppTheme.terpeRed),
            const SizedBox(width: 8),
            const Text('Confirmar GOPASS'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('¿Confirma que la placa seleccionada es:'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                color: AppTheme.terpeRed.withAlpha(15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.terpeRed, width: 2),
              ),
              child: Text(
                _placaSeleccionada!.placa,
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: AppTheme.terpeRed, letterSpacing: 3),
              ),
            ),
            if (_placaSeleccionada!.nombreUsuario.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(_placaSeleccionada!.nombreUsuario, style: TextStyle(fontSize: 14, color: Colors.grey.shade600)),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCELAR', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.terpeRed, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            child: const Text('SI, CONFIRMAR'),
          ),
        ],
      ),
    );
  }

  Future<bool?> _confirmarAppTerpel() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: const Color(0xFF6A1B9A).withAlpha(20), borderRadius: BorderRadius.circular(8)),
              child: const Icon(Icons.phone_iphone, color: Color(0xFF6A1B9A), size: 24),
            ),
            const SizedBox(width: 10),
            const Text('Confirmar APP TERPEL'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [const Color(0xFF6A1B9A).withAlpha(15), const Color(0xFF6A1B9A).withAlpha(5)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF6A1B9A).withAlpha(50)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.qr_code_2, size: 48, color: Color(0xFF6A1B9A)),
                  const SizedBox(height: 12),
                  const Text('¿Asignar APP TERPEL como medio de pago?', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  const SizedBox(height: 8),
                  Text('Cara ${widget.surtidor.cara} - \$${_formatNumber(widget.surtidor.monto)}', style: TextStyle(color: Colors.grey.shade600)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.amber.withAlpha(20), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.amber.withAlpha(80))),
              child: Row(
                children: [
                  const Icon(Icons.timer, color: Colors.amber, size: 22),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Una vez cuelgue manguera, indique al cliente que tiene 90 segundos para leer el código QR.', style: TextStyle(fontSize: 12, color: Colors.grey.shade700))),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCELAR', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6A1B9A), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            child: const Text('SI, CONFIRMAR'),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.7;
    
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40, height: 4,
              decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
            ),
            
            // Header
            _buildHeader(),
            const Divider(height: 1),
            
            // Contenido scrollable
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Medios de pago agrupados: Frecuentes arriba (táctiles grandes) + Otros / Bonos abajo
                    _isLoading
                        ? const Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator(color: AppTheme.terpeRed))
                        : _buildSeccionesMedios(),
                    if (_esGopass) _buildGopassSection(),
                    if (_esAppTerpel) _buildAppTerpelSection(),
                  ],
                ),
              ),
            ),
            
            // Botón guardar
            _buildBotonGuardar(),
            SizedBox(height: MediaQuery.of(context).padding.bottom),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // Sub-widgets del build
  // ============================================================

  Widget _buildHeader() {
    final surtidorVivo = context.watch<StatusPumpProvider>().getSurtidor(widget.surtidor.cara) ?? widget.surtidor;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: AppTheme.terpeRed.withAlpha(20), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.payments, color: AppTheme.terpeRed, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('MEDIO DE PAGO', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                Text('Cara ${surtidorVivo.cara} - ${surtidorVivo.producto}', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
              ],
            ),
          ),
          if (_voucher != null) ...[
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: _voucher!));
                TopNotification.show(
                  context,
                  message: 'Voucher copiado',
                  subtitle: _voucher!,
                  type: NotificationType.info,
                  duration: const Duration(seconds: 4),
                );
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF1D4ED8).withAlpha(18),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF1D4ED8).withAlpha(70)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.confirmation_number_outlined, size: 15, color: Color(0xFF1D4ED8)),
                    const SizedBox(width: 5),
                    Text(
                      _voucher!.length > 10 ? '${_voucher!.substring(0, 8)}…' : _voucher!,
                      style: const TextStyle(
                        color: Color(0xFF1D4ED8),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(color: AppTheme.terpeRed, borderRadius: BorderRadius.circular(10)),
            child: Text('\$ ${_formatNumber(surtidorVivo.monto)}', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildSeccionesMedios() {
    final frecuentes = _medios.where(_esMedioFrecuente).toList();
    final otros = _medios.where((m) => !_esMedioFrecuente(m)).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (frecuentes.isNotEmpty) ...[
            Text(
              'FRECUENTES',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.0,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: frecuentes.map((m) => _buildMedioChip(m, grande: true)).toList(),
            ),
          ],
          if (otros.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'OTROS MEDIOS Y BONOS',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.0,
                color: Colors.grey.shade500,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: otros.map((m) => _buildMedioChip(m, grande: false)).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBotonGuardar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton.icon(
          onPressed: _puedeGuardar ? _guardar : null,
          icon: _guardando
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Icon(_esGopass ? Icons.directions_car : _esAppTerpel ? Icons.phone_iphone : Icons.check),
          label: Text(_textoBotonGuardar, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.terpeRed,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // GOPASS - Sección de placas
  // ============================================================

  Widget _buildGopassSection() {
    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.terpeRed.withAlpha(40)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
              decoration: BoxDecoration(color: AppTheme.terpeRed.withAlpha(15), borderRadius: const BorderRadius.vertical(top: Radius.circular(13))),
              child: Row(
                children: [
                  const Icon(Icons.directions_car, color: AppTheme.terpeRed, size: 20),
                  const SizedBox(width: 8),
                  const Text('SELECCIONE PLACA GOPASS', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.terpeRed)),
                  const Spacer(),
                  if (!_cargandoPlacas)
                    GestureDetector(
                      onTap: _consultarPlacas,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                        child: const Icon(Icons.refresh, size: 18, color: AppTheme.terpeRed),
                      ),
                    ),
                ],
              ),
            ),
            Padding(padding: const EdgeInsets.all(12), child: _buildGopassContent()),
          ],
        ),
      ),
    );
  }

  Widget _buildGopassContent() {
    if (_cargandoPlacas) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: Column(children: [
          SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3, color: AppTheme.terpeRed)),
          SizedBox(height: 10),
          Text('Consultando placas...', style: TextStyle(fontSize: 13, color: Colors.grey)),
        ])),
      );
    }
    
    if (_errorPlacas != null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          Icon(Icons.error_outline, color: Colors.red.shade400, size: 24),
          const SizedBox(width: 10),
          Expanded(child: Text(_errorPlacas!, style: TextStyle(fontSize: 12, color: Colors.red.shade700))),
          TextButton(onPressed: _consultarPlacas, child: const Text('REINTENTAR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
        ]),
      );
    }
    
    if (_placas.isEmpty) {
      return const Center(child: Padding(padding: EdgeInsets.all(16), child: Text('No hay placas disponibles', style: TextStyle(color: Colors.grey))));
    }
    
    return Wrap(spacing: 8, runSpacing: 8, children: _placas.map((placa) => _buildPlacaChip(placa)).toList());
  }

  Widget _buildPlacaChip(PlacaGopass placa) {
    final isSelected = _placaSeleccionada?.placa == placa.placa;
    return GestureDetector(
      onTap: () => setState(() => _placaSeleccionada = placa),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.terpeRed : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isSelected ? AppTheme.terpeRed : Colors.grey.shade300, width: isSelected ? 2 : 1),
          boxShadow: isSelected
              ? [BoxShadow(color: AppTheme.terpeRed.withAlpha(50), blurRadius: 8, offset: const Offset(0, 2))]
              : [BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 4)],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.directions_car, size: 18, color: isSelected ? Colors.white : Colors.grey.shade600),
            const SizedBox(width: 6),
            Text(placa.placa, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : Colors.black87, letterSpacing: 1.5)),
            if (isSelected) ...[const SizedBox(width: 6), const Icon(Icons.check_circle, size: 16, color: Colors.white)],
          ]),
          if (placa.nombreUsuario.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(placa.nombreUsuario, style: TextStyle(fontSize: 10, color: isSelected ? Colors.white70 : Colors.grey.shade500), overflow: TextOverflow.ellipsis),
          ],
        ]),
      ),
    );
  }

  // ============================================================
  // APP TERPEL - Sección de información QR
  // ============================================================

  Widget _buildAppTerpelSection() {
    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [const Color(0xFF6A1B9A).withAlpha(12), const Color(0xFF6A1B9A).withAlpha(5)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF6A1B9A).withAlpha(50)),
        ),
        child: Column(children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFF6A1B9A).withAlpha(25), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.phone_iphone, color: Color(0xFF6A1B9A), size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('APP TERPEL', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF6A1B9A))),
              Text('Pago mediante aplicación móvil', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ])),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), boxShadow: [BoxShadow(color: const Color(0xFF6A1B9A).withAlpha(30), blurRadius: 6)]),
              child: const Icon(Icons.qr_code_2, color: Color(0xFF6A1B9A), size: 32),
            ),
          ]),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
            child: Column(children: [
              _buildInstruccionItem('1', 'El cliente abre la App Terpel en su celular', Icons.phone_android),
              const SizedBox(height: 8),
              _buildInstruccionItem('2', 'Al colgar manguera, tiene 90 segundos para escanear el código QR', Icons.timer),
              const SizedBox(height: 8),
              _buildInstruccionItem('3', 'El pago se procesa automáticamente desde la app', Icons.check_circle_outline),
            ]),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: Colors.amber.withAlpha(25), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.amber.withAlpha(80))),
            child: Row(children: [
              const Icon(Icons.info_outline, color: Colors.amber, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text('Recuerde indicar al cliente sobre los 90 segundos al colgar la manguera', style: TextStyle(fontSize: 11, color: Colors.grey.shade700, fontWeight: FontWeight.w500))),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _buildInstruccionItem(String numero, String texto, IconData icono) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 24, height: 24,
        decoration: const BoxDecoration(color: Color(0xFF6A1B9A), shape: BoxShape.circle),
        child: Center(child: Text(numero, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold))),
      ),
      const SizedBox(width: 10),
      Icon(icono, size: 18, color: const Color(0xFF6A1B9A)),
      const SizedBox(width: 8),
      Expanded(child: Text(texto, style: TextStyle(fontSize: 12, color: Colors.grey.shade700))),
    ]);
  }

  // ============================================================
  // Chips de medios de pago
  // ============================================================

  Widget _buildMedioChip(MedioPagoConsulta medio, {bool grande = false}) {
    final isSelected = _seleccionado?.id == medio.id;
    return GestureDetector(
      onTap: () => _seleccionarMedio(medio),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(
          horizontal: grande ? 20 : 14,
          vertical: grande ? 15 : 11,
        ),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.terpeRed : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSelected ? AppTheme.terpeRed : Colors.grey.shade300, width: isSelected ? 2 : 1),
          boxShadow: isSelected ? [BoxShadow(color: AppTheme.terpeRed.withAlpha(40), blurRadius: 8, offset: const Offset(0, 2))] : null,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(_getIconoMedio(medio.nombre), size: grande ? 22 : 19, color: isSelected ? Colors.white : Colors.grey.shade700),
          const SizedBox(width: 8),
          Text(medio.nombre, style: TextStyle(fontSize: grande ? 14.5 : 13, fontWeight: FontWeight.w700, color: isSelected ? Colors.white : Colors.black87)),
          if (isSelected) ...[const SizedBox(width: 6), const Icon(Icons.check_circle, size: 19, color: Colors.white)],
        ]),
      ),
    );
  }

  // ============================================================
  // Utilidades
  // ============================================================

  IconData _getIconoMedio(String nombre) {
    final n = nombre.toUpperCase();
    if (n.contains('EFECTIVO')) return Icons.money;
    if (n.contains('TARJETA') || n.contains('DEBITO') || n.contains('CREDITO')) return Icons.credit_card;
    if (n.contains('TRANSFER') || n.contains('NEQUI') || n.contains('DAVIPLATA')) return Icons.phone_android;
    if (n.contains('APP') || n.contains('TERPEL')) return Icons.phone_iphone;
    if (n.contains('RAPPI')) return Icons.delivery_dining;
    if (n.contains('BONO') || n.contains('SODEXO') || n.contains('BIGPASS')) return Icons.card_giftcard;
    if (n.contains('GOPASS')) return Icons.directions_car;
    if (n.contains('MI EMPRESA') || n.contains('FLOTA')) return Icons.business;
    if (n.contains('DATAFONO')) return Icons.point_of_sale;
    return Icons.payment;
  }

  String _formatNumber(double number) {
    if (number >= 1000) {
      return number.toStringAsFixed(0).replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]}.',
      );
    }
    return number.toStringAsFixed(0);
  }
}

// ============================================================
// DIÁLOGO COUNTDOWN APP TERPEL
// ============================================================
// Réplica del comportamiento Java:
// - Envía POST a localhost:5555/v1/payments/ (vía backend proxy)
// - Muestra countdown configurable (default 30s desde BD)
// - Muestra estado del pago (enviando, esperando, aprobado, rechazado)
// ============================================================

class AppTerpelCountdownDialog extends StatefulWidget {
  final ApiConsultasService apiService;
  final int movimientoId;
  final int cara;
  final double monto;

  const AppTerpelCountdownDialog({
    super.key,
    required this.apiService,
    required this.movimientoId,
    required this.cara,
    required this.monto,
  });

  @override
  State<AppTerpelCountdownDialog> createState() => _AppTerpelCountdownDialogState();
}

class _AppTerpelCountdownDialogState extends State<AppTerpelCountdownDialog>
    with TickerProviderStateMixin {
  
  late AnimationController _countdownController;
  int _tiempoTotal = 30; // Default, se carga desde BD
  int _segundosRestantes = 30;
  
  // Estados del proceso
  bool _enviandoOrquestador = true;
  bool _pagoEnviado = false;
  bool _pagoAprobado = false;
  bool _pagoRechazado = false;
  String _mensajeEstado = 'Enviando pago al orquestador...';
  String _mensajeDetalle = '';
  AppTerpelPagoResponse? _respuestaOrquestador;

  // Estado de Facturación Electrónica (7011)
  bool _enviandoFE = false;
  bool _feEnviada = false;
  String _feMensaje = '';

  // Suscripción al WebSocket del orquestador
  StreamSubscription<PaymentNotification>? _wsSubscription;

  @override
  void initState() {
    super.initState();
    _countdownController = AnimationController(vsync: this);
    PaymentWebSocketService().countdownDialogActive = true;
    _escucharWebSocket();
    _iniciarProceso();
  }

  @override
  void dispose() {
    PaymentWebSocketService().countdownDialogActive = false;
    _wsSubscription?.cancel();
    _countdownController.dispose();
    super.dispose();
  }

  /// Escuchar notificaciones del orquestador en tiempo real via WebSocket
  void _escucharWebSocket() {
    _wsSubscription = PaymentWebSocketService().notificationStream.listen((notification) {
      if (!mounted) return;
      
      // Solo procesar notificaciones de APP TERPEL (codigo "4")
      if (!notification.isAppTerpel) return;
      
      debugPrint('[CountdownDialog] Notificación WS recibida: ${notification.titulo} - ${notification.estado}');
      
      setState(() {
        if (notification.isAprobado) {
          _pagoAprobado = true;
          _pagoRechazado = false;
          _mensajeEstado = 'Pago APROBADO';
          _mensajeDetalle = notification.mensaje;
          _countdownController.stop();
        } else {
          _pagoRechazado = true;
          _pagoAprobado = false;
          _mensajeEstado = 'Pago RECHAZADO';
          _mensajeDetalle = notification.mensaje;
          _countdownController.stop();
        }
      });

      // Si fue aprobado, enviar al 7011 automáticamente
      if (notification.isAprobado) {
        _enviarFETrasPagoAprobado();
      }
    });
  }

  /// Enviar Facturación Electrónica (7011) después de que el pago fue aprobado
  Future<void> _enviarFETrasPagoAprobado() async {
    if (_enviandoFE || _feEnviada) return;
    
    setState(() {
      _enviandoFE = true;
      _mensajeDetalle = 'Enviando factura electrónica...';
    });

    try {
      final payloadFe = {
        'identificadorMovimiento': widget.movimientoId,
        'documentoCliente': '222222222222', // Se obtiene del mov en backend
        'tipoDocumentoCliente': 13,
        'nombreRazonSocial': 'CONSUMIDOR FINAL',
      };

      final result = await widget.apiService.enviarFEVentaSinResolver(
        movimientoId: widget.movimientoId,
        payloadFe: payloadFe,
        imprimirDespues: true,
      );

      if (!mounted) return;

      setState(() {
        _enviandoFE = false;
        _feEnviada = true;
        if (result['ok'] == true) {
          _feMensaje = '✓ Factura electrónica enviada';
          _mensajeDetalle = 'Pago aprobado ✓ FE enviada ✓ Imprimiendo...';
        } else {
          _feMensaje = 'FE pendiente (se reintentará)';
          _mensajeDetalle = 'Pago aprobado ✓ FE se reintentará automáticamente';
        }
      });

      debugPrint('[CountdownDialog] FE resultado: ${result['ok']} - $_feMensaje');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _enviandoFE = false;
        _feEnviada = true;
        _feMensaje = 'FE se reintentará automáticamente';
        _mensajeDetalle = 'Pago aprobado ✓ FE se reintentará';
      });
      debugPrint('[CountdownDialog] Error enviando FE: $e');
    }
  }

  Future<void> _iniciarProceso() async {
    // 1. Cargar tiempo de countdown desde BD (en paralelo con envío)
    final tiempoFuture = widget.apiService.getTiempoMensajeAppTerpel();
    
    // 2. Enviar pago al orquestador
    final response = await widget.apiService.enviarPagoAppTerpel(
      movimientoId: widget.movimientoId,
    );
    
    final tiempo = await tiempoFuture;
    
    if (!mounted) return;
    
    setState(() {
      _tiempoTotal = tiempo;
      _segundosRestantes = tiempo;
      _enviandoOrquestador = false;
      _respuestaOrquestador = response;
      
      if (response.success) {
        _pagoEnviado = true;
        _mensajeEstado = 'Pago enviado correctamente';
        _mensajeDetalle = response.mensajeOrquestador.isNotEmpty 
            ? response.mensajeOrquestador 
            : 'Indique al cliente que escanee el código QR';
        
        if (response.estadoPago.toUpperCase() == 'APROBADO') {
          _pagoAprobado = true;
          _mensajeEstado = 'Pago APROBADO';
        }
      } else {
        _pagoRechazado = true;
        _mensajeEstado = 'Error al enviar pago';
        _mensajeDetalle = response.message;
      }
    });
    
    // 3. Iniciar countdown si fue exitoso
    if (response.success && !_pagoAprobado) {
      _iniciarCountdown();
    }
  }
  
  void _iniciarCountdown() {
    _countdownController.duration = Duration(seconds: _tiempoTotal);
    _countdownController.forward();
    
    _countdownController.addListener(() {
      if (!mounted) return;
      final remaining = (_tiempoTotal * (1 - _countdownController.value)).ceil();
      if (remaining != _segundosRestantes) {
        setState(() => _segundosRestantes = remaining);
      }
    });
    
    _countdownController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {
          _mensajeEstado = 'Tiempo agotado';
          _mensajeDetalle = 'El tiempo para escanear el QR ha finalizado';
        });
      }
    });
  }

  Color get _colorEstado {
    if (_pagoAprobado) return Colors.green;
    if (_pagoRechazado) return Colors.red;
    if (_pagoEnviado) return const Color(0xFF6A1B9A);
    return Colors.grey;
  }
  
  IconData get _iconoEstado {
    if (_pagoAprobado) return Icons.check_circle;
    if (_pagoRechazado) return Icons.error;
    if (_enviandoOrquestador) return Icons.cloud_upload;
    if (_pagoEnviado) return Icons.qr_code_2;
    return Icons.hourglass_empty;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      contentPadding: EdgeInsets.zero,
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header púrpura
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: Color(0xFF6A1B9A),
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.phone_iphone, color: Colors.white, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('APP TERPEL', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                        Text('Cara ${widget.cara}', style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 13)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: Colors.white.withAlpha(40), borderRadius: BorderRadius.circular(8)),
                    child: Text('\$ ${_formatMonto(widget.monto)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
            
            // Contenido
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  // Countdown circular
                  if (_pagoEnviado && !_pagoAprobado && !_pagoRechazado)
                    _buildCountdownCircle(),
                  
                  // Icono de estado
                  if (!_pagoEnviado || _pagoAprobado || _pagoRechazado)
                    _buildIconoEstado(),
                  
                  const SizedBox(height: 16),
                  
                  // Mensaje de estado
                  Text(
                    _mensajeEstado,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _colorEstado,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  
                  if (_mensajeDetalle.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      _mensajeDetalle,
                      style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  
                  // Info de seguimiento
                  if (_respuestaOrquestador != null && _respuestaOrquestador!.idSeguimiento.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.receipt_long, size: 16, color: Colors.grey.shade500),
                          const SizedBox(width: 6),
                          Text(
                            'Seguimiento: ${_respuestaOrquestador!.idSeguimiento}',
                            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                  ],
                  
                  // Instrucciones QR
                  if (_pagoEnviado && !_pagoAprobado && !_pagoRechazado) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.amber.withAlpha(20),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.amber.withAlpha(80)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline, color: Colors.amber, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Indique al cliente que escanee el código QR con la APP Terpel',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            
            // Botón cerrar
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context, _pagoAprobado),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _pagoAprobado 
                        ? Colors.green 
                        : (_pagoRechazado ? Colors.red : const Color(0xFF6A1B9A)),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    _pagoAprobado 
                        ? (_enviandoFE ? 'ENVIANDO FACTURA...' : (_feEnviada ? 'CERRAR' : 'CERRAR - PAGO APROBADO'))
                        : (_pagoRechazado ? 'CERRAR' : 'ACEPTAR'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildCountdownCircle() {
    return SizedBox(
      width: 100,
      height: 100,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 100,
            height: 100,
            child: CircularProgressIndicator(
              value: 1 - _countdownController.value,
              strokeWidth: 6,
              color: _segundosRestantes > 10 
                  ? const Color(0xFF6A1B9A) 
                  : (_segundosRestantes > 5 ? Colors.orange : Colors.red),
              backgroundColor: Colors.grey.shade200,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$_segundosRestantes',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: _segundosRestantes > 10 
                      ? const Color(0xFF6A1B9A) 
                      : (_segundosRestantes > 5 ? Colors.orange : Colors.red),
                ),
              ),
              Text('seg', style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
            ],
          ),
        ],
      ),
    );
  }
  
  Widget _buildIconoEstado() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _colorEstado.withAlpha(20),
        shape: BoxShape.circle,
      ),
      child: _enviandoOrquestador
          ? SizedBox(
              width: 40, height: 40,
              child: CircularProgressIndicator(strokeWidth: 3, color: _colorEstado),
            )
          : Icon(_iconoEstado, size: 40, color: _colorEstado),
    );
  }
  
  String _formatMonto(double number) {
    if (number >= 1000) {
      return number.toStringAsFixed(0).replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]},',
      );
    }
    return number.toStringAsFixed(0);
  }
}