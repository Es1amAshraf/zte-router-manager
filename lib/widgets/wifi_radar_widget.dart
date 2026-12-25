import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../models/router_models.dart';

class WifiRadarWidget extends StatefulWidget {
  final List<ConnectedDevice> devices;
  final String Function(ConnectedDevice) nameResolver;
  final bool Function(ConnectedDevice) isStranger;
  final String title;
  final void Function(ConnectedDevice)? onDeviceTap;

  const WifiRadarWidget({
    super.key,
    required this.devices,
    required this.nameResolver,
    required this.isStranger,
    required this.title,
    this.onDeviceTap,
  });

  @override
  State<WifiRadarWidget> createState() => _WifiRadarWidgetState();
}

class _WifiRadarWidgetState extends State<WifiRadarWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final TransformationController _transformController = TransformationController();
  bool _isZoomed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    _transformController.addListener(_onTransformChanged);
  }

  void _onTransformChanged() {
    final scale = _transformController.value.getMaxScaleOnAxis();
    final zoomed = scale > 1.05;
    if (zoomed != _isZoomed && mounted) {
      setState(() => _isZoomed = zoomed);
    }
  }

  void _resetZoom() {
    _transformController.value = Matrix4.identity();
  }

  @override
  void dispose() {
    _transformController.removeListener(_onTransformChanged);
    _transformController.dispose();
    _controller.dispose();
    super.dispose();
  }

  static List<Offset> computeDevicePositions(List<ConnectedDevice> devices, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 14;
    final positions = <Offset>[];
    for (var i = 0; i < devices.length; i++) {
      final d = devices[i];
      final hash = d.macAddress.codeUnits.fold<int>(0, (p, c) => (p * 31 + c) & 0xFFFF);
      final angle = ((hash % 360) + i * 37) * math.pi / 180.0;
      final is5g = d.interfaceAlias.contains('5') || d.interfaceAlias.contains('6');
      final distFactor = is5g ? 0.42 + ((hash % 20) / 100.0) : 0.72 + ((hash % 20) / 100.0);
      positions.add(Offset(
        center.dx + radius * distFactor * math.cos(angle),
        center.dy + radius * distFactor * math.sin(angle),
      ));
    }
    return positions;
  }

  void _handleTapUp(TapUpDetails details, Size size) {
    if (widget.onDeviceTap == null || widget.devices.isEmpty) return;
    final positions = computeDevicePositions(widget.devices, size);
    const hitRadius = 26.0;
    ConnectedDevice? closest;
    double bestDist = hitRadius;
    for (var i = 0; i < positions.length; i++) {
      final dist = (positions[i] - details.localPosition).distance;
      if (dist <= bestDist) {
        bestDist = dist;
        closest = widget.devices[i];
      }
    }
    if (closest != null) {
      widget.onDeviceTap!(closest);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF061E1D) : const Color(0xFF082C2A);

    return Card(
      clipBehavior: Clip.antiAlias,
      color: bgColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.tealAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isZoomed)
                      IconButton(
                        icon: const Icon(Icons.center_focus_strong, color: Colors.tealAccent, size: 20),
                        tooltip: 'Reset Zoom',
                        visualDensity: VisualDensity.compact,
                        onPressed: _resetZoom,
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.tealAccent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${widget.devices.where((d) => d.isOnline).length}/${widget.devices.length} LIVE',
                        style: const TextStyle(
                          color: Colors.tealAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 260,
              width: double.infinity,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(constraints.maxWidth, constraints.maxHeight);
                  return InteractiveViewer(
                    transformationController: _transformController,
                    minScale: 1.0,
                    maxScale: 4.0,
                    boundaryMargin: const EdgeInsets.all(24),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onDoubleTap: _resetZoom,
                      onTapUp: (details) => _handleTapUp(details, size),
                      child: AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) {
                          return CustomPaint(
                            size: size,
                            painter: _RadarPainter(
                              sweepAngle: _controller.value * 2 * math.pi,
                              devices: widget.devices,
                              nameResolver: widget.nameResolver,
                              isStranger: widget.isStranger,
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            const Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                _LegendDot(color: Colors.cyanAccent, label: '5 GHz'),
                _LegendDot(color: Colors.tealAccent, label: '2.4 GHz'),
                _LegendDot(color: Colors.amberAccent, label: 'Stranger'),
                _LegendDot(color: Color(0xFF94A3B8), label: 'Offline'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }
}

class _RadarPainter extends CustomPainter {
  final double sweepAngle;
  final List<ConnectedDevice> devices;
  final String Function(ConnectedDevice) nameResolver;
  final bool Function(ConnectedDevice) isStranger;

  _RadarPainter({
    required this.sweepAngle,
    required this.devices,
    required this.nameResolver,
    required this.isStranger,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 14;

    final ringPaint = Paint()
      ..color = Colors.tealAccent.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(center, radius * (i / 4), ringPaint);
    }

    // Crosshairs
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      ringPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy + radius),
      ringPaint,
    );

    // Rotating sweep cone
    final sweepPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi / 2.2,
        colors: [
          Colors.tealAccent.withValues(alpha: 0.0),
          Colors.tealAccent.withValues(alpha: 0.35),
        ],
        transform: GradientRotation(sweepAngle),
      ).createShader(Rect.fromCircle(center: center, radius: radius));

    canvas.drawCircle(center, radius, sweepPaint);

    // Center router beacon
    canvas.drawCircle(
      center,
      6,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      center,
      11,
      Paint()
        ..color = Colors.tealAccent.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Plot devices deterministically by MAC hash
    final positions = _WifiRadarWidgetState.computeDevicePositions(devices, size);
    for (var i = 0; i < devices.length; i++) {
      final d = devices[i];
      final is5g = d.interfaceAlias.contains('5') || d.interfaceAlias.contains('6');
      final pt = positions[i];

      final stranger = isStranger(d);
      final dotColor = !d.isOnline
          ? const Color(0xFF94A3B8)
          : stranger
              ? Colors.amberAccent
              : (is5g ? Colors.cyanAccent : Colors.tealAccent);

      canvas.drawCircle(
        pt,
        9,
        Paint()..color = dotColor.withValues(alpha: d.isOnline ? 0.24 : 0.12),
      );
      canvas.drawCircle(
        pt,
        4.5,
        Paint()..color = d.isOnline ? dotColor : dotColor.withValues(alpha: 0.55),
      );

      final label = nameResolver(d);
      final shortLabel = label.length > 12 ? '${label.substring(0, 11)}…' : label;
      final tp = TextPainter(
        text: TextSpan(
          text: shortLabel,
          style: TextStyle(
            color: d.isOnline ? Colors.white : Colors.white54,
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pt.dx - tp.width / 2, pt.dy + 8));
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) => true;
}
