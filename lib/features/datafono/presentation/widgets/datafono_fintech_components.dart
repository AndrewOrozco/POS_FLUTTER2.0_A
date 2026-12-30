import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Paleta Premium Fintech Enterprise para el módulo Datáfono Credibanco | Terpel POS.
class DatafonoFintechColors {
  static const Color terpelRed = Color(0xFFBA0C2F);
  static const Color terpelRedDark = Color(0xFF990A26);
  static const Color terpelRedSoft = Color(0xFFFEF2F2);
  static const Color terpelRedBorder = Color(0xFFFECACA);

  static const Color surface = Color(0xFFFFFFFF);
  static const Color canvas = Color(0xFFF8FAFC);
  static const Color surfaceMuted = Color(0xFFF1F5F9);
  static const Color border = Color(0xFFE2E8F0);
  static const Color borderStrong = Color(0xFFCBD5E1);

  static const Color inkPrimary = Color(0xFF0F172A);
  static const Color inkSecondary = Color(0xFF475569);
  static const Color inkMuted = Color(0xFF94A3B8);

  static const Color success = Color(0xFF15803D);
  static const Color successSoft = Color(0xFFF0FDF4);
  static const Color successBorder = Color(0xFFBBF7D0);

  static const Color warning = Color(0xFFB45309);
  static const Color warningSoft = Color(0xFFFFFBEB);
  static const Color warningBorder = Color(0xFFFDE68A);

  static const Color danger = Color(0xFFB91C1C);
  static const Color dangerSoft = Color(0xFFFEF2F2);
  static const Color dangerBorder = Color(0xFFFECACA);
}

/// Encabezado Fintech limpio con acento superior rojo Terpel,
/// badge de icono, cara y total tabular de la operación.
class DatafonoModalHeader extends StatelessWidget {
  final int cara;
  final String businessType;
  final String totalFormateado;
  final bool puedeCerrar;
  final VoidCallback onCerrar;

  const DatafonoModalHeader({
    super.key,
    required this.cara,
    required this.businessType,
    required this.totalFormateado,
    required this.puedeCerrar,
    required this.onCerrar,
  });

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.of(context).size.width < 520;

    return Container(
      decoration: const BoxDecoration(
        color: DatafonoFintechColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(
          bottom: BorderSide(color: DatafonoFintechColors.border, width: 1),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Línea de identidad Terpel superior
          Container(
            height: 4,
            decoration: const BoxDecoration(
              color: DatafonoFintechColors.terpelRed,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              isCompact ? 14 : 22,
              isCompact ? 12 : 16,
              isCompact ? 10 : 16,
              isCompact ? 12 : 16,
            ),
            child: Row(
              children: [
                // Icono representativo del datáfono
                Container(
                  width: isCompact ? 38 : 42,
                  height: isCompact ? 38 : 42,
                  decoration: BoxDecoration(
                    color: DatafonoFintechColors.terpelRedSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: DatafonoFintechColors.terpelRedBorder,
                    ),
                  ),
                  child: const Icon(
                    Icons.point_of_sale_rounded,
                    color: DatafonoFintechColors.terpelRed,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                // Título y chip de cara / negocio
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'DATÁFONO CREDIBANCO',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: DatafonoFintechColors.inkPrimary,
                          fontSize: isCompact ? 14.5 : 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: DatafonoFintechColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              cara > 0 ? 'Cara $cara' : businessType,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: DatafonoFintechColors.inkSecondary,
                              ),
                            ),
                          ),
                          Text(
                            'Total: $totalFormateado',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: DatafonoFintechColors.terpelRed,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (puedeCerrar)
                  IconButton(
                    onPressed: onCerrar,
                    tooltip: 'Cerrar',
                    style: IconButton.styleFrom(
                      backgroundColor: DatafonoFintechColors.canvas,
                      foregroundColor: DatafonoFintechColors.inkSecondary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Componente visual independiente para el estado de conexión con el datáfono.
/// El botón "Datáfonos" solo se habilita si existe más de un datáfono configurado en PostgreSQL.
class DatafonoConnectionBanner extends StatelessWidget {
  final bool verificandoRed;
  final bool hayInternet;
  final bool paymentServiceOk;
  final String terminalSeleccionado;
  final int cantidadTerminales;
  final VoidCallback onSeleccionarTerminal;

  const DatafonoConnectionBanner({
    super.key,
    required this.verificandoRed,
    required this.hayInternet,
    required this.paymentServiceOk,
    required this.terminalSeleccionado,
    required this.cantidadTerminales,
    required this.onSeleccionarTerminal,
  });

  @override
  Widget build(BuildContext context) {
    final bool puedeCambiarTerminal = cantidadTerminales > 1;

    Color bg;
    Color border;
    Color dotColor;
    Color titleColor;
    IconData icon;
    String titulo;
    String subtitulo;

    if (verificandoRed) {
      bg = DatafonoFintechColors.warningSoft;
      border = DatafonoFintechColors.warningBorder;
      dotColor = DatafonoFintechColors.warning;
      titleColor = DatafonoFintechColors.warning;
      icon = Icons.sync_rounded;
      titulo = 'Conectando con el datáfono...';
      subtitulo = 'Verificando estado de red y terminal asignado';
    } else if (!paymentServiceOk) {
      bg = DatafonoFintechColors.dangerSoft;
      border = DatafonoFintechColors.dangerBorder;
      dotColor = DatafonoFintechColors.danger;
      titleColor = DatafonoFintechColors.danger;
      icon = Icons.error_outline_rounded;
      titulo = 'Servicio de datáfono desconectado';
      subtitulo = 'ms-pos-payment-service (:8090) no responde';
    } else if (!hayInternet) {
      bg = DatafonoFintechColors.warningSoft;
      border = DatafonoFintechColors.warningBorder;
      dotColor = const Color(0xFFEA580C);
      titleColor = const Color(0xFF9A3412);
      icon = Icons.qr_code_2_rounded;
      titulo = 'Sin internet · Contingencia QR';
      subtitulo = terminalSeleccionado.isNotEmpty
          ? 'Terminal: $terminalSeleccionado'
          : 'Modo contingencia offline activo';
    } else {
      bg = DatafonoFintechColors.successSoft;
      border = DatafonoFintechColors.successBorder;
      dotColor = DatafonoFintechColors.success;
      titleColor = DatafonoFintechColors.success;
      icon = Icons.wifi_rounded;
      titulo = 'Conectado · Envío directo al datáfono';
      subtitulo = terminalSeleccionado.isNotEmpty
          ? 'Terminal: $terminalSeleccionado'
          : 'Listo para enviar transacción';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          // Indicador online/offline + icono
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, color: dotColor, size: 18),
                Positioned(
                  right: 5,
                  top: 5,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitulo,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: DatafonoFintechColors.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: puedeCambiarTerminal
                ? 'Cambiar datáfono configurado ($cantidadTerminales disponibles)'
                : 'No hay otros datáfonos configurados en PostgreSQL',
            child: OutlinedButton.icon(
              onPressed: puedeCambiarTerminal ? onSeleccionarTerminal : null,
              icon: const Icon(Icons.swap_horiz_rounded, size: 16),
              label: const Text(
                'Datáfonos',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: DatafonoFintechColors.inkPrimary,
                disabledForegroundColor: DatafonoFintechColors.inkMuted,
                backgroundColor: puedeCambiarTerminal
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.5),
                side: BorderSide(
                  color: puedeCambiarTerminal
                      ? DatafonoFintechColors.borderStrong
                      : DatafonoFintechColors.border,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Selector segmentado moderno Pago Único / Pago Mixto.
class DatafonoModeSegmentedSelector extends StatelessWidget {
  final bool esPagoMixto;
  final ValueChanged<bool> onChanged;

  const DatafonoModeSegmentedSelector({
    super.key,
    required this.esPagoMixto,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: DatafonoFintechColors.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: DatafonoFintechColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentItem(
              label: 'Pago único',
              icon: Icons.credit_card_rounded,
              selected: !esPagoMixto,
              onTap: () => onChanged(false),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _SegmentItem(
              label: 'Pago mixto',
              icon: Icons.view_agenda_outlined,
              selected: esPagoMixto,
              onTap: () => onChanged(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? DatafonoFintechColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 17,
                color: selected
                    ? DatafonoFintechColors.terpelRed
                    : DatafonoFintechColors.inkSecondary,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected
                      ? DatafonoFintechColors.inkPrimary
                      : DatafonoFintechColors.inkSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjeta visual elegante para cada asignación en Pago Mixto.
/// No muestra logos de franquicias ni información bancaria simulada.
class DatafonoMixtoCardItem extends StatelessWidget {
  final int index;
  final TextEditingController controller;
  final bool isActive;
  final bool puedeEliminar;
  final VoidCallback onTap;
  final ValueChanged<String> onChanged;
  final VoidCallback? onEliminar;

  const DatafonoMixtoCardItem({
    super.key,
    required this.index,
    required this.controller,
    required this.isActive,
    required this.puedeEliminar,
    required this.onTap,
    required this.onChanged,
    this.onEliminar,
  });

  @override
  Widget build(BuildContext context) {
    final cleaned = controller.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final valor = double.tryParse(cleaned) ?? 0;
    final valido = valor > 0;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isActive
              ? DatafonoFintechColors.terpelRedSoft
              : DatafonoFintechColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive
                ? DatafonoFintechColors.terpelRed
                : DatafonoFintechColors.border,
            width: isActive ? 1.6 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isActive ? 0.05 : 0.02),
              blurRadius: isActive ? 10 : 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // Identificador consecutivo
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: isActive
                    ? DatafonoFintechColors.terpelRed
                    : DatafonoFintechColors.surfaceMuted,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Text(
                '${index + 1}',
                style: TextStyle(
                  color: isActive
                      ? Colors.white
                      : DatafonoFintechColors.inkSecondary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Etiqueta + campo de monto
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Tarjeta ${index + 1}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: isActive
                              ? DatafonoFintechColors.terpelRed
                              : DatafonoFintechColors.inkSecondary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: valido
                              ? DatafonoFintechColors.successSoft
                              : DatafonoFintechColors.warningSoft,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          valido ? 'Monto válido' : 'Ingrese monto',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: valido
                                ? DatafonoFintechColors.success
                                : DatafonoFintechColors.warning,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    onTap: onTap,
                    onChanged: onChanged,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: DatafonoFintechColors.inkPrimary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                    decoration: const InputDecoration(
                      prefixText: r'$ ',
                      prefixStyle: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: DatafonoFintechColors.inkMuted,
                      ),
                      hintText: '0',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 4),
                      border: InputBorder.none,
                    ),
                  ),
                ],
              ),
            ),
            if (puedeEliminar && onEliminar != null)
              IconButton(
                onPressed: onEliminar,
                tooltip: 'Eliminar tarjeta',
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: DatafonoFintechColors.danger,
                  size: 20,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Teclado numérico Fintech con distribución:
/// 1 | 2 | 3
/// 4 | 5 | 6
/// 7 | 8 | 9
/// C | 0 | 000 | Borrar
class DatafonoNumericKeypad extends StatelessWidget {
  final ValueChanged<String> onKeyTap;
  final int tarjetaActivaNumero;
  final bool compact;

  const DatafonoNumericKeypad({
    super.key,
    required this.onKeyTap,
    required this.tarjetaActivaNumero,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final keyHeight = compact ? 44.0 : 50.0;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: DatafonoFintechColors.canvas,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: DatafonoFintechColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 4, right: 4),
            child: Row(
              children: [
                const Icon(
                  Icons.dialpad_rounded,
                  size: 15,
                  color: DatafonoFintechColors.inkMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  'Editando Tarjeta $tarjetaActivaNumero',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: DatafonoFintechColors.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              _KeypadButton(label: '1', height: keyHeight, onTap: () => onKeyTap('1')),
              _KeypadButton(label: '2', height: keyHeight, onTap: () => onKeyTap('2')),
              _KeypadButton(label: '3', height: keyHeight, onTap: () => onKeyTap('3')),
            ],
          ),
          Row(
            children: [
              _KeypadButton(label: '4', height: keyHeight, onTap: () => onKeyTap('4')),
              _KeypadButton(label: '5', height: keyHeight, onTap: () => onKeyTap('5')),
              _KeypadButton(label: '6', height: keyHeight, onTap: () => onKeyTap('6')),
            ],
          ),
          Row(
            children: [
              _KeypadButton(label: '7', height: keyHeight, onTap: () => onKeyTap('7')),
              _KeypadButton(label: '8', height: keyHeight, onTap: () => onKeyTap('8')),
              _KeypadButton(label: '9', height: keyHeight, onTap: () => onKeyTap('9')),
            ],
          ),
          Row(
            children: [
              _KeypadButton(
                label: 'C',
                height: keyHeight,
                bg: DatafonoFintechColors.terpelRedSoft,
                hoverBg: const Color(0xFFFEE2E2),
                fg: DatafonoFintechColors.terpelRed,
                borderColor: DatafonoFintechColors.terpelRedBorder,
                onTap: () => onKeyTap('C'),
              ),
              _KeypadButton(label: '0', height: keyHeight, onTap: () => onKeyTap('0')),
              _KeypadButton(label: '000', height: keyHeight, onTap: () => onKeyTap('000')),
              _KeypadButton(
                label: 'Borrar',
                icon: Icons.backspace_outlined,
                height: keyHeight,
                bg: DatafonoFintechColors.surfaceMuted,
                hoverBg: DatafonoFintechColors.border,
                fg: DatafonoFintechColors.inkPrimary,
                onTap: () => onKeyTap('BACK'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KeypadButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final double height;
  final Color? bg;
  final Color? hoverBg;
  final Color? fg;
  final Color? borderColor;
  final VoidCallback onTap;

  const _KeypadButton({
    required this.label,
    this.icon,
    required this.height,
    this.bg,
    this.hoverBg,
    this.fg,
    this.borderColor,
    required this.onTap,
  });

  @override
  State<_KeypadButton> createState() => _KeypadButtonState();
}

class _KeypadButtonState extends State<_KeypadButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final baseBg = widget.bg ?? DatafonoFintechColors.surface;
    final currentBg = _hovered
        ? (widget.hoverBg ?? DatafonoFintechColors.surfaceMuted)
        : baseBg;

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3.5),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: Material(
            color: currentBg,
            borderRadius: BorderRadius.circular(11),
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(11),
              splashColor: DatafonoFintechColors.terpelRed.withValues(alpha: 0.12),
              highlightColor: DatafonoFintechColors.terpelRed.withValues(alpha: 0.06),
              child: Container(
                height: widget.height,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: widget.borderColor ?? DatafonoFintechColors.border,
                  ),
                ),
                alignment: Alignment.center,
                child: widget.icon != null
                    ? Icon(
                        widget.icon,
                        size: 19,
                        color: widget.fg ?? DatafonoFintechColors.inkPrimary,
                      )
                    : Text(
                        widget.label,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: widget.fg ?? DatafonoFintechColors.inkPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Resumen financiero de cuadre para Pago Mixto.
class DatafonoCuadreSummaryCard extends StatelessWidget {
  final double totalOperacion;
  final double totalAsignado;
  final double diferencia;
  final bool cuadreValido;
  final NumberFormat fmtMoney;

  const DatafonoCuadreSummaryCard({
    super.key,
    required this.totalOperacion,
    required this.totalAsignado,
    required this.diferencia,
    required this.cuadreValido,
    required this.fmtMoney,
  });

  @override
  Widget build(BuildContext context) {
    final bool exceso = diferencia <= -1.0;
    final bool pendiente = diferencia >= 1.0;

    Color bg;
    Color border;
    Color accent;
    IconData icon;
    String badgeText;
    String diffLabel;

    if (cuadreValido) {
      bg = DatafonoFintechColors.successSoft;
      border = DatafonoFintechColors.successBorder;
      accent = DatafonoFintechColors.success;
      icon = Icons.check_circle_rounded;
      badgeText = 'Cuadre correcto';
      diffLabel = 'Diferencia';
    } else if (exceso) {
      bg = DatafonoFintechColors.dangerSoft;
      border = DatafonoFintechColors.dangerBorder;
      accent = DatafonoFintechColors.danger;
      icon = Icons.error_outline_rounded;
      badgeText = 'Exceso asignado';
      diffLabel = 'Exceso';
    } else if (pendiente) {
      bg = DatafonoFintechColors.warningSoft;
      border = DatafonoFintechColors.warningBorder;
      accent = DatafonoFintechColors.warning;
      icon = Icons.schedule_rounded;
      badgeText = 'Valor pendiente';
      diffLabel = 'Pendiente';
    } else {
      bg = DatafonoFintechColors.dangerSoft;
      border = DatafonoFintechColors.dangerBorder;
      accent = DatafonoFintechColors.danger;
      icon = Icons.warning_amber_rounded;
      badgeText = 'Revisar montos';
      diffLabel = 'Diferencia';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: accent),
              const SizedBox(width: 7),
              Text(
                'RESUMEN FINANCIERO',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  color: accent,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: border),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'Total venta',
                  value: fmtMoney.format(totalOperacion),
                ),
              ),
              Expanded(
                child: _MetricTile(
                  label: 'Asignado',
                  value: fmtMoney.format(totalAsignado),
                ),
              ),
              Expanded(
                child: _MetricTile(
                  label: diffLabel,
                  value: fmtMoney.format(diferencia.abs()),
                  valueColor: accent,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _MetricTile({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: DatafonoFintechColors.inkSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: valueColor ?? DatafonoFintechColors.inkPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// Banner de error/diagnóstico consistente para respuestas del proveedor.
class DatafonoProviderAlertBanner extends StatelessWidget {
  final String message;

  const DatafonoProviderAlertBanner({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: DatafonoFintechColors.dangerSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: DatafonoFintechColors.dangerBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline_rounded,
              color: DatafonoFintechColors.danger,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: DatafonoFintechColors.danger,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
