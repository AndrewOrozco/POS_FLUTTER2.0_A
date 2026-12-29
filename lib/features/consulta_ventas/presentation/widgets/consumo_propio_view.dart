import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../core/services/api_consultas_service.dart';
import '../../../../core/widgets/teclado_tactil.dart';
import '../../../../core/widgets/top_notification.dart';
import '../../../status_pump/domain/entities/combustible_color.dart';
import '../../../status_pump/presentation/providers/status_pump_provider.dart';

/// Vista 3 del menú Ventas: CONSUMO PROPIO
/// Autoriza despachos internos de la estación (tipo_venta = 3 en tabla transacciones
/// + preautorización en vivo en lazo-express-go).
class ConsumoPropioView extends StatefulWidget {
  const ConsumoPropioView({super.key});

  @override
  State<ConsumoPropioView> createState() => _ConsumoPropioViewState();
}

class _ConsumoPropioViewState extends State<ConsumoPropioView> {
  final ApiConsultasService _api = ApiConsultasService();
  final TextEditingController _cantidadController = TextEditingController();
  final TextEditingController _placaController = TextEditingController();
  final TextEditingController _observacionController = TextEditingController();

  List<Map<String, dynamic>> _mangueras = [];
  Map<String, dynamic>? _mangueraSeleccionada;
  bool _cargando = true;
  bool _enviando = false;
  bool _esPorValor = false; // En consumo propio suele ser común por volumen (GL) o valor

  static const _quickVolumenes = [2, 5, 10, 20, 50];
  static const _quickMontos = [20000, 50000, 100000, 200000];

  @override
  void initState() {
    super.initState();
    _cargarMangueras();
  }

  @override
  void dispose() {
    _cantidadController.dispose();
    _placaController.dispose();
    _observacionController.dispose();
    super.dispose();
  }

  Future<void> _cargarMangueras() async {
    setState(() => _cargando = true);
    final res = await _api.obtenerManguerasSurtidores();
    if (!mounted) return;
    final raw = (res['data'] as List?) ?? [];
    final lista = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    setState(() {
      _mangueras = lista;
      if (lista.isNotEmpty) {
        _mangueraSeleccionada = lista.firstWhere(
          (m) => m['bloqueo'] != true,
          orElse: () => lista.first,
        );
      }
      _cargando = false;
    });
  }

  String _formatMiles(num value) {
    final s = value.round().toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final posFromEnd = s.length - i;
      if (i > 0 && posFromEnd % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  int get _valorIngresado =>
      int.tryParse(_cantidadController.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Future<Map<String, dynamic>?> _pedirAutorizacionSupervisor(String resumenOperacion) async {
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    bool obscure = true;
    bool validando = false;
    bool editandoPin = false; // false = Identificación, true = PIN
    String? errorMsg;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> validar() async {
            if (userCtrl.text.trim().isEmpty || passCtrl.text.trim().isEmpty) {
              setDialogState(() => errorMsg = 'Ingrese identificación y PIN de administrador');
              return;
            }
            setDialogState(() {
              validando = true;
              errorMsg = null;
            });
            final auth = await _api.autorizarSupervisor(
              username: userCtrl.text,
              password: passCtrl.text,
              modulo: 'CONSUMO_PROPIO',
            );
            if (!ctx.mounted) return;
            if (auth['exito'] == true) {
              Navigator.of(ctx).pop(auth);
            } else {
              setDialogState(() {
                validando = false;
                errorMsg = auth['mensaje']?.toString() ?? 'No autorizado';
              });
            }
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            titlePadding: EdgeInsets.zero,
            contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            title: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: const BoxDecoration(
                color: Color(0xFF0F766E),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(18),
                  topRight: Radius.circular(18),
                ),
              ),
              child: const Row(
                children: [
                  Icon(Icons.admin_panel_settings_outlined, color: Colors.white, size: 26),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'AUTORIZACIÓN DE SUPERVISOR',
                      style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F766E).withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF0F766E).withOpacity(0.25)),
                      ),
                      child: Text(
                        resumenOperacion,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1F2937)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: userCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onTap: () => setDialogState(() => editandoPin = false),
                      decoration: InputDecoration(
                        labelText: 'Identificación Administrador',
                        prefixIcon: Icon(
                          Icons.badge_outlined,
                          color: !editandoPin ? const Color(0xFF0F766E) : null,
                        ),
                        filled: !editandoPin,
                        fillColor: const Color(0xFF0F766E).withOpacity(0.05),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: !editandoPin ? const Color(0xFF0F766E) : Colors.grey.shade400,
                            width: !editandoPin ? 2 : 1,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFF0F766E), width: 2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: passCtrl,
                      obscureText: obscure,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onTap: () => setDialogState(() => editandoPin = true),
                      onSubmitted: (_) => validando ? null : validar(),
                      decoration: InputDecoration(
                        labelText: 'PIN de acceso',
                        prefixIcon: Icon(
                          Icons.lock_outline,
                          color: editandoPin ? const Color(0xFF0F766E) : null,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          onPressed: () => setDialogState(() => obscure = !obscure),
                        ),
                        filled: editandoPin,
                        fillColor: const Color(0xFF0F766E).withOpacity(0.05),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: editandoPin ? const Color(0xFF0F766E) : Colors.grey.shade400,
                            width: editandoPin ? 2 : 1,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFF0F766E), width: 2),
                        ),
                      ),
                    ),
                    if (errorMsg != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Icon(Icons.error_outline, color: Color(0xFFDC2626), size: 18),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              errorMsg!,
                              style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    // Teclado numérico táctil en pantalla (POS touchscreen)
                    TecladoTactil(
                      controller: editandoPin ? passCtrl : userCtrl,
                      soloNumeros: true,
                      height: 225,
                      onAceptar: () {
                        if (!editandoPin) {
                          setDialogState(() => editandoPin = true);
                        } else if (!validando) {
                          validar();
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            actions: [
              OutlinedButton(
                onPressed: validando ? null : () => Navigator.of(ctx).pop(null),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Cancelar'),
              ),
              ElevatedButton.icon(
                onPressed: validando ? null : validar,
                icon: validando
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.verified_user_outlined, size: 18),
                label: Text(validando ? 'Validando...' : 'Autorizar'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          );
        },
      ),
    );

    userCtrl.dispose();
    passCtrl.dispose();
    return result;
  }

  Future<void> _autorizarConsumoPropio() async {
    final mang = _mangueraSeleccionada;
    if (mang == null) {
      TopNotification.show(
        context,
        message: 'Seleccione una manguera',
        type: NotificationType.warning,
      );
      return;
    }
    if (mang['bloqueo'] == true) {
      TopNotification.show(
        context,
        message: 'La manguera seleccionada está bloqueada',
        type: NotificationType.error,
      );
      return;
    }
    final valor = _valorIngresado;
    if (valor <= 0) {
      TopNotification.show(
        context,
        message: _esPorValor ? 'Ingrese un monto mayor a \$ 0' : 'Ingrese un volumen mayor a 0 GL',
        type: NotificationType.warning,
      );
      return;
    }

    // Pedir autorización de Administrador/Supervisor antes de ejecutar (igual que Java EE)
    final resumenOp =
        'Cara ${mang['cara']} · Manguera ${mang['manguera']} (${mang['producto']}) · ${_esPorValor ? '\$ ${_formatMiles(valor)}' : '$valor GL'}';
    final auth = await _pedirAutorizacionSupervisor(resumenOp);
    if (!mounted || auth == null) return;

    final supervisorId = (auth['supervisor_id'] as num?)?.toInt();
    final supervisorNombre = (auth['supervisor_nombre'] ?? 'ADMINISTRADOR').toString();

    setState(() => _enviando = true);
    final res = await _api.crearAutorizacionEspecialSurtidor(
      surtidor: (mang['surtidor'] as num?)?.toInt() ?? 1,
      cara: (mang['cara'] as num?)?.toInt() ?? 1,
      manguera: (mang['manguera'] as num?)?.toInt() ?? 1,
      tipoVenta: 3, // 3 = Consumo Propio
      monto: _esPorValor ? valor : 0,
      volumen: _esPorValor ? 0 : valor,
      promotorId: supervisorId,
      placa: _placaController.text,
      observacion: _observacionController.text,
    );
    if (!mounted) return;
    setState(() => _enviando = false);

    if (res['exito'] == true) {
      final caraNum = (mang['cara'] as num?)?.toInt() ?? 1;
      context.read<StatusPumpProvider>().marcarCaraConsumoPropio(caraNum);
      final resumen = _esPorValor ? '\$ ${_formatMiles(valor)}' : '$valor GL';
      TopNotification.show(
        context,
        message: 'Consumo Propio autorizado en Cara ${mang['cara']} ($resumen)',
        subtitle: 'Autorizado por $supervisorNombre · ${res['mensaje'] ?? ''}',
        type: NotificationType.success,
      );
      _cantidadController.clear();
      _placaController.clear();
      _observacionController.clear();
      setState(() {});
    } else {
      TopNotification.show(
        context,
        message: 'Error registrando Consumo Propio',
        subtitle: res['mensaje']?.toString() ?? 'Intente nuevamente',
        type: NotificationType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Padding(
      padding: EdgeInsets.all(isWide ? 24 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          const SizedBox(height: 18),
          Expanded(
            child: _cargando
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFBA0C2F)))
                : isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 6, child: _buildManguerasCard()),
                          const SizedBox(width: 20),
                          Expanded(flex: 5, child: SingleChildScrollView(child: _buildFormCard())),
                        ],
                      )
                    : SingleChildScrollView(
                        child: Column(
                          children: [
                            _buildManguerasCard(),
                            const SizedBox(height: 16),
                            _buildFormCard(),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF0F766E).withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.local_gas_station, color: Color(0xFF0F766E), size: 28),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'CONSUMO PROPIO',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1F2937)),
              ),
              Text(
                'Autorización de despacho interno para vehículos o equipos de la estación',
                style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: _cargando ? null : _cargarMangueras,
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Actualizar'),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF0F766E),
            side: const BorderSide(color: Color(0xFF0F766E)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }

  Widget _buildManguerasCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _stepBadge('1'),
              const SizedBox(width: 10),
              const Text(
                'Seleccione Manguera de Despacho',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1F2937)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: _mangueras.map((m) {
              final isSelected = _mangueraSeleccionada?['manguera'] == m['manguera'] &&
                  _mangueraSeleccionada?['cara'] == m['cara'];
              final bloqueada = m['bloqueo'] == true;
              final producto = (m['producto'] ?? 'COMBUSTIBLE').toString();
              final fuelColor = CombustibleColor.fromProducto(producto);
              final precio = (m['precio'] as num?)?.toDouble() ?? 0;

              return InkWell(
                onTap: bloqueada ? null : () => setState(() => _mangueraSeleccionada = m),
                borderRadius: BorderRadius.circular(14),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 195,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: bloqueada
                        ? Colors.grey.shade100
                        : isSelected
                            ? fuelColor.withOpacity(0.1)
                            : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: bloqueada
                          ? Colors.grey.shade300
                          : isSelected
                              ? fuelColor
                              : Colors.grey.shade300,
                      width: isSelected ? 2.5 : 1.2,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: bloqueada ? Colors.grey : fuelColor,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'C${m['cara'].toString().padLeft(2, '0')} · M${m['manguera']}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                            ),
                          ),
                          const Spacer(),
                          if (bloqueada)
                            const Icon(Icons.lock, size: 16, color: Colors.grey)
                          else if (isSelected)
                            Icon(Icons.check_circle, size: 20, color: fuelColor),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        producto,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: bloqueada ? Colors.grey : const Color(0xFF1F2937),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        precio > 0 ? '\$ ${_formatMiles(precio)} / GL' : 'Surtidor ${m['surtidor']}',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: bloqueada ? Colors.grey : fuelColor),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildFormCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _stepBadge('2'),
              const SizedBox(width: 10),
              const Text(
                'Detalle del Consumo Interno',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1F2937)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _modeButton(
                  label: 'VOLUMEN (GL)',
                  icon: Icons.water_drop_outlined,
                  selected: !_esPorValor,
                  onTap: () => setState(() {
                    _esPorValor = false;
                    _cantidadController.clear();
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _modeButton(
                  label: 'VALOR (\$)',
                  icon: Icons.attach_money,
                  selected: _esPorValor,
                  onTap: () => setState(() {
                    _esPorValor = true;
                    _cantidadController.clear();
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _cantidadController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            decoration: InputDecoration(
              labelText: _esPorValor ? 'Monto máximo (\$)' : 'Volumen máximo (GL)',
              prefixText: _esPorValor ? '\$ ' : '',
              suffixText: _esPorValor ? 'COP' : 'GL',
              filled: true,
              fillColor: Colors.grey.shade50,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: (_esPorValor ? _quickMontos : _quickVolumenes).map((q) {
              final text = _esPorValor ? '\$ ${_formatMiles(q)}' : '$q GL';
              final active = _valorIngresado == q;
              return ActionChip(
                label: Text(
                  text,
                  style: TextStyle(fontWeight: FontWeight.w700, color: active ? Colors.white : const Color(0xFF1F2937)),
                ),
                backgroundColor: active ? const Color(0xFF0F766E) : Colors.grey.shade100,
                onPressed: () {
                  _cantidadController.text = '$q';
                  setState(() {});
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _placaController,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'Placa o equipo (opcional)',
              hintText: 'Ej. ABC123 o PLANTA-01',
              prefixIcon: const Icon(Icons.directions_car_outlined),
              filled: true,
              fillColor: Colors.grey.shade50,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _observacionController,
            decoration: InputDecoration(
              labelText: 'Motivo / Observación (opcional)',
              hintText: 'Ej. Prueba de planta eléctrica',
              prefixIcon: const Icon(Icons.notes_outlined),
              filled: true,
              fillColor: Colors.grey.shade50,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton.icon(
              onPressed: _enviando ? null : _autorizarConsumoPropio,
              icon: _enviando
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                    )
                  : const Icon(Icons.verified_outlined, size: 22),
              label: Text(
                _enviando ? 'AUTORIZANDO...' : 'AUTORIZAR CONSUMO PROPIO',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F766E),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepBadge(String number) {
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: Color(0xFF0F766E), shape: BoxShape.circle),
      child: Text(number, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
    );
  }

  Widget _modeButton({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF0F766E) : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? const Color(0xFF0F766E) : Colors.grey.shade300),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: selected ? Colors.white : const Color(0xFF374151)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : const Color(0xFF374151),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
