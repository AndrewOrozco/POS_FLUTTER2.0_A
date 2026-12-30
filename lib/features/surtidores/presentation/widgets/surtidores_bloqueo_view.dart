import 'package:flutter/material.dart';
import '../../../../core/services/api_consultas_service.dart';

class SurtidoresBloqueoView extends StatefulWidget {
  const SurtidoresBloqueoView({super.key});

  @override
  State<SurtidoresBloqueoView> createState() => _SurtidoresBloqueoViewState();
}

class _SurtidoresBloqueoViewState extends State<SurtidoresBloqueoView> {
  final ApiConsultasService _apiService = ApiConsultasService();
  bool _isLoading = true;
  bool _isSaving = false;

  List<Map<String, dynamic>> _mangueras = [];
  final Map<int, bool> _cambiosPendientes = {};

  @override
  void initState() {
    super.initState();
    _cargarMangueras();
  }

  Future<void> _cargarMangueras() async {
    setState(() {
      _isLoading = true;
      _cambiosPendientes.clear();
    });

    final res = await _apiService.obtenerManguerasSurtidores();
    if (!mounted) return;

    if (res['exito'] == true) {
      setState(() {
        _mangueras = List<Map<String, dynamic>>.from(res['data'] ?? []);
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al cargar mangueras: ${res['mensaje']}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _guardarCambios() async {
    if (_cambiosPendientes.isEmpty) return;

    setState(() => _isSaving = true);

    final requestBloqueos = <Map<String, dynamic>>[];
    for (final entry in _cambiosPendientes.entries) {
      requestBloqueos.add({
        'manguera': entry.key,
        'bloqueo': entry.value,
        'motivo': entry.value ? 'Bloqueo manual desde POS' : '',
      });
    }

    final res = await _apiService.aplicarBloqueosSurtidores(requestBloqueos);
    if (!mounted) return;

    if (res['exito'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Estado de surtidores actualizado con éxito'),
          backgroundColor: Colors.green,
        ),
      );
      await _cargarMangueras();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error guardando cambios: ${res['mensaje']}'),
          backgroundColor: Colors.red,
        ),
      );
    }

    if (mounted) setState(() => _isSaving = false);
  }

  Future<void> _desbloquearSurtidorCompleto(List<Map<String, dynamic>> manguerasSurtidor) async {
    final bloqueadas = manguerasSurtidor
        .where((m) => m['bloqueo'] == true || m['salto_lectura'] == true)
        .toList();
    if (bloqueadas.isEmpty) return;

    setState(() => _isSaving = true);
    final payload = bloqueadas
        .map((m) => {
              'manguera': m['manguera'],
              'bloqueo': false,
              'motivo': '',
            })
        .toList();

    final res = await _apiService.aplicarBloqueosSurtidores(payload);
    if (!mounted) return;

    if (res['exito'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Surtidor desbloqueado y habilitado para despacho'),
          backgroundColor: Colors.green,
        ),
      );
      await _cargarMangueras();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al desbloquear: ${res['mensaje']}'),
          backgroundColor: Colors.red,
        ),
      );
    }
    if (mounted) setState(() => _isSaving = false);
  }

  void _toggleBloqueo(int mangueraId, bool estaBloqueadaActualmente) {
    setState(() {
      final nuevoEstado = !estaBloqueadaActualmente;
      final item = _mangueras.firstWhere((e) => e['manguera'] == mangueraId);
      item['bloqueo'] = nuevoEstado;
      if (!nuevoEstado) {
        item['salto_lectura'] = false;
        item['motivo_bloqueo'] = '';
      } else if ((item['motivo_bloqueo'] ?? '').toString().trim().isEmpty) {
        item['motivo_bloqueo'] = 'Bloqueo manual desde POS';
      }
      _cambiosPendientes[mangueraId] = nuevoEstado;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final surtidoresMap = <int, List<Map<String, dynamic>>>{};
    for (final m in _mangueras) {
      final s = m['surtidor'] ?? 0;
      surtidoresMap.putIfAbsent(s, () => []).add(m);
    }
    final surtidoresList = surtidoresMap.keys.toList()..sort();

    final isCompact = MediaQuery.of(context).size.width < 680;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? 16 : 24,
            vertical: isCompact ? 14 : 20,
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bloqueo de Surtidores',
                    style: TextStyle(
                      fontSize: isCompact ? 22 : 26,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Estado de servicio, motivo de bloqueo y desbloqueo por manguera',
                    style: TextStyle(fontSize: 14, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: _isSaving ? null : _cargarMangueras,
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: 'Refrescar',
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton.icon(
                    onPressed: _cambiosPendientes.isEmpty || _isSaving
                        ? null
                        : _guardarCambios,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.save_rounded, size: 19),
                    label: const Text('GUARDAR CAMBIOS'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFBA0C2F),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 14),
                      textStyle: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.bold),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      elevation: 1,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _mangueras.isEmpty
              ? const Center(
                  child: Text('No se encontraron mangueras configuradas.'))
              : GridView.builder(
                  padding: EdgeInsets.all(isCompact ? 14 : 24),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 460,
                    mainAxisSpacing: 18,
                    crossAxisSpacing: 18,
                    childAspectRatio: isCompact ? 0.95 : 1.05,
                  ),
                  itemCount: surtidoresList.length,
                  itemBuilder: (context, index) {
                    final numSurtidor = surtidoresList[index];
                    final manguerasSurtidor = surtidoresMap[numSurtidor]!;
                    return _SurtidorCardBuilder(
                      numeroSurtidor: numSurtidor,
                      mangueras: manguerasSurtidor,
                      isSaving: _isSaving,
                      onToggle: _toggleBloqueo,
                      onDesbloquearTodo: () =>
                          _desbloquearSurtidorCompleto(manguerasSurtidor),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SurtidorCardBuilder extends StatelessWidget {
  final int numeroSurtidor;
  final List<Map<String, dynamic>> mangueras;
  final bool isSaving;
  final Function(int mangueraId, bool estaBloqueada) onToggle;
  final VoidCallback onDesbloquearTodo;

  const _SurtidorCardBuilder({
    required this.numeroSurtidor,
    required this.mangueras,
    required this.isSaving,
    required this.onToggle,
    required this.onDesbloquearTodo,
  });

  bool _esBloqueada(Map<String, dynamic> m) =>
      m['bloqueo'] == true ||
      m['salto_lectura'] == true ||
      m['esta_bloqueada'] == true;

  @override
  Widget build(BuildContext context) {
    final allBlocked = mangueras.every(_esBloqueada);
    final anyBlocked = mangueras.any(_esBloqueada);

    final headerColor = allBlocked
        ? const Color(0xFFDC2626)
        : (anyBlocked ? const Color(0xFFEA580C) : const Color(0xFF16A34A));

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(
          color: anyBlocked ? headerColor.withValues(alpha: 0.35) : Colors.grey.shade200,
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: headerColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Row(
              children: [
                const Icon(Icons.local_gas_station_rounded,
                    color: Colors.white, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'SURTIDOR $numeroSurtidor',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    allBlocked
                        ? 'BLOQUEADO'
                        : (anyBlocked ? 'PARCIAL' : 'ACTIVO'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (anyBlocked)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: const Color(0xFFFEF2F2),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline_rounded,
                      size: 16, color: Color(0xFFB91C1C)),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'Mangueras bloqueadas en este surtidor',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF991B1B),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: isSaving ? null : onDesbloquearTodo,
                    icon: const Icon(Icons.lock_open_rounded, size: 15),
                    label: const Text(
                      'Desbloquear todo',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF15803D),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 6),
              itemCount: mangueras.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, idx) {
                final mang = mangueras[idx];
                final isBloqueada = _esBloqueada(mang);
                final tieneSalto = mang['salto_lectura'] == true;
                final cara = mang['cara'] ?? 0;
                final mangueraId = mang['manguera'] ?? 0;
                final producto = (mang['producto'] ?? '').toString().trim();
                final motivoRaw =
                    (mang['motivo_bloqueo'] ?? '').toString().trim();
                final motivo = motivoRaw.isNotEmpty
                    ? motivoRaw
                    : (tieneSalto
                        ? 'Salto de lectura pendiente'
                        : 'Deshabilitada');

                return ListTile(
                  dense: true,
                  title: Text(
                    'Cara $cara · Manguera $mangueraId${producto.isNotEmpty ? ' ($producto)' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  subtitle: isBloqueada
                      ? Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                            children: [
                              Icon(
                                tieneSalto
                                    ? Icons.warning_amber_rounded
                                    : Icons.block_rounded,
                                size: 14,
                                color: const Color(0xFFDC2626),
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  motivo,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFFB91C1C),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : const Text(
                          'Operativa',
                          style: TextStyle(
                            color: Color(0xFF16A34A),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                  trailing: Switch(
                    value: isBloqueada,
                    activeThumbColor: Colors.red,
                    inactiveThumbColor: Colors.green,
                    inactiveTrackColor: Colors.green.shade200,
                    onChanged: (_) => onToggle(mangueraId, isBloqueada),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
