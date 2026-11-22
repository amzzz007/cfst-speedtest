import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// 测速进度环（对应设计稿的环形中控）：
/// 显示百分比、阶段说明、用时；支持空闲 / 运行中 / 完成三态。
class ProgressRing extends StatelessWidget {
  final double ratio; // 0~1
  final String centerTop; // 34%
  final String centerMid; // 延迟测速 408/1200
  final String centerBottom; // 用时 01:12
  final bool running;
  final double size;

  const ProgressRing({
    super.key,
    required this.ratio,
    required this.centerTop,
    required this.centerMid,
    required this.centerBottom,
    this.running = false,
    this.size = 236,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      // 进度来自引擎 stdout 的离散跳变（每测完一个 IP 才更新一次），
      // 直接赋给圆弧会一格一格地跳。用 TweenAnimationBuilder 补间让它平滑转动。
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: ratio.clamp(0.0, 1.0)),
        duration: running
            ? const Duration(milliseconds: 420)
            : const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, animatedRatio, _) {
          return CustomPaint(
            painter: _RingPainter(ratio: animatedRatio, running: running),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    centerTop,
                    style: TextStyle(
                      fontSize: size * 0.155,
                      height: 1.05,
                      fontWeight: FontWeight.w600,
                      color: CfstColors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    centerMid,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.3,
                      color: CfstColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    centerBottom,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: CfstColors.primarySoft,
                      fontWeight: FontWeight.w500,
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
}

class _RingPainter extends CustomPainter {
  final double ratio;
  final bool running;
  _RingPainter({required this.ratio, required this.running});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 6;
    const strokeW = 9.0;

    // 轨道
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFF0E5D9);
    canvas.drawCircle(center, radius, track);

    if (ratio <= 0) return;

    // 进度弧（从 -90° 起顺时针）
    final rect = Rect.fromCircle(center: center, radius: radius);
    final sweep = 2 * math.pi * ratio;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..shader = ui.Gradient.sweep(
        center,
        const [CfstColors.primary, CfstColors.regionDeep, CfstColors.primary],
        const [0.0, 0.5, 1.0],
        TileMode.clamp,
        0,
        math.pi * 2,
      );

    canvas.drawArc(rect, -math.pi / 2, sweep, false, paint);

    // 端点亮点
    final endAngle = -math.pi / 2 + sweep;
    final end = Offset(
      center.dx + radius * math.cos(endAngle),
      center.dy + radius * math.sin(endAngle),
    );
    canvas.drawCircle(
      end,
      strokeW * 0.55,
      Paint()..color = CfstColors.primaryDeep,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.ratio != ratio || old.running != running;
}

/// 简洁环形进度（小尺寸，用于卡片内）
class MiniRing extends StatelessWidget {
  final double ratio;
  final double size;
  const MiniRing({super.key, required this.ratio, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: ratio.clamp(0.0, 1.0),
            strokeWidth: 3,
            backgroundColor: const Color(0xFFF0E5D9),
            valueColor: const AlwaysStoppedAnimation(CfstColors.primary),
          ),
          Text(
            '${(ratio * 100).round()}%',
            style: TextStyle(
              fontSize: size * 0.26,
              fontWeight: FontWeight.w600,
              color: CfstColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
