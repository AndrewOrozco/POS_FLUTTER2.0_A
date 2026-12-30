import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../controllers/boot_sequence_controller.dart';

/// Escenario central animado del Terminal POS Terpel.
/// Renderiza en CustomPainter:
/// - Iluminación ambiental dinámica según la fase real
/// - Terminal POS ilustrado con chasis biselado, ranura térmica y pantalla viva
/// - Fase 2: Anillo luminoso orbital de conexión
/// - Fase 3: Escudo tecnológico de verificación de licencia
/// - Fase 4: Líneas de datos y partículas convergentes al terminal
/// - Fase 5/6: Encendido luminoso del terminal y confirmación esmeralda
class PosTerminalStage extends StatefulWidget {
  final BootPhase phase;
  final BootStepState serverState;
  final BootStepState licenseState;
  final BootStepState stationState;
  final double size;

  const PosTerminalStage({
    super.key,
    required this.phase,
    required this.serverState,
    required this.licenseState,
    required this.stationState,
    this.size = 260,
  });

  @override
  State<PosTerminalStage> createState() => _PosTerminalStageState();
}

class _PosTerminalStageState extends State<PosTerminalStage>
    with TickerProviderStateMixin {
  late final AnimationController _ambientCtrl;
  late final AnimationController _wakeCtrl;
  late final AnimationController _powerCtrl;

  @override
  void initState() {
    super.initState();
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();

    _wakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..forward();

    _powerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
  }

  @override
  void didUpdateWidget(covariant PosTerminalStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.phase != oldWidget.phase) {
      if (widget.phase == BootPhase.preparing || widget.phase == BootPhase.ready) {
        _powerCtrl.forward();
      } else if (widget.phase == BootPhase.connecting) {
        _powerCtrl.reset();
      }
    }
  }

  @override
  void dispose() {
    _ambientCtrl.dispose();
    _wakeCtrl.dispose();
    _powerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: Listenable.merge([_ambientCtrl, _wakeCtrl, _powerCtrl]),
        builder: (context, _) {
          final wakeT = Curves.easeOutCubic.transform(_wakeCtrl.value);
          final powerT = Curves.easeOutCubic.transform(_powerCtrl.value);

          return Transform.translate(
            offset: Offset(0, (1 - wakeT) * 18),
            child: Opacity(
              opacity: wakeT.clamp(0.0, 1.0),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: Size.square(widget.size),
                    painter: _PosTerminalPainter(
                      phase: widget.phase,
                      t: _ambientCtrl.value,
                      wakeT: wakeT,
                      powerT: powerT,
                      serverOk: widget.serverState == BootStepState.completed,
                      licenseOk: widget.licenseState == BootStepState.completed,
                    ),
                  ),
                  // Indicador central dentro de la pantalla del terminal (AnimatedSwitcher nativo)
                  Positioned(
                    top: widget.size * 0.30,
                    child: SizedBox(
                      width: widget.size * 0.30,
                      height: widget.size * 0.25,
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 350),
                          switchInCurve: Curves.easeOutBack,
                          switchOutCurve: Curves.easeIn,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.78, end: 1.0).animate(anim),
                              child: child,
                            ),
                          ),
                          child: _buildScreenIcon(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildScreenIcon() {
    switch (widget.phase) {
      case BootPhase.waking:
        return Icon(
          Icons.power_settings_new_rounded,
          key: const ValueKey('waking'),
          size: widget.size * 0.11,
          color: Colors.white.withValues(alpha: 0.28),
        );
      case BootPhase.connecting:
        return Icon(
          widget.serverState == BootStepState.completed
              ? Icons.cloud_done_rounded
              : Icons.wifi_tethering_rounded,
          key: ValueKey('conn_${widget.serverState}'),
          size: widget.size * 0.12,
          color: widget.serverState == BootStepState.completed
              ? const Color(0xFF10B981)
              : const Color(0xFFFF8A00),
        );
      case BootPhase.verifyingLicense:
        return Icon(
          widget.licenseState == BootStepState.completed
              ? Icons.verified_user_rounded
              : Icons.shield_outlined,
          key: ValueKey('lic_${widget.licenseState}'),
          size: widget.size * 0.13,
          color: widget.licenseState == BootStepState.completed
              ? const Color(0xFF10B981)
              : const Color(0xFFFDB913),
        );
      case BootPhase.syncingStation:
        return Icon(
          Icons.local_gas_station_rounded,
          key: const ValueKey('sync'),
          size: widget.size * 0.125,
          color: const Color(0xFFFF6B00),
        );
      case BootPhase.preparing:
        return Icon(
          Icons.bolt_rounded,
          key: const ValueKey('prep'),
          size: widget.size * 0.13,
          color: const Color(0xFFFDB913),
        );
      case BootPhase.ready:
        return Container(
          key: const ValueKey('ready'),
          padding: EdgeInsets.all(widget.size * 0.03),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF10B981).withValues(alpha: 0.18),
            border: Border.all(color: const Color(0xFF10B981), width: 1.8),
          ),
          child: Icon(
            Icons.check_rounded,
            size: widget.size * 0.11,
            color: const Color(0xFF10B981),
          ),
        );
      case BootPhase.needsLicense:
        return Icon(
          Icons.lock_outline_rounded,
          key: const ValueKey('needs_lic'),
          size: widget.size * 0.12,
          color: const Color(0xFFFDB913),
        );
      case BootPhase.connectionError:
        return Icon(
          Icons.wifi_off_rounded,
          key: const ValueKey('conn_err'),
          size: widget.size * 0.12,
          color: const Color(0xFFEF4444),
        );
    }
  }
}

class _PosTerminalPainter extends CustomPainter {
  final BootPhase phase;
  final double t;
  final double wakeT;
  final double powerT;
  final bool serverOk;
  final bool licenseOk;

  _PosTerminalPainter({
    required this.phase,
    required this.t,
    required this.wakeT,
    required this.powerT,
    required this.serverOk,
    required this.licenseOk,
  });

  Color get _phaseAccent {
    switch (phase) {
      case BootPhase.waking:
        return const Color(0xFFBA0C2F);
      case BootPhase.connecting:
        return serverOk ? const Color(0xFF10B981) : const Color(0xFFFF6B00);
      case BootPhase.verifyingLicense:
        return licenseOk ? const Color(0xFF10B981) : const Color(0xFFFDB913);
      case BootPhase.syncingStation:
        return const Color(0xFFFF6B00);
      case BootPhase.preparing:
        return const Color(0xFFFDB913);
      case BootPhase.ready:
        return const Color(0xFF10B981);
      case BootPhase.needsLicense:
        return const Color(0xFFFDB913);
      case BootPhase.connectionError:
        return const Color(0xFFEF4444);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.43;

    // 1. Iluminación ambiental detrás del terminal
    _drawAmbientHalo(canvas, center, radius);

    // 2. Anillos técnicos de profundidad
    _drawTechRings(canvas, center, radius);

    // 3. Efectos específicos de fase (órbitas, escudo, flujo de datos, onda de encendido)
    if (phase == BootPhase.connecting) {
      _drawConnectionOrbit(canvas, center, radius);
    } else if (phase == BootPhase.verifyingLicense) {
      _drawSecurityPulse(canvas, center, radius);
    } else if (phase == BootPhase.syncingStation) {
      _drawDataStreams(canvas, center, radius);
    } else if (phase == BootPhase.preparing || phase == BootPhase.ready) {
      _drawPowerWave(canvas, center, radius);
    }

    // 4. Terminal POS ilustrado en perspectiva 3D minimalista
    _drawPosTerminal(canvas, size, center);
  }

  void _drawAmbientHalo(Canvas canvas, Offset center, double radius) {
    final pulse = 0.92 + 0.08 * math.sin(t * 2 * math.pi);
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          _phaseAccent.withValues(alpha: 0.26 * wakeT),
          _phaseAccent.withValues(alpha: 0.06 * wakeT),
          Colors.transparent,
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius * 1.25 * pulse));
    canvas.drawCircle(center, radius * 1.25 * pulse, haloPaint);
  }

  void _drawTechRings(Canvas canvas, Offset center, double radius) {
    final outerRing = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = Colors.white.withValues(alpha: 0.07);
    canvas.drawCircle(center, radius, outerRing);

    final innerRing = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = _phaseAccent.withValues(alpha: 0.16);
    canvas.drawCircle(center, radius * 0.84, innerRing);
  }

  /// Fase 2: Anillo luminoso orbital con estela y nodo satelital
  void _drawConnectionOrbit(Canvas canvas, Offset center, double radius) {
    final angle = t * 2 * math.pi;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final sweepPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * math.pi,
        colors: [
          Colors.transparent,
          _phaseAccent.withValues(alpha: 0.15),
          _phaseAccent,
          const Color(0xFFFDB913),
        ],
        stops: const [0.0, 0.55, 0.88, 1.0],
        transform: GradientRotation(angle),
      ).createShader(rect);

    canvas.drawArc(rect, angle + math.pi * 0.9, math.pi * 1.1, false, sweepPaint);

    // Nodo luminoso principal en la punta de la órbita
    final dotAngle = angle + 2 * math.pi;
    final dotPos = Offset(
      center.dx + radius * math.cos(dotAngle),
      center.dy + radius * math.sin(dotAngle),
    );
    canvas.drawCircle(
      dotPos,
      7.5,
      Paint()..color = _phaseAccent.withValues(alpha: 0.28),
    );
    canvas.drawCircle(
      dotPos,
      3.5,
      Paint()..color = Colors.white,
    );
  }

  /// Fase 3: Ondas concéntricas de verificación de seguridad
  void _drawSecurityPulse(Canvas canvas, Offset center, double radius) {
    for (int i = 0; i < 2; i++) {
      final localT = (t + i * 0.5) % 1.0;
      final r = radius * (0.58 + 0.44 * localT);
      final alpha = (1.0 - localT) * 0.38;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..color = _phaseAccent.withValues(alpha: alpha),
      );
    }
  }

  /// Fase 4: Líneas de datos y partículas Terpel (rojo, naranja, amarillo) hacia el terminal
  void _drawDataStreams(Canvas canvas, Offset center, double radius) {
    const colors = [
      Color(0xFFBA0C2F),
      Color(0xFFFF6B00),
      Color(0xFFFDB913),
      Color(0xFFBA0C2F),
      Color(0xFFFF6B00),
      Color(0xFFFDB913),
    ];

    for (int i = 0; i < 6; i++) {
      final baseAngle = (i * math.pi / 3) - math.pi / 6;
      final start = Offset(
        center.dx + radius * 1.05 * math.cos(baseAngle),
        center.dy + radius * 1.05 * math.sin(baseAngle),
      );
      final end = Offset(
        center.dx + radius * 0.32 * math.cos(baseAngle),
        center.dy + radius * 0.32 * math.sin(baseAngle),
      );

      // Línea guía sutil
      canvas.drawLine(
        start,
        end,
        Paint()
          ..strokeWidth = 1.0
          ..color = colors[i].withValues(alpha: 0.16),
      );

      // Partícula viajando desde el perímetro hacia el terminal
      final pT = (t + i * 0.17) % 1.0;
      final eased = Curves.easeInOut.transform(pT);
      final pos = Offset.lerp(start, end, eased)!;
      final alpha = math.sin(pT * math.pi);

      canvas.drawCircle(
        pos,
        5.5,
        Paint()..color = colors[i].withValues(alpha: 0.35 * alpha),
      );
      canvas.drawCircle(
        pos,
        2.5,
        Paint()..color = Colors.white.withValues(alpha: 0.9 * alpha),
      );
    }
  }

  /// Fase 5/6: Onda expansiva luminosa al encender el terminal
  void _drawPowerWave(Canvas canvas, Offset center, double radius) {
    final waveR = radius * (0.55 + 0.55 * powerT);
    final alpha = (1.0 - powerT) * 0.45;
    if (alpha > 0.01) {
      canvas.drawCircle(
        center,
        waveR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = _phaseAccent.withValues(alpha: alpha),
      );
    }
    if (phase == BootPhase.ready) {
      canvas.drawCircle(
        center,
        radius * 0.92,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = const Color(0xFF10B981).withValues(alpha: 0.55),
      );
    }
  }

  /// Ilustración vectorial 3D limpia del Terminal POS
  void _drawPosTerminal(Canvas canvas, Size size, Offset center) {
    final w = size.width * 0.42;
    final h = size.height * 0.54;
    final left = center.dx - w / 2;
    final top = center.dy - h / 2 + size.height * 0.02;

    // Sombra de contacto inferior
    final shadowRect = Rect.fromCenter(
      center: Offset(center.dx, top + h + 10),
      width: w * 0.88,
      height: 14,
    );
    canvas.drawOval(
      shadowRect,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Ranura superior de impresora térmica + tirilla asomando al encender
    final slotRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left + w * 0.16, top - 7, w * 0.68, 12),
      const Radius.circular(5),
    );
    canvas.drawRRect(slotRect, Paint()..color = const Color(0xFF0A0D12));

    if (phase == BootPhase.preparing || phase == BootPhase.ready) {
      final ticketH = 12.0 * powerT;
      final ticketRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left + w * 0.24, top - 6 - ticketH, w * 0.52, ticketH + 4),
        const Radius.circular(2),
      );
      canvas.drawRRect(
        ticketRect,
        Paint()..color = Colors.white.withValues(alpha: 0.85 * powerT),
      );
    }

    // Chasis 3D biselado (borde lateral inferior para profundidad)
    final depthRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top + 5, w, h),
      const Radius.circular(18),
    );
    canvas.drawRRect(depthRect, Paint()..color = const Color(0xFF090B10));

    // Cuerpo principal metálico carbón
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, w, h),
      const Radius.circular(18),
    );
    final bodyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF282E3D),
          Color(0xFF171B24),
          Color(0xFF10131A),
        ],
      ).createShader(bodyRect.outerRect);
    canvas.drawRRect(bodyRect, bodyPaint);

    // Borde especular del chasis
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.22),
            _phaseAccent.withValues(alpha: 0.25),
          ],
        ).createShader(bodyRect.outerRect),
    );

    // Pantalla integrada del POS
    final screenMargin = w * 0.10;
    final screenRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        left + screenMargin,
        top + h * 0.11,
        w - screenMargin * 2,
        h * 0.50,
      ),
      const Radius.circular(11),
    );

    final screenLit = phase == BootPhase.preparing || phase == BootPhase.ready;
    final screenPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: screenLit
            ? [
                const Color(0xFF14242E),
                const Color(0xFF0E1A22),
              ]
            : [
                const Color(0xFF0B0E15),
                const Color(0xFF121722),
              ],
      ).createShader(screenRect.outerRect);
    canvas.drawRRect(screenRect, screenPaint);

    // Borde luminoso sutil de pantalla
    canvas.drawRRect(
      screenRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = _phaseAccent.withValues(alpha: screenLit ? 0.65 : 0.22),
    );

    // Reflejo diagonal de cristal en la pantalla
    canvas.save();
    canvas.clipRRect(screenRect);
    final glossPath = Path()
      ..moveTo(screenRect.left, screenRect.top)
      ..lineTo(screenRect.left + screenRect.width * 0.55, screenRect.top)
      ..lineTo(screenRect.left + screenRect.width * 0.15, screenRect.bottom)
      ..lineTo(screenRect.left, screenRect.bottom)
      ..close();
    canvas.drawPath(
      glossPath,
      Paint()..color = Colors.white.withValues(alpha: 0.045),
    );
    canvas.restore();

    // Teclado minimalista del terminal (3x3 puntos técnicos sutiles)
    final padTop = top + h * 0.68;
    final padW = w - screenMargin * 2;
    final colStep = padW / 3;
    final rowStep = (h * 0.20) / 3;
    final keyPaint = Paint()..color = Colors.white.withValues(alpha: 0.11);

    for (int r = 0; r < 3; r++) {
      for (int c = 0; c < 3; c++) {
        final kx = left + screenMargin + c * colStep + colStep * 0.16;
        final ky = padTop + r * rowStep;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(kx, ky, colStep * 0.68, rowStep * 0.55),
            const Radius.circular(3),
          ),
          keyPaint,
        );
      }
    }

    // LED de estado inferior (rojo Terpel → verde esmeralda al estar listo)
    final ledColor = phase == BootPhase.ready
        ? const Color(0xFF10B981)
        : (phase == BootPhase.connectionError
            ? const Color(0xFFEF4444)
            : const Color(0xFFBA0C2F));
    final ledCenter = Offset(center.dx, top + h - 10);
    canvas.drawCircle(ledCenter, 5.5, Paint()..color = ledColor.withValues(alpha: 0.30));
    canvas.drawCircle(ledCenter, 2.4, Paint()..color = ledColor);
  }

  @override
  bool shouldRepaint(covariant _PosTerminalPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.wakeT != wakeT ||
      oldDelegate.powerT != powerT ||
      oldDelegate.phase != phase ||
      oldDelegate.serverOk != serverOk ||
      oldDelegate.licenseOk != licenseOk;
}
