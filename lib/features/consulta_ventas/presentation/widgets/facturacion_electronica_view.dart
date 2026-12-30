import 'package:flutter/material.dart';
import '../../../../core/services/api_consultas_service.dart';
import '../../../../core/widgets/top_notification.dart';
import '../../../status_pump/domain/entities/combustible_color.dart';
import '../pages/ventas_sin_resolver_page.dart';

/// Vista 4 del menú Ventas: FACTURACIÓN ELECTRÓNICA
/// Muestra el estado de emisión FE de las ventas de la jornada activa,
/// permite filtrar por Emitidas / Pendientes, reenviar/imprimir FE y saltar a
/// Ventas sin Resolver para asignar cliente.
class FacturacionElectronicaView extends StatefulWidget {
  const FacturacionElectronicaView({super.key});

  @override
  State<FacturacionElectronicaView> createState() => _FacturacionElectronicaViewState();
}

class _FacturacionElectronicaViewState extends State<FacturacionElectronicaView> {
  final ApiConsultasService _api = ApiConsultasService();
  final TextEditingController _searchController = TextEditingController();

  String _filtroEstado = 'todas'; // todas | pendientes | emitidas
  bool _cargando = true;
  int? _procesandoId;
  int? _jornadaId;
  Map<String, dynamic> _resumen = {};
  List<Map<String, dynamic>> _ventas = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    final res = await _api.getFacturacionElectronica(estado: _filtroEstado, limite: 100);
    if (!mounted) return;
    final raw = (res['ventas'] as List?) ?? [];
    setState(() {
      _jornadaId = (res['jornada_id'] as num?)?.toInt();
      _resumen = Map<String, dynamic>.from((res['resumen'] as Map?) ?? {});
      _ventas = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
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

  String _formatFecha(String iso) {
    if (iso.length < 16) return iso;
    // 2026-12-29T18:03:00 -> 29/12 18:03
    final parts = iso.split('T');
    if (parts.length < 2) return iso;
    final d = parts[0].split('-');
    final t = parts[1].substring(0, 5);
    if (d.length == 3) return '${d[2]}/${d[1]} $t';
    return iso;
  }

  List<Map<String, dynamic>> get _ventasFiltradas {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return _ventas;
    return _ventas.where((v) {
      return '${v['id']}'.contains(q) ||
          '${v['consecutivo']}'.contains(q) ||
          '${v['cliente_documento']}'.toLowerCase().contains(q) ||
          '${v['cliente_nombre']}'.toLowerCase().contains(q) ||
          '${v['placa']}'.toLowerCase().contains(q) ||
          '${v['producto']}'.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _enviarOImprimirFE(Map<String, dynamic> venta) async {
    final movId = (venta['id'] as num?)?.toInt() ?? 0;
    if (movId <= 0) return;
    final esEmitida = venta['estado_fe'] == 'EMITIDA';

    setState(() => _procesandoId = movId);

    if (!esEmitida) {
      // Primero reenviar/transmitir al proveedor FE (7011 / DIAN) y reportar si fue aceptada o rechazada
      final res = await _api.reenviarFacturaElectronica(movId);
      if (!mounted) return;
      setState(() => _procesandoId = null);

      if (res['exito'] == true) {
        TopNotification.show(
          context,
          message: 'FE #$movId emitida con éxito',
          subtitle: res['mensaje']?.toString(),
          type: NotificationType.success,
        );
        _cargar();
      } else {
        final estado = (res['estado'] ?? 'RECHAZADA').toString();
        TopNotification.show(
          context,
          message: 'FE #$movId $estado',
          subtitle: res['mensaje']?.toString() ?? 'No aceptada por el proveedor FE',
          type: NotificationType.error,
          duration: const Duration(seconds: 7),
        );
      }
      return;
    }

    // Si ya está EMITIDA, solo reimprimir copia en el servicio de impresión (8001)
    final res = await _api.imprimirVenta(
      movimientoId: movId,
      reportType: 'FACTURA-ELECTRONICA',
    );
    if (!mounted) return;
    setState(() => _procesandoId = null);

    if (res['exito'] == true) {
      TopNotification.show(
        context,
        message: 'Copia FE #$movId enviada a impresora',
        subtitle: res['mensaje']?.toString(),
        type: NotificationType.success,
      );
    } else {
      TopNotification.show(
        context,
        message: 'No se pudo reimprimir FE #$movId',
        subtitle: res['mensaje']?.toString(),
        type: NotificationType.warning,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 900;
    final lista = _ventasFiltradas;

    return Padding(
      padding: EdgeInsets.all(isWide ? 24 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          const SizedBox(height: 16),
          _buildKpis(),
          const SizedBox(height: 14),
          _buildFilterBar(isWide),
          const SizedBox(height: 14),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: _cargando
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFFBA0C2F)))
                  : lista.isEmpty
                      ? _buildEmpty()
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: lista.length,
                          separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade200),
                          itemBuilder: (_, i) => _buildVentaRow(lista[i], isWide),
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
            color: const Color(0xFF1D4ED8).withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.receipt_long, color: Color(0xFF1D4ED8), size: 28),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'FACTURACIÓN ELECTRÓNICA',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1F2937)),
              ),
              Text(
                _jornadaId != null
                    ? 'Control de emisión DIAN · Jornada $_jornadaId'
                    : 'Control de emisión DIAN · Jornada actual',
                style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const VentasSinResolverPage()),
            ).then((_) => _cargar());
          },
          icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
          label: const Text('Asignar clientes'),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFBA0C2F),
            side: const BorderSide(color: Color(0xFFBA0C2F)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(width: 10),
        ElevatedButton.icon(
          onPressed: _cargando ? null : _cargar,
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Refrescar'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFBA0C2F),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }

  Widget _buildKpis() {
    final total = (_resumen['total_ventas'] as num?)?.toInt() ?? 0;
    final emitidas = (_resumen['emitidas'] as num?)?.toInt() ?? 0;
    final pendientes = (_resumen['pendientes'] as num?)?.toInt() ?? 0;
    final monto = (_resumen['monto_total'] as num?)?.toDouble() ?? 0;

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _kpiCard('Total Ventas', '$total', Icons.receipt_outlined, const Color(0xFF1D4ED8)),
        _kpiCard('FE Emitidas', '$emitidas', Icons.check_circle_outline, const Color(0xFF15803D)),
        _kpiCard('Pendientes FE', '$pendientes', Icons.pending_actions_outlined, const Color(0xFFD97706)),
        _kpiCard('Facturado Jornada', '\$ ${_formatMiles(monto)}', Icons.payments_outlined, const Color(0xFFBA0C2F)),
      ],
    );
  }

  Widget _kpiCard(String label, String value, IconData icon, Color color) {
    return Container(
      width: 205,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280), fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: color),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(bool isWide) {
    final chips = Wrap(
      spacing: 8,
      children: [
        _filterChip('Todas', 'todas'),
        _filterChip('Pendientes', 'pendientes'),
        _filterChip('Emitidas', 'emitidas'),
      ],
    );

    final search = SizedBox(
      width: isWide ? 320 : double.infinity,
      child: TextField(
        controller: _searchController,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'Buscar por # venta, cliente, NIT o placa...',
          prefixIcon: const Icon(Icons.search, size: 20),
          isDense: true,
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
        ),
      ),
    );

    if (isWide) {
      return Row(children: [chips, const Spacer(), search]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [chips, const SizedBox(height: 10), search]);
  }

  Widget _filterChip(String label, String key) {
    final selected = _filtroEstado == key;
    return ChoiceChip(
      selected: selected,
      label: Text(
        label,
        style: TextStyle(fontWeight: FontWeight.w700, color: selected ? Colors.white : const Color(0xFF374151)),
      ),
      selectedColor: const Color(0xFFBA0C2F),
      backgroundColor: Colors.white,
      showCheckmark: false,
      onSelected: (_) {
        if (_filtroEstado != key) {
          setState(() => _filtroEstado = key);
          _cargar();
        }
      },
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.receipt_long_outlined, size: 60, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          const Text(
            'No hay ventas que coincidan con este filtro',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF6B7280)),
          ),
        ],
      ),
    );
  }

  Widget _buildVentaRow(Map<String, dynamic> v, bool isWide) {
    final id = (v['id'] as num?)?.toInt() ?? 0;
    final esEmitida = v['estado_fe'] == 'EMITIDA';
    final producto = (v['producto'] ?? 'COMBUSTIBLE').toString();
    final fuelColor = CombustibleColor.fromProducto(producto);
    final total = (v['total'] as num?)?.toDouble() ?? 0;
    final cantidad = (v['cantidad'] as num?)?.toDouble() ?? 0;
    final cara = (v['cara'] as num?)?.toInt() ?? 0;
    final placa = (v['placa'] ?? '').toString();
    final cliente = (v['cliente_nombre'] ?? 'SIN ASIGNAR').toString();
    final doc = (v['cliente_documento'] ?? '').toString();
    final procesando = _procesandoId == id;

    final badgeColor = esEmitida ? const Color(0xFF15803D) : const Color(0xFFD97706);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      child: Row(
        children: [
          Container(
            width: 5,
            height: 46,
            decoration: BoxDecoration(color: fuelColor, borderRadius: BorderRadius.circular(4)),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('#$id', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                    const SizedBox(width: 8),
                    if (cara > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text('C$cara', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                    const SizedBox(width: 8),
                    Text(_formatFecha(v['fecha']?.toString() ?? ''), style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  producto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF374151)),
                ),
              ],
            ),
          ),
          if (isWide)
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cliente,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1F2937)),
                  ),
                  Text(
                    placa.isNotEmpty ? 'Doc: $doc · Placa: $placa' : 'Doc: $doc',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                  ),
                ],
              ),
            ),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('\$ ${_formatMiles(total)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                Text('${cantidad.toStringAsFixed(3)} GL', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: badgeColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: badgeColor.withOpacity(0.4)),
            ),
            child: Text(
              esEmitida ? 'EMITIDA' : 'PENDIENTE',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: badgeColor),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            height: 38,
            child: ElevatedButton.icon(
              onPressed: procesando ? null : () => _enviarOImprimirFE(v),
              icon: procesando
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : Icon(esEmitida ? Icons.print_outlined : Icons.send_outlined, size: 16),
              label: Text(esEmitida ? 'Reimprimir' : 'Reenviar FE', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                backgroundColor: esEmitida ? const Color(0xFF374151) : const Color(0xFF1D4ED8),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
