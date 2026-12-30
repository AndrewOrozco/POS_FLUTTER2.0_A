import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/config/app_env.dart';
import '../../../../core/providers/eds_provider.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../home/presentation/pages/home_page.dart';
import '../../../licencia/presentation/pages/license_page.dart';
import '../../../licencia/providers/license_provider.dart';
import '../../../status_pump/presentation/providers/status_pump_provider.dart';
import '../controllers/boot_sequence_controller.dart';
import '../widgets/pos_terminal_stage.dart';

/// Pantalla de arranque cinematográfica Terpel POS.
/// Separa la lógica real de inicialización ([BootSequenceController]) de la
/// composición visual ([PosTerminalStage] + transiciones nativas).
class BootSplashPage extends StatefulWidget {
  const BootSplashPage({super.key});

  @override
  State<BootSplashPage> createState() => _BootSplashPageState();
}

class _BootSplashPageState extends State<BootSplashPage>
    with SingleTickerProviderStateMixin {
  late final BootSequenceController _bootCtrl;
  late final AnimationController _brandCtrl;
  late final Animation<double> _brandFade;
  late final Animation<double> _brandSlide;

  @override
  void initState() {
    super.initState();
    _bootCtrl = BootSequenceController();

    _brandCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
    _brandFade = CurvedAnimation(parent: _brandCtrl, curve: Curves.easeOut);
    _brandSlide = Tween<double>(begin: -14.0, end: 0.0).animate(
      CurvedAnimation(parent: _brandCtrl, curve: Curves.easeOutCubic),
    );
    _brandCtrl.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _bootCtrl.start(
        licenseProvider: context.read<LicenseProvider>(),
        edsProvider: context.read<EdsProvider>(),
        sessionProvider: context.read<SessionProvider>(),
        pumpProvider: context.read<StatusPumpProvider>(),
        onNavigateHome: () => _navigateSmoothly(const HomePage()),
        onNavigateLicense: () =>
            _navigateSmoothly(const TerpelLicensePage(fromSettings: false)),
      );
    });
  }

  @override
  void dispose() {
    _bootCtrl.dispose();
    _brandCtrl.dispose();
    super.dispose();
  }

  void _navigateSmoothly(Widget destination) {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 480),
          pageBuilder: (_, __, ___) => destination,
          transitionsBuilder: (_, animation, __, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeInOutCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: child,
            );
          },
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_bootCtrl, _brandCtrl]),
      builder: (context, _) {
        final phase = _bootCtrl.phase;

        return Scaffold(
          backgroundColor: const Color(0xFF090B10),
          body: Stack(
            fit: StackFit.expand,
            children: [
              // Fondo carbón con gradiente sutil + iluminación ambiental centrada
              _buildBackground(phase),

              // Contenido principal centrado horizontal y verticalmente, adaptable al espacio disponible
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final h = constraints.maxHeight;

                    final isCompact = w < 520;
                    final isTablet = w >= 520 && w < 900;
                    final isShort = h < 620;

                    final contentMaxWidth = isCompact
                        ? w
                        : (isTablet ? 560.0 : 620.0);

                    // Tamaño del terminal POS proporcional al espacio disponible sin estirarse
                    final stageFromH = h * (isShort ? 0.34 : 0.36);
                    final stageFromW = w * (isCompact ? 0.56 : 0.32);
                    final stageSize = math
                        .min(stageFromH, stageFromW)
                        .clamp(168.0, 290.0);

                    final hPad = isCompact ? 20.0 : (isTablet ? 32.0 : 40.0);
                    final vPad = isShort ? 16.0 : 28.0;
                    final gapBrandToStage = isShort ? 12.0 : (isCompact ? 18.0 : 24.0);
                    final gapStageToText = isShort ? 10.0 : 18.0;
                    final gapTextToNodes = isShort ? 18.0 : (isCompact ? 24.0 : 30.0);

                    return SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: w,
                          minHeight: h,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: contentMaxWidth),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: hPad,
                                vertical: vPad,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  // ── FASE 1: MARCA TERPEL POS ──
                                  Transform.translate(
                                    offset: Offset(0, _brandSlide.value),
                                    child: Opacity(
                                      opacity: _brandFade.value,
                                      child: _buildBrandHeader(
                                        isCompact: isCompact,
                                        isShort: isShort,
                                      ),
                                    ),
                                  ),

                                  SizedBox(height: gapBrandToStage),

                                  // ── ESCENARIO CENTRAL PROTAGONISTA: TERMINAL POS + ANILLO ORBITAL ──
                                  Center(
                                    child: PosTerminalStage(
                                      phase: phase,
                                      serverState: _bootCtrl.serverState,
                                      licenseState: _bootCtrl.licenseState,
                                      stationState: _bootCtrl.stationState,
                                      size: stageSize,
                                    ),
                                  ),

                                  SizedBox(height: gapStageToText),

                                  // ── MENSAJERÍA REAL DE LA FASE ACTUAL ──
                                  _buildPhaseMessaging(
                                    isCompact: isCompact,
                                    isShort: isShort,
                                  ),

                                  if (phase == BootPhase.connectionError) ...[
                                    const SizedBox(height: 18),
                                    _buildRetryBanner(),
                                  ],

                                  SizedBox(height: gapTextToNodes),

                                  // ── ETAPAS DE INICIALIZACIÓN (COMPACTAS Y CENTRADAS) ──
                                  _buildTelemetryNodes(
                                    isCompact: isCompact,
                                    availableWidth:
                                        math.min(w, contentMaxWidth) - hPad * 2,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBackground(BootPhase phase) {
    final accentGlow = phase == BootPhase.ready
        ? const Color(0xFF10B981)
        : (phase == BootPhase.connectionError
            ? const Color(0xFFEF4444)
            : const Color(0xFFBA0C2F));

    return Stack(
      fit: StackFit.expand,
      children: [
        Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.08),
              radius: 1.15,
              colors: [
                Color(0xFF141824),
                Color(0xFF0D1018),
                Color(0xFF080A0F),
              ],
              stops: [0.0, 0.55, 1.0],
            ),
          ),
        ),
        // Grilla arquitectónica ultra-sutil
        CustomPaint(
          size: Size.infinite,
          painter: _SubtleGridPainter(),
        ),
        // Iluminación ambiental centrada detrás del escenario principal
        IgnorePointer(
          child: Align(
            alignment: const Alignment(0, -0.08),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              width: 640,
              height: 640,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    accentGlow.withValues(alpha: 0.16),
                    const Color(0xFFFF6B00).withValues(alpha: 0.05),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.42, 1.0],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBrandHeader({
    required bool isCompact,
    required bool isShort,
  }) {
    final logoSize = isShort ? 38.0 : (isCompact ? 42.0 : 48.0);
    final titleSize = isShort ? 19.0 : (isCompact ? 20.0 : 24.0);

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Símbolo Terpel con iluminación suave
        Container(
          width: logoSize,
          height: logoSize,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFBA0C2F).withValues(alpha: 0.45),
                blurRadius: 20,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Image.asset(
            'assets/icons/terpel/Terpel_logosimbolo_rojo.png',
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(width: 14),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'TERPEL POS',
              style: TextStyle(
                color: Colors.white,
                fontSize: titleSize,
                fontWeight: FontWeight.w800,
                letterSpacing: isCompact ? 2.6 : 3.4,
                height: 1.05,
              ),
            ),
            const SizedBox(height: 5),
            // Acento tricolor Terpel (rojo → naranja → amarillo)
            Container(
              width: isCompact ? 76 : 92,
              height: 2.5,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFFBA0C2F),
                    Color(0xFFFF6B00),
                    Color(0xFFFDB913),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPhaseMessaging({
    required bool isCompact,
    required bool isShort,
  }) {
    final isReady = _bootCtrl.phase == BootPhase.ready;
    final isError = _bootCtrl.phase == BootPhase.connectionError;

    final titleColor = isReady
        ? const Color(0xFF34D399)
        : (isError ? const Color(0xFFFCA5A5) : Colors.white);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 340),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.12),
              end: Offset.zero,
            ).animate(anim),
            child: child,
          ),
        ),
        child: Column(
          key: ValueKey('${_bootCtrl.phase}_${_bootCtrl.headline}'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              _bootCtrl.headline,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: titleColor,
                fontSize: isShort ? 18.5 : (isCompact ? 19.5 : 23.5),
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _bootCtrl.detail,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.60),
                fontSize: isCompact ? 13 : 14.5,
                fontWeight: FontWeight.w400,
                letterSpacing: 0.15,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRetryBanner() {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFEF4444).withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: const Color(0xFFEF4444).withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_bootCtrl.errorMessage != null)
              Text(
                _bootCtrl.errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82),
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  height: 42,
                  child: ElevatedButton.icon(
                    onPressed: _bootCtrl.runSequence,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text(
                      'Reintentar conexión',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFBA0C2F),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: _showServerConfigDialog,
                    icon: const Icon(Icons.dns_rounded, size: 17),
                    label: const Text(
                      'Configurar servidor',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white.withValues(alpha: 0.90),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.24),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showServerConfigDialog() async {
    _bootCtrl.pauseAutoRetry();

    final result = await showDialog<String?>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _ServerConfigDialog(
        initialHost: AppEnv.hasCustomHost ? AppEnv.hostConsultas : '',
        currentEndpoint: '${AppEnv.hostConsultas}:${AppEnv.portConsultas}',
        hasCustomHost: AppEnv.hasCustomHost,
      ),
    );

    if (!mounted) return;

    if (result == '__RESET__') {
      await _bootCtrl.updateServerHost(null);
    } else if (result != null && result.isNotEmpty) {
      await _bootCtrl.updateServerHost(result);
    } else {
      // Usuario canceló: retomar reintento normal
      _bootCtrl.runSequence();
    }
  }

  Widget _buildTelemetryNodes({
    required bool isCompact,
    required double availableWidth,
  }) {
    final isVeryNarrow = availableWidth < 330;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(
              horizontal: isVeryNarrow ? 8 : (isCompact ? 12 : 16),
              vertical: isCompact ? 10 : 12,
            ),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.07),
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: math.max(availableWidth - (isCompact ? 24.0 : 32.0), 290.0)
                    .clamp(290.0, 428.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _nodeChip('Servidor', _bootCtrl.serverState, isCompact),
                    _nodeConnector(
                        _bootCtrl.serverState == BootStepState.completed),
                    _nodeChip('Licencia', _bootCtrl.licenseState, isCompact),
                    _nodeConnector(
                        _bootCtrl.licenseState == BootStepState.completed),
                    _nodeChip('Estación', _bootCtrl.stationState, isCompact),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Terpel · Plataforma Operativa Segura',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.32),
              fontSize: 11,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _nodeChip(String label, BootStepState state, bool isMobile) {
    Color dotColor;
    Color textColor;
    IconData? icon;

    switch (state) {
      case BootStepState.pending:
        dotColor = Colors.white.withValues(alpha: 0.18);
        textColor = Colors.white.withValues(alpha: 0.38);
        break;
      case BootStepState.running:
        dotColor = const Color(0xFFFDB913);
        textColor = Colors.white;
        break;
      case BootStepState.completed:
        dotColor = const Color(0xFF10B981);
        textColor = Colors.white.withValues(alpha: 0.90);
        icon = Icons.check_rounded;
        break;
      case BootStepState.error:
        dotColor = const Color(0xFFEF4444);
        textColor = const Color(0xFFFCA5A5);
        icon = Icons.priority_high_rounded;
        break;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 10 : 12,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: state == BootStepState.running
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: state == BootStepState.running
              ? dotColor.withValues(alpha: 0.55)
              : (state == BootStepState.completed
                  ? dotColor.withValues(alpha: 0.35)
                  : Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state == BootStepState.running)
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: Color(0xFFFDB913),
              ),
            )
          else if (icon != null)
            Icon(icon, size: 13, color: dotColor)
          else
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(
              color: textColor,
              fontSize: isMobile ? 11.5 : 12,
              fontWeight: state == BootStepState.pending
                  ? FontWeight.w500
                  : FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _nodeConnector(bool active) {
    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        height: 1.5,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        color: active
            ? const Color(0xFF10B981).withValues(alpha: 0.55)
            : Colors.white.withValues(alpha: 0.10),
      ),
    );
  }
}

class _ServerConfigDialog extends StatefulWidget {
  final String initialHost;
  final String currentEndpoint;
  final bool hasCustomHost;

  const _ServerConfigDialog({
    required this.initialHost,
    required this.currentEndpoint,
    required this.hasCustomHost,
  });

  @override
  State<_ServerConfigDialog> createState() => _ServerConfigDialogState();
}

class _ServerConfigDialogState extends State<_ServerConfigDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialHost);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String? value) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF141824),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFBA0C2F).withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.dns_rounded,
              color: Color(0xFFFF6B00),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Servidor de la Estación',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ingresa la dirección IP del equipo donde corre Terpel POS en tu red Wi-Fi.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.68),
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
              decoration: InputDecoration(
                labelText: 'IP del servidor POS',
                labelStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.60),
                ),
                hintText: 'Ej: 192.168.80.29',
                hintStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.30),
                ),
                prefixIcon: Icon(
                  Icons.lan_rounded,
                  color: Colors.white.withValues(alpha: 0.55),
                  size: 20,
                ),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.05),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: Color(0xFFFF6B00),
                    width: 1.5,
                  ),
                ),
              ),
              onSubmitted: (val) => _submit(val.trim()),
            ),
            const SizedBox(height: 10),
            Text(
              'Actual: ${widget.currentEndpoint}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.42),
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        if (widget.hasCustomHost)
          TextButton(
            onPressed: () => _submit('__RESET__'),
            child: Text(
              'Usar local (127.0.0.1)',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.65),
                fontSize: 12.5,
              ),
            ),
          ),
        TextButton(
          onPressed: () => _submit(null),
          child: Text(
            'Cancelar',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.60),
            ),
          ),
        ),
        ElevatedButton(
          onPressed: () => _submit(_controller.text.trim()),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFBA0C2F),
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: const Text(
            'Guardar y conectar',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _SubtleGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.025)
      ..strokeWidth = 1.0;

    const step = 48.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
