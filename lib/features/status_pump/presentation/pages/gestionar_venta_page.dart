import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/top_notification.dart';
import '../../../../core/services/api_consultas_service.dart';
import '../../../../core/services/lazo_express_api_service.dart';
import '../../../../core/widgets/teclado_tactil.dart';
import '../../domain/entities/surtidor_estado.dart';

/// Pantalla "DATOS FACTURA" para gestionar una venta activa desde la bomba.
///
/// Layout:
///   ┌─────────────────────────────────────────────┐
///   │  HEADER (DATOS FACTURA + info venta)         │
///   ├─────────────────────────────────────────────┤
///   │  Identificación  |  Tipo doc dropdown        │
///   │  Placa           |  Kilometraje     | ▶      │
///   │  [Nombre cliente resultado]                  │
///   │  [Fidelización]  |  [Facturación Electrónica]│
///   ├─────────────────────────────────────────────┤
///   │  TECLADO COMPLETO (abajo, ancho completo)    │
///   ├─────────────────────────────────────────────┤
///   │  CANCELAR    CONSULTAR    GUARDAR             │
///   └─────────────────────────────────────────────┘
class GestionarVentaPage extends StatefulWidget {
  final SurtidorEstado surtidor;

  const GestionarVentaPage({super.key, required this.surtidor});

  @override
  State<GestionarVentaPage> createState() => _GestionarVentaPageState();
}

class _GestionarVentaPageState extends State<GestionarVentaPage> {
  final ApiConsultasService _apiService = ApiConsultasService();
  final LazoExpressApiService _lazoService = LazoExpressApiService();

  // Estado
  bool _cargando = true;
  bool _guardando = false;
  bool _consultandoCliente = false;
  String? _error;

  // Venta activa
  VentaActivaCara? _ventaActiva;
  int? _identificadorEquipo;

  // Controllers
  final _identificacionController = TextEditingController();
  final _placaController = TextEditingController();
  final _kilometrajeController = TextEditingController();

  // Campo activo para el teclado
  _CampoInfo _campoActivo = _CampoInfo.identificacion;

  // Cliente
  List<TipoIdentificacion> _tiposIdentificacion = [];
  TipoIdentificacion? _tipoSeleccionado;
  ClienteConsulta? _clienteConsultado;
  String _nombreCliente = '';

  // Opciones
  bool _fidelizar = false;
  bool _facturacionElectronica = false;
  String _nombreAcumulador = '';
  String _nombreFE = '';
  String _ultimaIdentificacionConsultada = '';
  bool _modoContingencia = false;

  /// Regla de negocio: solo permite GUARDAR si es Consumidor Final,
  /// o si el documento digitado ya fue consultado con éxito (o autorizado en modo contingencia/Outbox).
  bool get _puedeGuardar {
    if (_guardando || _consultandoCliente) return false;
    if (_tipoSeleccionado?.esConsumidorFinal == true) return true;
    final ident = _identificacionController.text.trim();
    if (ident.isEmpty) return false;
    if (ident != _ultimaIdentificacionConsultada) return false;
    return (_clienteConsultado?.encontrado == true) || _modoContingencia;
  }

  /// Controller activo según campo seleccionado
  TextEditingController get _controllerActivo {
    switch (_campoActivo) {
      case _CampoInfo.identificacion:
        return _identificacionController;
      case _CampoInfo.placa:
        return _placaController;
      case _CampoInfo.kilometraje:
        return _kilometrajeController;
    }
  }

  /// Si el campo activo solo acepta números
  bool get _campoActivoSoloNumeros {
    switch (_campoActivo) {
      case _CampoInfo.identificacion:
        // Solo números para CC, NIT. Alfanumérico para cédula extranjería
        return _tipoSeleccionado?.caracteresPermitidos.contains('A') != true;
      case _CampoInfo.placa:
        return false; // Placa es alfanumérica
      case _CampoInfo.kilometraje:
        return true; // Kilometraje solo números
    }
  }

  Color get _productoColor {
    final producto = widget.surtidor.producto.toUpperCase();
    // Extra / Premium → Azul (check BEFORE oxigenada!)
    if (producto.contains('EXTRA') || producto.contains('PREMIUM') || producto.contains('SUPER')) {
      return const Color(0xFF1E88E5);
    }
    // Corriente / Regular → Rojo
    if (producto.contains('CORRIENTE') || producto.contains('REGULAR') || producto.contains('OXIGENADA')) {
      return const Color(0xFFE53935);
    }
    if (producto.contains('DIESEL') || producto.contains('ACPM') || producto.contains('BIODIESEL')) {
      return const Color(0xFFFFA000);
    }
    if (producto.contains('GAS') || producto.contains('GNV') || producto.contains('NATURAL')) {
      return const Color(0xFF43A047);
    }
    if (producto.contains('GLP') || producto.contains('PROPANO')) {
      return const Color(0xFF8E24AA);
    }
    return AppTheme.terpeRed;
  }

  @override
  void initState() {
    super.initState();
    // Listeners para actualizar UI en tiempo real cuando el teclado modifica el controller
    _identificacionController.addListener(_onControllerChanged);
    _placaController.addListener(_onControllerChanged);
    _kilometrajeController.addListener(_onControllerChanged);
    _cargarDatos();
  }

  void _onControllerChanged() {
    // Rebuild para que los TextField muestren el texto en tiempo real
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _identificacionController.removeListener(_onControllerChanged);
    _placaController.removeListener(_onControllerChanged);
    _kilometrajeController.removeListener(_onControllerChanged);
    _identificacionController.dispose();
    _placaController.dispose();
    _kilometrajeController.dispose();
    super.dispose();
  }

  // ============================================================
  // CARGA INICIAL
  // ============================================================

  Future<void> _cargarDatos() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        _apiService.getVentaActivaPorCara(widget.surtidor.cara),
        _apiService.getTiposIdentificacion(),
      ]);

      final ventaActiva = results[0] as VentaActivaCara;
      final tipos = results[1] as List<TipoIdentificacion>;

      if (!ventaActiva.found || ventaActiva.movimientoId == null) {
        setState(() {
          _cargando = false;
          _error = 'No se encontró una venta activa para la cara ${widget.surtidor.cara}.\n'
              'Es posible que la venta aún no se haya registrado en el sistema.';
        });
        return;
      }

      final tipoDefault = tipos.firstWhere(
        (t) => t.esConsumidorFinal,
        orElse: () => tipos.firstWhere(
          (t) => t.nombre.toLowerCase().contains('cedula'),
          orElse: () => tipos.first,
        ),
      );

      setState(() {
        _ventaActiva = ventaActiva;
        _tiposIdentificacion = tipos;
        _tipoSeleccionado = tipoDefault;
        _cargando = false;

        if (tipoDefault.esConsumidorFinal) {
          _identificacionController.text = tipoDefault.identificacionDefecto;
          _nombreCliente = 'CONSUMIDOR FINAL';
        }

        if (widget.surtidor.placa != null && widget.surtidor.placa!.isNotEmpty) {
          _placaController.text = widget.surtidor.placa!;
        }
      });
    } catch (e) {
      setState(() {
        _cargando = false;
        _error = 'Error cargando datos: $e';
      });
    }
  }

  // ============================================================
  // ACCIONES
  // ============================================================

  void _onTipoDocumentoChanged(TipoIdentificacion? tipo) {
    setState(() {
      _tipoSeleccionado = tipo;
      _clienteConsultado = null;
      _ultimaIdentificacionConsultada = '';
      _modoContingencia = false;
      _nombreAcumulador = '';
      _nombreFE = '';
      _fidelizar = false;
      _facturacionElectronica = false;
      if (tipo?.esConsumidorFinal == true) {
        _identificacionController.text = tipo!.identificacionDefecto;
        _nombreCliente = 'CONSUMIDOR FINAL';
      } else {
        _identificacionController.clear();
        _nombreCliente = '';
      }
    });
  }

  Future<void> _ofrecerModoContingencia(String identificacion, String detalleError) async {
    if (!mounted) return;
    final activar = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Icon(Icons.cloud_off_rounded, color: Colors.orange.shade700, size: 28),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Sin respuesta del proveedor',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: Text(
          'No se pudo validar el documento $identificacion ($detalleError).\n\n'
          '¿Deseas guardar en modo Contingencia (Outbox) para reconsultar automáticamente cuando vuelva la conexión?',
          style: const TextStyle(fontSize: 14, height: 1.35),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCELAR', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('GUARDAR EN CONTINGENCIA', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (activar == true && mounted) {
      setState(() {
        _modoContingencia = true;
        _ultimaIdentificacionConsultada = identificacion;
        _nombreCliente = 'CONTINGENCIA • PENDIENTE RECONSULTA ($identificacion)';
        _facturacionElectronica = true;
      });
      _mostrarSnackBar('Modo contingencia activado: ya puedes guardar la venta', Colors.orange);
    }
  }

  Future<void> _consultarCliente() async {
    final identificacion = _identificacionController.text.trim();
    if (identificacion.isEmpty) {
      _mostrarSnackBar('Ingrese una identificación', Colors.orange);
      return;
    }

    setState(() {
      _consultandoCliente = true;
      _modoContingencia = false;
    });

    try {
      final tipoDoc = _tipoSeleccionado?.codigo ?? 13;
      final cliente = await _apiService.consultarCliente(identificacion, tipoDocumento: tipoDoc);

      if (!mounted) return;
      setState(() {
        _consultandoCliente = false;
        _clienteConsultado = cliente;
        _ultimaIdentificacionConsultada = identificacion;
        _nombreCliente = cliente.nombre;
        if (cliente.encontrado && !cliente.esConsumidorFinal) {
          _fidelizar = true;
          _facturacionElectronica = true;
          _nombreAcumulador = cliente.nombre;
          _nombreFE = cliente.nombre;
        } else {
          _fidelizar = false;
          _facturacionElectronica = false;
          _nombreAcumulador = '';
          _nombreFE = '';
        }
      });

      final esConsumidorFinalValido = cliente.esConsumidorFinal ||
          (_tipoSeleccionado?.esConsumidorFinal ?? false) ||
          identificacion == '222222222222';

      if (!cliente.encontrado && !esConsumidorFinalValido) {
        await _ofrecerModoContingencia(
          identificacion,
          'cliente no encontrado o servicio no disponible',
        );
      }
    } catch (e) {
      setState(() => _consultandoCliente = false);
      await _ofrecerModoContingencia(identificacion, 'sin conexión');
    }
  }

  Future<void> _guardarDatos() async {
    setState(() => _guardando = true);

    try {
      // Construir factura_electronica con datos completos de Terpel
      // Java: SurtidorDao.updateVentasEncurso(recibo, datos, FACTURA_ELECTRONICA)
      Map<String, dynamic>? facturaElectronica;

      if (_clienteConsultado?.rawResponse != null) {
        // Usar la respuesta COMPLETA del servicio Terpel (incluye extraData)
        facturaElectronica = Map<String, dynamic>.from(_clienteConsultado!.rawResponse!);
      } else if (_facturacionElectronica || _fidelizar || _modoContingencia) {
        // Sin datos Terpel (o en contingencia/Outbox), construir objeto mínimo marcado para reconsulta
        facturaElectronica = {
          'numeroDocumento': _identificacionController.text.trim().isNotEmpty
              ? _identificacionController.text.trim()
              : '222222222222',
          'nombreComercial': _nombreCliente.isNotEmpty ? _nombreCliente : 'CONSUMIDOR FINAL',
          'nombreRazonSocial': _nombreCliente.isNotEmpty ? _nombreCliente : 'CONSUMIDOR FINAL',
          if (_modoContingencia) 'pendiente_reconsulta_cliente': true,
          if (_modoContingencia) 'contingencia': true,
        };
      }

      // Guardar en ventas_curso (NO en ct_movimientos)
      // Esto replica el flujo de Java: SurtidorDao.generarDatosSurtidorVentasCurso
      final response = await _apiService.guardarDatosFacturaVentasCurso(
        cara: widget.surtidor.cara,
        facturaElectronica: facturaElectronica,
        tipoDocumento: _tipoSeleccionado?.codigo,
        identificacionCliente: _identificacionController.text.trim().isNotEmpty
            ? _identificacionController.text.trim()
            : null,
        nombreCliente: _nombreCliente.isNotEmpty ? _nombreCliente : null,
        placa: _placaController.text.trim().isNotEmpty ? _placaController.text.trim().toUpperCase() : null,
        odometro: _kilometrajeController.text.trim().isNotEmpty ? _kilometrajeController.text.trim() : null,
        fidelizar: _fidelizar,
        facturacionElectronica: _facturacionElectronica,
      );

      if (!mounted) return;

      if (response.success) {
        _mostrarSnackBar('Datos guardados correctamente', Colors.green);
        Navigator.pop(context, true);
      } else {
        setState(() => _guardando = false);
        _mostrarSnackBar(response.message, Colors.red);
      }
    } catch (e) {
      setState(() => _guardando = false);
      _mostrarSnackBar('Error guardando datos: $e', Colors.red);
    }
  }

  void _mostrarSnackBar(String mensaje, Color color) {
    if (!mounted) return;
    final type = color == Colors.green
        ? NotificationType.success
        : (color == Colors.orange ? NotificationType.warning : NotificationType.error);
    TopNotification.show(
      context,
      message: mensaje,
      type: type,
      duration: const Duration(seconds: 4),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildError()
              : Column(
                  children: [
                    _buildHeader(),
                    Expanded(child: _buildFormulario()),
                    _buildTeclado(),
                    _buildFooter(),
                  ],
                ),
    );
  }

  // ============================================================
  // HEADER
  // ============================================================

  Widget _buildHeader() {
    final isPhone = MediaQuery.of(context).size.shortestSide < 600;
    return Container(
      color: _productoColor,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: isPhone ? 14 : 20, vertical: 12),
          child: Row(
            children: [
              InkWell(
                onTap: () => Navigator.pop(context),
                child: const Icon(Icons.arrow_back, color: Colors.white, size: 26),
              ),
              SizedBox(width: isPhone ? 10 : 16),
              Text(
                'DATOS FACTURA',
                style: TextStyle(color: Colors.white, fontSize: isPhone ? 17 : 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(30),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      isPhone
                          ? 'C${widget.surtidor.cara} · \$ ${_formatNumber(widget.surtidor.monto)}'
                          : 'Cara ${widget.surtidor.cara} · ${widget.surtidor.producto.isNotEmpty ? widget.surtidor.producto : "COMBUSTIBLE"} · \$ ${_formatNumber(widget.surtidor.monto)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // FORMULARIO (parte superior, scrollable)
  // ============================================================

  Widget _buildFormulario() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Fila 1: Identificación + Tipo documento
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: _buildCampoTexto(
                  label: 'NÚMERO IDENTIFICACIÓN CLIENTE',
                  controller: _identificacionController,
                  hint: 'Número de documento',
                  campo: _CampoInfo.identificacion,
                  enabled: _tipoSeleccionado?.esConsumidorFinal != true,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('TIPOS DE DOCUMENTO',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _productoColor)),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade400),
                      ),
                      child: DropdownButton<TipoIdentificacion>(
                        value: _tipoSeleccionado,
                        isExpanded: true,
                        underline: const SizedBox(),
                        style: const TextStyle(fontSize: 15, color: Colors.black),
                        items: _tiposIdentificacion.map((tipo) {
                          return DropdownMenuItem(
                            value: tipo,
                            child: Text(tipo.nombre.toUpperCase(), overflow: TextOverflow.ellipsis),
                          );
                        }).toList(),
                        onChanged: _onTipoDocumentoChanged,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Fila 2: Placa + Kilometraje + Botón consultar
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                flex: 2,
                child: _buildCampoTexto(
                  label: 'INGRESE PLACA',
                  controller: _placaController,
                  hint: 'Ingrese placa',
                  campo: _CampoInfo.placa,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 2,
                child: _buildCampoTexto(
                  label: 'KILOMETRAJE',
                  controller: _kilometrajeController,
                  hint: 'Kilometraje',
                  campo: _CampoInfo.kilometraje,
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: SizedBox(
                  height: 52,
                  width: 52,
                  child: ElevatedButton(
                    onPressed: _consultandoCliente ? null : _consultarCliente,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _productoColor,
                      foregroundColor: Colors.white,
                      shape: const CircleBorder(),
                      padding: EdgeInsets.zero,
                    ),
                    child: _consultandoCliente
                        ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.play_arrow, size: 30),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Nombre del cliente (resultado)
          if (_nombreCliente.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _clienteConsultado != null && _clienteConsultado!.encontrado
                    ? Colors.green.shade50
                    : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _clienteConsultado != null && _clienteConsultado!.encontrado
                      ? Colors.green.shade300
                      : Colors.grey.shade300,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _clienteConsultado != null && _clienteConsultado!.encontrado ? Icons.check_circle : Icons.person,
                    color: _clienteConsultado != null && _clienteConsultado!.encontrado ? Colors.green : Colors.grey,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _nombreCliente,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: _clienteConsultado != null && _clienteConsultado!.encontrado
                            ? Colors.green.shade800
                            : Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),

          // Opciones: Fidelización + FE (apiladas en celular para no partir palabras)
          Builder(
            builder: (context) {
              final isPhone = MediaQuery.of(context).size.shortestSide < 600;
              final fidCard = _buildOpcionCheck(
                titulo: 'FIDELIZACIÓN',
                subtitulo: _nombreAcumulador.isNotEmpty ? _nombreAcumulador : 'Club Terpel',
                icon: Icons.card_giftcard,
                valor: _fidelizar,
                color: Colors.orange,
                onChanged: (val) => setState(() => _fidelizar = val ?? false),
                habilitado: _clienteConsultado != null &&
                    _clienteConsultado!.encontrado &&
                    !_clienteConsultado!.esConsumidorFinal,
              );
              final feCard = _buildOpcionCheck(
                titulo: 'FACTURACIÓN ELECTRÓNICA',
                subtitulo: _nombreFE.isNotEmpty ? _nombreFE : (_nombreCliente.isNotEmpty ? _nombreCliente : 'Sin asignar'),
                icon: Icons.receipt_long,
                valor: _facturacionElectronica,
                color: Colors.blue,
                onChanged: (val) {
                  if (val == true) {
                    showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        icon: const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 48),
                        title: const Text('¿Activar Facturación Electrónica?', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                        content: const Text(
                          'Al guardar con Facturación Electrónica, los datos del cliente y la venta no podrán ser modificados.\n\n¿Está seguro que desea continuar?',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15),
                        ),
                        actionsAlignment: MainAxisAlignment.center,
                        actions: [
                          OutlinedButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.grey.shade700,
                              side: BorderSide(color: Colors.grey.shade400),
                              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            ),
                            child: const Text('Cancelar'),
                          ),
                          const SizedBox(width: 12),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            ),
                            child: const Text('Sí, activar FE'),
                          ),
                        ],
                      ),
                    ).then((confirmed) {
                      if (confirmed == true) {
                        setState(() => _facturacionElectronica = true);
                      }
                    });
                  } else {
                    setState(() => _facturacionElectronica = false);
                  }
                },
                habilitado: true,
              );

              if (isPhone) {
                return Column(
                  children: [
                    fidCard,
                    const SizedBox(height: 12),
                    feCard,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: fidCard),
                  const SizedBox(width: 16),
                  Expanded(child: feCard),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ============================================================
  // CAMPO DE TEXTO con indicador de campo activo
  // ============================================================

  Widget _buildCampoTexto({
    required String label,
    required TextEditingController controller,
    required _CampoInfo campo,
    String hint = '',
    bool enabled = true,
  }) {
    final isPhone = MediaQuery.of(context).size.shortestSide < 600;
    final isActivo = _campoActivo == campo && enabled;
    final textField = TextField(
      controller: controller,
      enabled: enabled,
      readOnly: !isPhone,
      keyboardType: campo == _CampoInfo.placa ? TextInputType.text : TextInputType.number,
      textCapitalization: campo == _CampoInfo.placa ? TextCapitalization.characters : TextCapitalization.none,
      onTap: enabled ? () => setState(() => _campoActivo = campo) : null,
      onChanged: isPhone ? (_) => setState(() {}) : null,
      style: const TextStyle(fontSize: 16),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Colors.grey.shade400),
        filled: true,
        fillColor: enabled ? Colors.white : Colors.grey.shade200,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: isActivo ? _productoColor : Colors.grey.shade400, width: isActivo ? 2 : 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: isActivo ? _productoColor : Colors.grey.shade400, width: isActivo ? 2 : 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: _productoColor, width: 2),
        ),
        suffixIcon: (!isPhone && isActivo) ? Icon(Icons.keyboard, size: 18, color: _productoColor) : null,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: _productoColor),
        ),
        const SizedBox(height: 8),
        if (isPhone)
          textField
        else
          GestureDetector(
            onTap: enabled ? () => setState(() => _campoActivo = campo) : null,
            child: AbsorbPointer(child: textField),
          ),
      ],
    );
  }

  // ============================================================
  // OPCIÓN CHECK (Fidelización / FE)
  // ============================================================

  Widget _buildOpcionCheck({
    required String titulo,
    required String subtitulo,
    required IconData icon,
    required bool valor,
    required Color color,
    required ValueChanged<bool?> onChanged,
    bool habilitado = true,
  }) {
    final activo = valor && habilitado;
    return Material(
      color: activo ? color.withAlpha(20) : Colors.grey.shade50,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: habilitado ? () => onChanged(!valor) : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: activo ? color : Colors.grey.shade300,
              width: activo ? 1.8 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, color: habilitado ? (valor ? color : Colors.grey.shade700) : Colors.grey.shade400, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: habilitado ? Colors.black87 : Colors.grey.shade500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitulo,
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Switch(
                value: activo,
                onChanged: habilitado ? (v) => onChanged(v) : null,
                activeThumbColor: Colors.white,
                activeTrackColor: color,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // TECLADO (adaptativo: táctil en POS escritorio, nativo en celular)
  // ============================================================

  Widget _buildTeclado() {
    final isPhone = MediaQuery.of(context).size.shortestSide < 600;
    if (isPhone) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: TecladoTactil(
        controller: _controllerActivo,
        soloNumeros: _campoActivoSoloNumeros,
        height: _campoActivoSoloNumeros ? 230 : 250,
        onAceptar: _consultarCliente,
      ),
    );
  }

  // ============================================================
  // FOOTER
  // ============================================================

  Widget _buildFooter() {
    final isPhone = MediaQuery.of(context).size.shortestSide < 600;
    if (isPhone) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Colors.grey.shade300)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_ventaActiva != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.receipt_long, size: 13, color: Colors.grey.shade500),
                        const SizedBox(width: 4),
                        Text('Mov. #${_ventaActiva!.movimientoId}', style: TextStyle(color: Colors.grey.shade600, fontSize: 11.5)),
                      ],
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: OutlinedButton(
                          onPressed: _guardando ? null : () => Navigator.pop(context, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _productoColor,
                            side: BorderSide(color: _productoColor),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('CANCELAR', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: _consultandoCliente ? null : _consultarCliente,
                          icon: _consultandoCliente
                              ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.search, size: 17),
                          label: const Text('BUSCAR', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _productoColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: _puedeGuardar ? _guardarDatos : null,
                          icon: _guardando
                              ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.save, size: 17),
                          label: Text(
                            _guardando ? '...' : 'GUARDAR',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _modoContingencia ? Colors.orange.shade700 : Colors.green.shade700,
                            disabledBackgroundColor: Colors.grey.shade300,
                            disabledForegroundColor: Colors.grey.shade600,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade300)),
      ),
      child: Row(
        children: [
          if (_ventaActiva != null) ...[
            Icon(Icons.receipt_long, size: 14, color: Colors.grey.shade500),
            const SizedBox(width: 4),
            Text('Mov. #${_ventaActiva!.movimientoId}', style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
          ],
          const Spacer(),
          // CANCELAR
          SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: _guardando ? null : () => Navigator.pop(context, false),
              style: OutlinedButton.styleFrom(
                foregroundColor: _productoColor,
                side: BorderSide(color: _productoColor),
                padding: const EdgeInsets.symmetric(horizontal: 28),
              ),
              child: const Text('CANCELAR', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            ),
          ),
          const SizedBox(width: 12),
          // CONSULTAR
          SizedBox(
            height: 44,
            child: ElevatedButton.icon(
              onPressed: _consultandoCliente ? null : _consultarCliente,
              icon: _consultandoCliente
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.search, size: 20),
              label: const Text('CONSULTAR', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              style: ElevatedButton.styleFrom(
                backgroundColor: _productoColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 28),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // GUARDAR (inactivo hasta consultar Cédula/NIT o activar modo contingencia Outbox)
          SizedBox(
            height: 44,
            child: ElevatedButton.icon(
              onPressed: _puedeGuardar ? _guardarDatos : null,
              icon: _guardando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save, size: 20),
              label: Text(
                _guardando
                    ? 'GUARDANDO...'
                    : (_modoContingencia ? 'GUARDAR (CONTINGENCIA)' : 'GUARDAR'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _modoContingencia ? Colors.orange.shade700 : Colors.green.shade700,
                disabledBackgroundColor: Colors.grey.shade300,
                disabledForegroundColor: Colors.grey.shade600,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 28),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ERROR
  // ============================================================

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.orange.shade700),
            const SizedBox(height: 16),
            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Colors.grey)),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('VOLVER'),
                ),
                const SizedBox(width: 16),
                ElevatedButton.icon(
                  onPressed: _cargarDatos,
                  icon: const Icon(Icons.refresh),
                  label: const Text('REINTENTAR'),
                  style: ElevatedButton.styleFrom(backgroundColor: _productoColor, foregroundColor: Colors.white),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatNumber(double number) {
    final intVal = number.toInt();
    return intVal.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]}.',
    );
  }
}

/// Enum para identificar qué campo está activo
enum _CampoInfo {
  identificacion,
  placa,
  kilometraje,
}