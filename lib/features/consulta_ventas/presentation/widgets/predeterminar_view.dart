import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/services/api_consultas_service.dart';
import '../../../../core/widgets/top_notification.dart';
import '../../../status_pump/domain/entities/combustible_color.dart';

/// Vista 2 del menú Ventas: PREDETERMINAR
/// Permite preautorizar una cara/manguera por VALOR ($) o VOLUMEN (GL).
/// Equivalente moderno de TipoVentaViewController (tipo_venta = 1) en Java EE,
/// integrado con lazo-express-go para enviar el preset en vivo al surtidor.
class PredeterminarView extends StatefulWidget {
  const PredeterminarView({super.key});

  @override
  State<PredeterminarView> createState() => _PredeterminarViewState();
}

class _PredeterminarViewState extends State<PredeterminarView> {
  final ApiConsultasService _api = ApiConsultasService();
  final TextEditingController _cantidadController = TextEditingController();

  List<Map<String, dynamic>> _mangueras = [];
  Map<String, dynamic>? _mangueraSeleccionada;
  bool _cargando = true;
  bool _enviando = false;
  bool _esPorValor = true; // true = VALOR ($), false = VOLUMEN (GL)

  static const _quickMontos = [10000, 20000, 50000, 100000, 200000];
  static const _quickVolumenes = [2, 5, 10, 20, 50];

  @override
  void initState() {
    super.initState();
    _cargarMangueras();
  }

  @override
  void dispose() {
    _cantidadController.dispose();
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

  double get _precioManguera {
    final p = _mangueraSeleccionada?['precio'];
    if (p is num) return p.toDouble();
    return double.tryParse('$p') ?? 0.0;
  }

  Future<void> _confirmarPreset() async {
    final mang = _mangueraSeleccionada;
    if (mang == null) {
      TopNotification.show(
        context,
        message: 'Seleccione una manguera primero',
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
        message: _esPorValor ? 'Ingrese un valor mayor a \$ 0' : 'Ingrese un volumen mayor a 0 GL',
        type: NotificationType.warning,
      );
      return;
    }

    setState(() => _enviando = true);
    final res = await _api.crearAutorizacionEspecialSurtidor(
      surtidor: (mang['surtidor'] as num?)?.toInt() ?? 1,
      cara: (mang['cara'] as num?)?.toInt() ?? 1,
      manguera: (mang['manguera'] as num?)?.toInt() ?? 1,
      tipoVenta: 1, // 1 = Predeterminado
      monto: _esPorValor ? valor : 0,
      volumen: _esPorValor ? 0 : valor,
    );
    if (!mounted) return;
    setState(() => _enviando = false);

    if (res['exito'] == true) {
      final cara = mang['cara'];
      final m = mang['manguera'];
      final resumen = _esPorValor ? '\$ ${_formatMiles(valor)}' : '$valor GL';
      TopNotification.show(
        context,
        message: 'Predeterminado Cara $cara · Manguera $m ($resumen)',
        subtitle: res['mensaje']?.toString(),
        type: NotificationType.success,
      );
      _cantidadController.clear();
      setState(() {});
    } else {
      TopNotification.show(
        context,
        message: 'No se pudo predeterminar',
        subtitle: res['mensaje']?.toString() ?? 'Error desconocido',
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
                : _mangueras.isEmpty
                    ? _buildEmptyState()
                    : isWide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 6, child: _buildManguerasCard()),
                              const SizedBox(width: 20),
                              Expanded(flex: 5, child: _buildPresetFormCard()),
                            ],
                          )
                        : SingleChildScrollView(
                            child: Column(
                              children: [
                                _buildManguerasCard(),
                                const SizedBox(height: 16),
                                _buildPresetFormCard(),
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
            color: const Color(0xFFBA0C2F).withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.settings_backup_restore, color: Color(0xFFBA0C2F), size: 28),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PREDETERMINAR SURTIDOR',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1F2937)),
              ),
              Text(
                'Preautoriza una cara por monto exacto o galones antes de descolgar',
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
            foregroundColor: const Color(0xFFBA0C2F),
            side: const BorderSide(color: Color(0xFFBA0C2F)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.local_gas_station_outlined, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          const Text(
            'No se encontraron mangueras configuradas',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF4B5563)),
          ),
        ],
      ),
    );
  }

  Widget _buildManguerasCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 2)),
        ],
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
                'Seleccione Cara y Manguera',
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
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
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
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: bloqueada ? Colors.grey : fuelColor,
                        ),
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

  Widget _buildPresetFormCard() {
    final valor = _valorIngresado;
    final precio = _precioManguera;
    String estimado = '';
    if (valor > 0 && precio > 0) {
      if (_esPorValor) {
        estimado = 'Equivalente estimado: ${(valor / precio).toStringAsFixed(3)} GL';
      } else {
        estimado = 'Equivalente estimado: \$ ${_formatMiles(valor * precio)}';
      }
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _stepBadge('2'),
              const SizedBox(width: 10),
              const Text(
                'Tipo y Cantidad a Predeterminar',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1F2937)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _modeButton(
                  label: 'POR VALOR (\$)',
                  icon: Icons.attach_money,
                  selected: _esPorValor,
                  onTap: () => setState(() {
                    _esPorValor = true;
                    _cantidadController.clear();
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _modeButton(
                  label: 'POR VOLUMEN (GL)',
                  icon: Icons.water_drop_outlined,
                  selected: !_esPorValor,
                  onTap: () => setState(() {
                    _esPorValor = false;
                    _cantidadController.clear();
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _cantidadController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Color(0xFF1F2937)),
            decoration: InputDecoration(
              prefixText: _esPorValor ? '\$ ' : '',
              suffixText: _esPorValor ? 'COP' : 'GL',
              hintText: _esPorValor ? 'Ej. 50000' : 'Ej. 10',
              filled: true,
              fillColor: Colors.grey.shade50,
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFBA0C2F), width: 2),
              ),
            ),
          ),
          if (estimado.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.calculate_outlined, size: 16, color: Color(0xFF6B7280)),
                const SizedBox(width: 6),
                Text(
                  estimado,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF4B5563)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          const Text(
            'Accesos rápidos',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF6B7280)),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: (_esPorValor ? _quickMontos : _quickVolumenes).map((q) {
              final text = _esPorValor ? '\$ ${_formatMiles(q)}' : '$q GL';
              final active = _valorIngresado == q;
              return ActionChip(
                label: Text(
                  text,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: active ? Colors.white : const Color(0xFF1F2937),
                  ),
                ),
                backgroundColor: active ? const Color(0xFFBA0C2F) : Colors.grey.shade100,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                onPressed: () {
                  _cantidadController.text = '$q';
                  setState(() {});
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton.icon(
              onPressed: _enviando ? null : _confirmarPreset,
              icon: _enviando
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                    )
                  : const Icon(Icons.check_circle_outline, size: 22),
              label: Text(
                _enviando ? 'ENVIANDO AL SURTIDOR...' : 'PREDETERMINAR SURTIDOR',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 0.5),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFBA0C2F),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                elevation: 2,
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
      decoration: const BoxDecoration(color: Color(0xFFBA0C2F), shape: BoxShape.circle),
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
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFBA0C2F) : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? const Color(0xFFBA0C2F) : Colors.grey.shade300,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: selected ? Colors.white : const Color(0xFF374151)),
            const SizedBox(width: 8),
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
