import 'package:flutter/material.dart';
import '../../../../core/services/api_consultas_service.dart';
import '../../../../core/widgets/top_notification.dart';
import '../../../status_pump/domain/entities/combustible_color.dart';

/// Vista 5 del menú Ventas: VENTAS APP TERPEL
/// Equivalente moderno de VentasAppterpellHistorialView.java usando
/// public.fnc_consultar_ventas_procesadas_appterpel() desde el backend Python.
class VentasAppTerpelView extends StatefulWidget {
  const VentasAppTerpelView({super.key});

  @override
  State<VentasAppTerpelView> createState() => _VentasAppTerpelViewState();
}

class _VentasAppTerpelViewState extends State<VentasAppTerpelView> {
  final ApiConsultasService _api = ApiConsultasService();

  bool _cargando = true;
  int? _imprimiendoId;
  int? _jornadaId;
  Map<String, dynamic> _resumen = {};
  List<Map<String, dynamic>> _ventas = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    final res = await _api.getVentasAppTerpel(promotorId: 0, limite: 80);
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
    final parts = iso.split('T');
    if (parts.length < 2) return iso;
    final d = parts[0].split('-');
    final t = parts[1].substring(0, 5);
    if (d.length == 3) return '${d[2]}/${d[1]} $t';
    return iso;
  }

  Color _estadoColor(String estado) {
    final u = estado.toUpperCase();
    if (u.contains('APROBAD') || u.contains('PROCESAD') || u.contains('EXITOS') || u.contains('OK')) {
      return const Color(0xFF15803D);
    }
    if (u.contains('RECHAZ') || u.contains('ERROR') || u.contains('FALL') || u.contains('CANCEL')) {
      return const Color(0xFFDC2626);
    }
    return const Color(0xFFD97706);
  }

  Future<void> _imprimir(int movId) async {
    setState(() => _imprimiendoId = movId);
    final res = await _api.imprimirVenta(movimientoId: movId, reportType: 'FACTURA');
    if (!mounted) return;
    setState(() => _imprimiendoId = null);

    TopNotification.show(
      context,
      message: res['exito'] == true ? 'Impresión enviada (#$movId)' : 'Error imprimiendo #$movId',
      subtitle: res['mensaje']?.toString(),
      type: res['exito'] == true ? NotificationType.success : NotificationType.warning,
    );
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
          const SizedBox(height: 16),
          _buildKpis(),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: _cargando
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFFBA0C2F)))
                  : _ventas.isEmpty
                      ? _buildEmpty()
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: _ventas.length,
                          separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade200),
                          itemBuilder: (_, i) => _buildRow(_ventas[i], isWide),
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
          child: const Icon(Icons.phone_android, color: Color(0xFFBA0C2F), size: 28),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'VENTAS APP TERPEL',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1F2937)),
              ),
              Text(
                _jornadaId != null
                    ? 'Pagos digitales procesados · Jornada $_jornadaId'
                    : 'Pagos digitales procesados en la jornada actual',
                style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
              ),
            ],
          ),
        ),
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
    final aprobadas = (_resumen['aprobadas'] as num?)?.toInt() ?? 0;
    final pendientes = (_resumen['pendientes'] as num?)?.toInt() ?? 0;
    final monto = (_resumen['monto_total'] as num?)?.toDouble() ?? 0;

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _kpiCard('Transacciones', '$total', Icons.smartphone, const Color(0xFF1D4ED8)),
        _kpiCard('Aprobadas', '$aprobadas', Icons.verified_outlined, const Color(0xFF15803D)),
        _kpiCard('En Proceso', '$pendientes', Icons.hourglass_top_outlined, const Color(0xFFD97706)),
        _kpiCard('Total App Terpel', '\$ ${_formatMiles(monto)}', Icons.payments_outlined, const Color(0xFFBA0C2F)),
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
            decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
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

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.phone_android, size: 52, color: Colors.grey.shade400),
          ),
          const SizedBox(height: 14),
          const Text(
            'Sin ventas APP TERPEL en esta jornada',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF374151)),
          ),
          const SizedBox(height: 4),
          const Text(
            'Cuando un cliente pague con APP TERPEL aparecerá aquí con su estado en tiempo real.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(Map<String, dynamic> v, bool isWide) {
    final id = (v['id'] as num?)?.toInt() ?? 0;
    final producto = (v['producto'] ?? 'COMBUSTIBLE').toString();
    final fuelColor = CombustibleColor.fromProducto(producto);
    final total = (v['total'] as num?)?.toDouble() ?? 0;
    final cantidad = (v['cantidad'] as num?)?.toDouble() ?? 0;
    final unidad = (v['unidad_medida'] ?? 'GL').toString();
    final pagoEstado = (v['pago_estado'] ?? 'PENDIENTE').toString();
    final badgeColor = _estadoColor(pagoEstado);
    final imprimiendo = _imprimiendoId == id;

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
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: Colors.grey.shade200, borderRadius: BorderRadius.circular(6)),
                      child: Text('C${v['cara']} · M${v['manguera']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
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
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (v['operador'] ?? '').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  if ((v['razon_social'] ?? '').toString().isNotEmpty)
                    Text(
                      '${v['razon_social']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
                Text('${cantidad.toStringAsFixed(3)} $unidad', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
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
              pagoEstado.toUpperCase(),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: badgeColor),
            ),
          ),
          const SizedBox(width: 10),
          IconButton(
            onPressed: imprimiendo ? null : () => _imprimir(id),
            tooltip: 'Imprimir comprobante',
            icon: imprimiendo
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.print_outlined, color: Color(0xFF374151)),
          ),
        ],
      ),
    );
  }
}
