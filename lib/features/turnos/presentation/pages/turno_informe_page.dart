import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../status_pump/domain/entities/combustible_color.dart';

/// Pantalla profesional para Información de Turno (individual) y Consolidado de Turno (estación).
class TurnoInformePage extends StatefulWidget {
  final bool esConsolidado;
  final int promotorId;

  const TurnoInformePage({
    super.key,
    required this.esConsolidado,
    this.promotorId = 0,
  });

  @override
  State<TurnoInformePage> createState() => _TurnoInformePageState();
}

class _TurnoInformePageState extends State<TurnoInformePage> {
  bool _cargando = true;
  String? _error;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final pid = widget.esConsolidado ? 0 : widget.promotorId;
      final uri = Uri.parse('${AppConstants.apiConsultasUrl}/turnos/informacion?promotor_id=$pid');
      final resp = await http.get(uri).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final decoded = json.decode(resp.body) as Map<String, dynamic>;
        if (decoded['exito'] == true) {
          setState(() {
            _data = decoded;
            _cargando = false;
          });
          return;
        }
        setState(() {
          _error = decoded['mensaje']?.toString() ?? 'No se pudo cargar el informe';
          _cargando = false;
        });
      } else {
        setState(() {
          _error = 'Error del servidor (${resp.statusCode})';
          _cargando = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Error de conexión: $e';
        _cargando = false;
      });
    }
  }

  String _fmtMoney(num v) {
    final s = v.toStringAsFixed(0).replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
    return '\$ $s';
  }

  String _fmtGal(num v) => '${v.toStringAsFixed(3).replaceAll('.', ',')} GL';

  @override
  Widget build(BuildContext context) {
    final titulo = widget.esConsolidado ? 'Consolidado Turno' : 'Información Turno';
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        backgroundColor: AppTheme.terpeRed,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            onPressed: _cargar,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Actualizar',
          ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator(color: AppTheme.terpeRed))
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.info_outline_rounded, size: 52, color: Colors.grey.shade500),
                      const SizedBox(height: 12),
                      Text(_error!, style: TextStyle(fontSize: 15, color: Colors.grey.shade700)),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _cargar,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('REINTENTAR'),
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.terpeRed, foregroundColor: Colors.white),
                      ),
                    ],
                  ),
                )
              : _buildContenido(),
    );
  }

  Widget _buildContenido() {
    final resumen = (_data!['resumen'] as Map<String, dynamic>?) ?? {};
    final porProducto = (_data!['por_producto'] as List<dynamic>?) ?? [];
    final porMedio = (_data!['por_medio_pago'] as List<dynamic>?) ?? [];

    return RefreshIndicator(
      onRefresh: _cargar,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 820;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Encabezado de jornada
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.terpeRed.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        widget.esConsolidado ? Icons.summarize_outlined : Icons.person_outline_rounded,
                        color: AppTheme.terpeRed,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (_data!['promotor'] ?? '').toString(),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                          ),
                          Text(
                            'Jornada #${_data!['jornada_id']}  •  Inicio: ${_data!['fecha_inicio']}',
                            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.green.shade300),
                      ),
                      child: Text(
                        '${resumen['cantidad_ventas'] ?? 0} ventas',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.green.shade800),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // KPI Cards
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: isWide ? 4 : 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: isWide ? 2.1 : 1.75,
                children: [
                  _kpiCard(
                    'VENTA TOTAL',
                    _fmtMoney((resumen['total_general'] as num?) ?? 0),
                    '${resumen['cantidad_ventas'] ?? 0} transacciones',
                    Icons.point_of_sale_rounded,
                    const Color(0xFF0F172A),
                  ),
                  _kpiCard(
                    'COMBUSTIBLE',
                    _fmtMoney((resumen['total_combustible'] as num?) ?? 0),
                    _fmtGal((resumen['total_galones'] as num?) ?? 0),
                    Icons.local_gas_station_rounded,
                    AppTheme.terpeRed,
                  ),
                  _kpiCard(
                    'SOBRES',
                    _fmtMoney((resumen['total_sobres'] as num?) ?? 0),
                    '${resumen['cantidad_sobres'] ?? 0} consignados',
                    Icons.mail_outline_rounded,
                    const Color(0xFF0070D5),
                  ),
                  _kpiCard(
                    'EFECTIVO EN CAJA',
                    _fmtMoney((resumen['efectivo_en_caja'] as num?) ?? 0),
                    'Efectivo menos sobres',
                    Icons.account_balance_wallet_outlined,
                    const Color(0xFF0B8A08),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Dos paneles de desglose: Por Producto + Por Medio de Pago
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: _buildCardProductos(porProducto)),
                    const SizedBox(width: 16),
                    Expanded(flex: 5, child: _buildCardMediosPago(porMedio)),
                  ],
                )
              else ...[
                _buildCardProductos(porProducto),
                const SizedBox(height: 14),
                _buildCardMediosPago(porMedio),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _kpiCard(String titulo, String valor, String subtitulo, IconData icon, Color accent) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  titulo,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.grey.shade600, letterSpacing: 0.5),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(valor, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: accent)),
          ),
          Text(subtitulo, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600), overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _buildCardProductos(List<dynamic> items) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Ventas por Combustible', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
          const SizedBox(height: 12),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(child: Text('Sin ventas de combustible en este turno', style: TextStyle(color: Colors.grey.shade500))),
            )
          else
            ...items.map((item) {
              final nombre = (item['producto'] ?? '').toString();
              final color = CombustibleColor.fromProducto(nombre);
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border(left: BorderSide(color: color, width: 4)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(nombre, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                          Text(
                            '${item['ventas']} ventas  •  ${_fmtGal((item['galones'] as num?) ?? 0)}',
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      _fmtMoney((item['total'] as num?) ?? 0),
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: Color(0xFF0F172A)),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildCardMediosPago(List<dynamic> items) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Desglose por Medio de Pago', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
          const SizedBox(height: 12),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(child: Text('Sin pagos registrados', style: TextStyle(color: Colors.grey.shade500))),
            )
          else
            ...items.map((item) => Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.payments_outlined, size: 20, color: Color(0xFF475569)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text((item['medio'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                            Text('${item['ventas']} transacciones', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                          ],
                        ),
                      ),
                      Text(
                        _fmtMoney((item['total'] as num?) ?? 0),
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: Color(0xFF0F172A)),
                      ),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}
