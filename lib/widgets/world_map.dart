import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';

/// 球面墨卡托投影世界地图（数据取自 HTML 设计稿的 WORLD_DATA）
///
/// 设计稿坐标：R=502 px/rad，中心经度 -106°，中心纬度 37.8°，画布 1080x930，
/// 投影中心在 (540, 465)。Flutter 里按尺寸等比缩放绘制。
class WorldMapPainter extends CustomPainter {
  final List<Path> landPaths;
  final Color fill;
  final Color stroke;

  WorldMapPainter({
    required this.landPaths,
    this.fill = CfstColors.landFill,
    this.stroke = CfstColors.landStroke,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paintFill = Paint()
      ..color = fill
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final paintStroke = Paint()
      ..color = stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    canvas.save();
    canvas.scale(size.width / kMapDesignWidth, size.height / kMapDesignHeight);
    for (final p in landPaths) {
      canvas.drawPath(p, paintFill);
      canvas.drawPath(p, paintStroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant WorldMapPainter old) =>
      old.fill != fill || old.stroke != stroke || old.landPaths != landPaths;
}

const double kMapDesignWidth = 1080;
const double kMapDesignHeight = 930;

/// 墨卡托投影参数（与 HTML 保持一致）
class MercatorProjection {
  static const double r = 502;
  static const double lon0 = -106 * math.pi / 180;
  static const double lat0 = 37.8 * math.pi / 180;
  static const double cx = 540;
  static const double cy = 465;
  static final double _y0 = math.log(math.tan(math.pi / 4 + lat0 / 2));

  static Offset project(double lon, double lat) {
    final x = cx + r * (lon * math.pi / 180 - lon0);
    final y = math.log(math.tan(math.pi / 4 + (lat * math.pi / 180) / 2));
    return Offset(x, cy - r * (y - _y0));
  }
}

/// 世界地图数据加载器（asset → List<Path>）
class WorldMapData {
  static List<Path>? _cache;

  static Future<List<Path>> load() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.loadString('assets/data/world.json');
    final list = jsonDecode(raw) as List<dynamic>;
    final paths = <Path>[];
    for (final f in list) {
      final m = f as Map<String, dynamic>;
      final type = m['t'] as String;
      final path = Path();
      if (type == 'P') {
        for (final ring in (m['r'] as List<dynamic>)) {
          _addRing(path, ring as List<dynamic>);
        }
      } else {
        for (final poly in (m['r'] as List<dynamic>)) {
          for (final ring in (poly as List<dynamic>)) {
            _addRing(path, ring as List<dynamic>);
          }
        }
      }
      paths.add(path);
    }
    _cache = paths;
    return paths;
  }

  static void _addRing(Path path, List<dynamic> flat) {
    if (flat.length < 6) return;
    for (var i = 0; i + 1 < flat.length; i += 2) {
      final lon = (flat[i] as num).toDouble();
      final lat = (flat[i + 1] as num).toDouble();
      final p = MercatorProjection.project(lon, lat);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
  }
}

/// 地图 + 定位脉冲点
class WorldMapView extends StatelessWidget {
  final List<Path>? paths;
  final double? pinLon;
  final double? pinLat;
  final double scale; // 缩放（>1 放大）
  final Offset focus; // 归一化焦点 0~1

  const WorldMapView({
    super.key,
    required this.paths,
    this.pinLon,
    this.pinLat,
    this.scale = 1.0,
    this.focus = const Offset(0.5, 0.5),
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final h = box.maxHeight;
        return ClipRect(
          child: Stack(
            children: [
              Positioned.fill(
                child: Transform.scale(
                  scale: scale,
                  alignment: Alignment(
                    (focus.dx * 2 - 1).clamp(-1.0, 1.0),
                    (focus.dy * 2 - 1).clamp(-1.0, 1.0),
                  ),
                  child: CustomPaint(
                    painter: WorldMapPainter(landPaths: paths ?? const <Path>[]),
                    size: Size(w, h),
                  ),
                ),
              ),
              if (pinLon != null && pinLat != null)
                ..._buildPin(w, h, focus, scale),
              // 底部渐隐
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: h * 0.24,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          CfstColors.surface.withValues(alpha: 0),
                          CfstColors.surface.withValues(alpha: 0.85),
                          CfstColors.surface,
                        ],
                        stops: const [0, 0.78, 1],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 把经纬度换算成当前画布上的偏移（考虑 scale 与对齐焦点）
  List<Widget> _buildPin(double w, double h, Offset focus, double scale) {
    final design = MercatorProjection.project(pinLon!, pinLat!);
    // 基准画布（1080x930）→ 实际画布
    final baseX = design.dx / kMapDesignWidth * w;
    final baseY = design.dy / kMapDesignHeight * h;

    // Transform.scale 的 alignment 版：以 align 点为原点缩放
    final alignX = (focus.dx * 2 - 1).clamp(-1.0, 1.0);
    final alignY = (focus.dy * 2 - 1).clamp(-1.0, 1.0);
    final ax = (alignX + 1) / 2 * w;
    final ay = (alignY + 1) / 2 * h;
    final x = ax + (baseX - ax) * scale;
    final y = ay + (baseY - ay) * scale;

    if (x < -60 || x > w + 60 || y < -60 || y > h + 60) return const [];

    return [
      Positioned(
        left: x,
        top: y,
        child: const FractionalTranslation(
          translation: Offset(-0.5, -0.5),
          child: PulsingPin(),
        ),
      ),
    ];
  }
}

/// 呼吸脉冲定位点（对应 HTML 的 .pin .ring 动画）
class PulsingPin extends StatefulWidget {
  final double size;
  const PulsingPin({super.key, this.size = 1.0});

  @override
  State<PulsingPin> createState() => _PulsingPinState();
}

class _PulsingPinState extends State<PulsingPin> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: 260 * s,
      height: 260 * s,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          return Stack(
            alignment: Alignment.center,
            children: [
              // 光晕
              Container(
                width: 160 * s,
                height: 160 * s,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      CfstColors.pink.withValues(alpha: 0.55),
                      const Color(0xFFD66E91).withValues(alpha: 0.34),
                      const Color(0xFFBE5A82).withValues(alpha: 0.12),
                      const Color(0xFFBE5A82).withValues(alpha: 0),
                    ],
                    stops: const [0, 0.38, 0.62, 0.9],
                  ),
                ),
              ),
              // 两圈扩散波纹
              _ring(0, s),
              _ring(0.5, s),
              // 实心核
              Container(
                width: 30 * s,
                height: 30 * s,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 14 * s,
                      offset: Offset(0, 4 * s),
                    ),
                  ],
                ),
                child: Center(
                  child: Container(
                    width: 13 * s,
                    height: 13 * s,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: CfstColors.pink,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _ring(double delayFraction, double s) {
    final t = (_c.value + delayFraction) % 1.0;
    final scale = 0.55 + t * 1.35;
    final opacity = (0.65 * (1 - t)).clamp(0.0, 1.0) * (t < 0.7 ? 1.0 : (1 - t) / 0.3).clamp(0.0, 1.0);
    return Transform.scale(
      scale: scale,
      child: Container(
        width: 64 * s,
        height: 64 * s,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: CfstColors.pink.withValues(alpha: opacity),
            width: 1.6 * s,
          ),
        ),
      ),
    );
  }
}
