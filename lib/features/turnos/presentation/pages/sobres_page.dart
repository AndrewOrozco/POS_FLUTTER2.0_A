import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/top_notification.dart';

/// Pantalla de Consignación de Sobres del Turno Activo.
class SobresPage extends StatefulWidget {
  final int promotorId;

  const SobresPage({super.key, this.promotorId = 0});

  @override
  State<SobresPage> createState() => _SobresPageState();
}

class _SobresPageState extends State<SobresPage> {
  bool _cargando = true;
  double _totalEfectivo = 0;
  double _totalSobres = 0;
  double _disponible = 0;
  List<Map<String, dynamic>> _sobres = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final uri = Uri.parse('${AppConstants.apiConsultasUrl}/turnos/sobres?promotor_id=${widget.promotorId}');
      final resp = await http.get(uri).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final decoded = json.decode(resp.body) as Map<String, dynamic>;
        setState(() {
          _totalEfectivo = ((decoded['total_efectivo'] as num?) ?? 0).toDouble();
          _totalSobres = ((decoded['total_sobres'] as num?) ?? 0).toDouble();
          _disponible = ((decoded['efectivo_disponible'] as num?) ?? 0).toDouble();
          _sobres = ((decoded['sobres'] as List<dynamic>?) ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _cargando = false;
        });
        return;
      }
    } catch (e) {
      if (mounted) {
        TopNotification.show(context, message: 'Error cargando sobres: $e', type: NotificationType.error);
      }
    }
    if (mounted) setState(() => _cargando = false);
  }

  Future<void> _abrirDialogoNuevoSobre() async {
    final montoCtrl = TextEditingController();
    final obsCtrl = TextEditingController();
    bool guardando = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.mail_outline_rounded, color: AppTheme.terpeRed, size: 26),
              SizedBox(width: 10),
              Text('Nuevo Sobre', style: TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: montoCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Monto a consignar (\$)',
                    prefixIcon: const Icon(Icons.attach_money_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: obsCtrl,
                  decoration: InputDecoration(
                    labelText: 'Observación (opcional)',
                    prefixIcon: const Icon(Icons.notes_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardando ? null : () => Navigator.pop(ctx),
              child: const Text('CANCELAR', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton.icon(
              onPressed: guardando
                  ? null
                  : () async {
                      final monto = double.tryParse(montoCtrl.text.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;
                      if (monto <= 0) {
                        TopNotification.show(context, message: 'Ingrese un monto válido mayor a 0', type: NotificationType.warning);
                        return;
                      }
                      setDialogState(() => guardando = true);
                      try {
                        final uri = Uri.parse('${AppConstants.apiConsultasUrl}/turnos/sobres');
                        final resp = await http.post(
                          uri,
                          headers: {'Content-Type': 'application/json'},
                          body: json.encode({
                            'monto': monto,
                            'observacion': obsCtrl.text.trim(),
                            'promotor_id': widget.promotorId,
                          }),
                        );
                        final data = json.decode(resp.body) as Map<String, dynamic>;
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          TopNotification.show(
                            context,
                            message: data['mensaje']?.toString() ?? 'Sobre registrado',
                            type: data['exito'] == true ? NotificationType.success : NotificationType.error,
                          );
                          if (data['exito'] == true) _cargar();
                        }
                      } catch (e) {
                        setDialogState(() => guardando = false);
                        if (mounted) {
                          TopNotification.show(context, message: 'Error registrando sobre: $e', type: NotificationType.error);
                        }
                      }
                    },
              icon: guardando
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_rounded),
              label: const Text('REGISTRAR SOBRE', style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.terpeRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmtMoney(num v) {
    final s = v.toStringAsFixed(0).replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
    return '\$ $s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        backgroundColor: AppTheme.terpeRed,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Consignación de Sobres', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(onPressed: _cargar, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirDialogoNuevoSobre,
        backgroundColor: AppTheme.terpeRed,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('NUEVO SOBRE', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator(color: AppTheme.terpeRed))
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 90),
              children: [
                Row(
                  children: [
                    Expanded(child: _summaryBox('EFECTIVO VENDIDO', _fmtMoney(_totalEfectivo), const Color(0xFF0F172A))),
                    const SizedBox(width: 12),
                    Expanded(child: _summaryBox('TOTAL EN SOBRES', _fmtMoney(_totalSobres), const Color(0xFF0070D5))),
                    const SizedBox(width: 12),
                    Expanded(child: _summaryBox('DISPONIBLE CAJA', _fmtMoney(_disponible), const Color(0xFF0B8A08))),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  'Sobres del turno (${_sobres.length})',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                ),
                const SizedBox(height: 12),
                if (_sobres.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(36),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      children: [
                        Icon(Icons.mail_outline_rounded, size: 46, color: Colors.grey.shade400),
                        const SizedBox(height: 10),
                        Text('No hay sobres consignados en este turno', style: TextStyle(color: Colors.grey.shade600)),
                      ],
                    ),
                  )
                else
                  ..._sobres.map((s) => Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0070D5).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.mail_rounded, color: Color(0xFF0070D5), size: 22),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Sobre #${s['numero']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                                  Text(
                                    '${s['operador']}  •  ${s['fecha']}',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                  ),
                                  if ((s['observacion'] ?? '').toString().isNotEmpty)
                                    Text(
                                      s['observacion'].toString(),
                                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontStyle: FontStyle.italic),
                                    ),
                                ],
                              ),
                            ),
                            Text(
                              _fmtMoney((s['monto'] as num?) ?? 0),
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5, color: Color(0xFF0F172A)),
                            ),
                          ],
                        ),
                      )),
              ],
            ),
    );
  }

  Widget _summaryBox(String label, String value, Color accent) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.grey.shade600)),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: accent)),
          ),
        ],
      ),
    );
  }
}
