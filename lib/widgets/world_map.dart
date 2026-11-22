import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';

/// 墨卡托投影：把经纬度映射到单位平面坐标
///
/// 采用标准 Web 墨卡托（与网络地图一致）：
///   x = (lon + 180) / 360                       → 0..1
///   y = (1 - ln(tan(lat) + sec(lat)) / π) / 2   → 0..1（北为 0）
class MercatorProjection {
  /// 纬度上限（Web 墨卡托截断在 ±85.0511°）
  static const double maxLat = 85.05112878;

  /// 经度 → 归一化 x（0..1）
  static double lonToX(double lon) => (lon + 180.0) / 360.0;

  /// 纬度 → 归一化 y（0..1，北半球在上）
  static double latToY(double lat) {
    final clamped = lat.clamp(-maxLat, maxLat);
    final rad = clamped * math.pi / 180.0;
    final y = math.log(math.tan(math.pi / 4 + rad / 2));
    return (1.0 - y / math.pi) / 2.0;
  }

  /// 归一化坐标 → 像素（给定视口中心与缩放）
  static Offset project(
    double lon,
    double lat, {
    required Size size,
    required Offset center, // 归一化中心（0..1）
    required double zoom,
  }) {
    final nx = lonToX(lon);
    final ny = latToY(lat);
    return Offset(
      (nx - center.dx) * size.width * zoom + size.width / 2,
      (ny - center.dy) * size.height * zoom + size.height / 2,
    );
  }

  /// 反向：像素 → 经纬度
  static Offset unproject(
    Offset px, {
    required Size size,
    required Offset center,
    required double zoom,
  }) {
    final nx = (px.dx - size.width / 2) / (size.width * zoom) + center.dx;
    final ny = (px.dy - size.height / 2) / (size.height * zoom) + center.dy;
    final lon = nx * 360.0 - 180.0;
    final rad = math.atan(_sinh(math.pi * (1 - 2 * ny)));
    final lat = rad * 180.0 / math.pi;
    return Offset(lon, lat);
  }

  static double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;
}

/// 地图绘制：世界轮廓 + 测速地区热度点
class WorldMapPainter extends CustomPainter {
  final List<MapCountry> countries;
  final Offset center;
  final double zoom;
  final List<RegionHit> hits;
  final int maxHit;

  WorldMapPainter({
    required this.countries,
    required this.center,
    required this.zoom,
    this.hits = const [],
    this.maxHit = 1,
  });

  /// 全球图标准宽高比（墨卡托世界图 2:1）
  /// 容器比这个更高时，需要横向放大才能铺满，否则会被裁切/留白
  static double baseZoomFor(Size size) {
    if (size.width <= 0 || size.height <= 0) return 1.0;
    final containerRatio = size.width / size.height;
    const mapRatio = 2.0;
    // 容器更"高"（比例小于 2）→ 需要放大，让高度被图填满
    return containerRatio < mapRatio ? mapRatio / containerRatio : 1.0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 背景
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = CfstColors.mapBg,
    );

    final landFill = Paint()
      ..color = CfstColors.landFill
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final landStroke = Paint()
      ..color = CfstColors.landStroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // 绘制陆地：对每个顶点做墨卡托投影
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final c in countries) {
      for (final ring in c.rings) {
        if (ring.length < 3) continue;
        final path = Path();
        var started = false;
        double? prevX;
        for (final pt in ring) {
          final p = MercatorProjection.project(
            pt[0],
            pt[1],
            size: size,
            center: center,
            zoom: zoom * baseZoomFor(size),
          );
          // 跨 180° 经线时断开，避免横穿整幅地图的连线
          if (prevX != null && (p.dx - prevX).abs() > size.width * zoom * 0.5) {
            started = false;
          }
          if (!started) {
            path.moveTo(p.dx, p.dy);
            started = true;
          } else {
            path.lineTo(p.dx, p.dy);
          }
          prevX = p.dx;
        }
        path.close();
        canvas.drawPath(path, landFill);
        canvas.drawPath(path, landStroke);
      }
    }
    canvas.restore();

    // 绘制地区热度
    for (final h in hits) {
      final p = MercatorProjection.project(
        h.lon,
        h.lat,
        size: size,
        center: center,
        zoom: zoom * baseZoomFor(size),
      );
      if (p.dx < -80 || p.dx > size.width + 80 || p.dy < -80 || p.dy > size.height + 80) {
        continue;
      }
      _paintRegion(canvas, p, h.count);
    }
  }

  /// 地区热度点：数量越多，颜色越深、光晕越大
  void _paintRegion(Canvas canvas, Offset p, int count) {
    // 强度 0..1（按最大数量归一，至少给一点可见度）
    final intensity = maxHit <= 1 ? 1.0 : (count / maxHit).clamp(0.25, 1.0);

    // 外圈光晕
    final glowRadius = 10 + 14 * intensity;
    canvas.drawCircle(
      p,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            CfstColors.regionDeep.withValues(alpha: 0.45 * intensity),
            CfstColors.regionDeep.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: p, radius: glowRadius)),
    );

    // 实心点：颜色随数量加深
    final dotColor = Color.lerp(
      CfstColors.regionLight,
      CfstColors.regionDeep,
      intensity,
    )!;
    canvas.drawCircle(p, 3 + 2.5 * intensity, Paint()..color = dotColor);
    // 白色描边让点在深色陆地上更清晰
    canvas.drawCircle(
      p,
      3 + 2.5 * intensity,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant WorldMapPainter old) {
    if (old.center != center || old.zoom != zoom || old.maxHit != maxHit) {
      return true;
    }
    if (old.countries != countries) return true;
    // 只比长度会漏掉"条目数不变但计数变化"的情况（如同一地区数量增长），
    // 导致热度点颜色/大小不更新。逐条比较 code 与 count。
    if (old.hits.length != hits.length) return true;
    for (var i = 0; i < hits.length; i++) {
      if (old.hits[i].code != hits[i].code || old.hits[i].count != hits[i].count) {
        return true;
      }
    }
    return false;
  }
}

/// 国家轮廓（扁平化后的经纬度环）
class MapCountry {
  final String name;
  final List<List<List<double>>> rings; // 每个环是 [lon, lat] 列表

  MapCountry(this.name, this.rings);
}

/// 某个地区（机场/城市）命中统计
class RegionHit {
  final String code; // 三字码，如 HKG
  final String label; // 中文名，如 香港
  final double lon;
  final double lat;
  final int count;

  const RegionHit({
    required this.code,
    required this.label,
    required this.lon,
    required this.lat,
    required this.count,
  });
}

/// 地图数据加载器
class WorldMapData {
  static List<MapCountry>? _cache;

  static Future<List<MapCountry>> load() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.loadString('assets/data/world.json');
    final list = jsonDecode(raw) as List<dynamic>;
    final out = <MapCountry>[];
    for (final f in list) {
      final m = f as Map<String, dynamic>;
      final name = (m['n'] ?? '') as String;
      final type = m['t'] as String;
      final rings = <List<List<double>>>[];

      void addRing(List<dynamic> flat) {
        final pts = <List<double>>[];
        for (var i = 0; i + 1 < flat.length; i += 2) {
          pts.add([(flat[i] as num).toDouble(), (flat[i + 1] as num).toDouble()]);
        }
        if (pts.length >= 3) rings.add(pts);
      }

      if (type == 'P') {
        for (final ring in (m['r'] as List<dynamic>)) {
          addRing(ring as List<dynamic>);
        }
      } else {
        for (final poly in (m['r'] as List<dynamic>)) {
          for (final ring in (poly as List<dynamic>)) {
            addRing(ring as List<dynamic>);
          }
        }
      }
      out.add(MapCountry(name, rings));
    }
    _cache = out;
    return out;
  }
}

/// 地图视图：支持中心/缩放动画、本机定位、测速地区热度打点
class WorldMapView extends StatefulWidget {
  /// 本机位置（用于「定位到所在区域」）
  final double? selfLon;
  final double? selfLat;

  /// 测速命中的地区
  final List<RegionHit> hits;

  /// 是否处于「全球总览」状态（测速开始时设为 true）
  final bool globalView;

  const WorldMapView({
    super.key,
    this.selfLon,
    this.selfLat,
    this.hits = const [],
    this.globalView = false,
  });

  @override
  State<WorldMapView> createState() => _WorldMapViewState();
}

class _WorldMapViewState extends State<WorldMapView>
    with SingleTickerProviderStateMixin {
  List<MapCountry>? _countries;

  /// 视口中心（归一化 0..1）
  Offset _center = const Offset(0.5, 0.5);

  /// 缩放倍数（1 = 全球铺满）
  double _zoom = 1.0;

  /// 是否已锁定视野（测速开始后不再被本机定位拉走）
  bool _focusLocked = false;

  /// 最近一次 LayoutBuilder 给出的容器尺寸（用于中心钳制）
  Size? _lastSize;

  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  Offset _fromCenter = const Offset(0.5, 0.5);
  Offset _toCenter = const Offset(0.5, 0.5);
  double _fromZoom = 1.0;
  double _toZoom = 1.0;

  @override
  void initState() {
    super.initState();
    WorldMapData.load().then((c) {
      if (mounted) setState(() => _countries = c);
    });
    // 若创建时已带本机坐标，首帧后就定位过去
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.globalView) return;
      if (widget.selfLon != null && widget.selfLat != null) {
        _focusOnSelf(widget.selfLon!, widget.selfLat!);
      }
    });
    _anim.addListener(() {
      final t = Curves.easeInOutCubic.transform(_anim.value);
      setState(() {
        _center = Offset.lerp(_fromCenter, _toCenter, t)!;
        _zoom = _fromZoom + (_toZoom - _fromZoom) * t;
      });
    });
  }

  @override
  void didUpdateWidget(covariant WorldMapView old) {
    super.didUpdateWidget(old);

    // 测速开始：缩放到全球范围，便于观察各地分布
    if (widget.globalView && !old.globalView) {
      _focusLocked = true;
      _animateTo(const Offset(0.5, 0.42), 1.0);
      return;
    }

    // 测速前：定位到本机所在区域
    final selfChanged =
        widget.selfLon != old.selfLon || widget.selfLat != old.selfLat;
    if (selfChanged && widget.selfLon != null && widget.selfLat != null) {
      _focusOnSelf(widget.selfLon!, widget.selfLat!);
    }
  }

  /// 把视口聚焦到本机所在区域（放大到区域级）
  void _focusOnSelf(double lon, double lat) {
    if (_focusLocked) return;
    final cx = MercatorProjection.lonToX(lon);
    final cy = MercatorProjection.latToY(lat);
    _animateTo(Offset(cx, cy), 3.6);
  }

  void _animateTo(Offset center, double zoom) {
    if (!mounted) return;
    _fromCenter = _center;
    _fromZoom = _zoom;
    _toCenter = _clampCenter(center, zoom);
    _toZoom = zoom;
    _anim.forward(from: 0);
  }

  /// 按缩放钳制中心，保证视野内始终有地图内容（避免看到纯空白区域）
  ///
  /// 有效缩放为 zoom * baseZoomFor(容器)，可见归一化宽度 = 1/effZoom。
  /// 注意：clamp 的下界必须 ≤ 上界，zoom 很小时 half>0.5 会抛异常，需保护。
  Offset _clampCenter(Offset c, double zoom) {
    final size = _lastSize;
    if (size == null) return Offset(c.dx.clamp(0.0, 1.0), c.dy.clamp(0.0, 1.0));
    final eff = zoom * WorldMapPainter.baseZoomFor(size);
    final half = 0.5 / eff;
    if (half >= 0.5) return const Offset(0.5, 0.5);
    return Offset(
      c.dx.clamp(half, 1.0 - half),
      c.dy.clamp(half, 1.0 - half),
    );
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxHit = widget.hits.fold<int>(1, (m, h) => h.count > m ? h.count : m);

    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        _lastSize = size;
        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: WorldMapPainter(
                  countries: _countries ?? const [],
                  center: _center,
                  zoom: _zoom,
                  hits: widget.hits,
                  maxHit: maxHit,
                ),
              ),
            ),
            // 本机定位标记
            if (widget.selfLon != null && widget.selfLat != null)
              _buildSelfPin(size),
            // 地区数量标签
            ..._buildHitLabels(size),
            // 底部渐隐
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: size.height * 0.18,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        CfstColors.mapBg.withValues(alpha: 0),
                        CfstColors.mapBg.withValues(alpha: 0.9),
                        CfstColors.mapBg,
                      ],
                      stops: const [0, 0.8, 1],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 本机位置：蓝色脉冲点
  Widget _buildSelfPin(Size size) {
    final p = MercatorProjection.project(
      widget.selfLon!,
      widget.selfLat!,
      size: size,
      center: _center,
      zoom: _zoom * WorldMapPainter.baseZoomFor(size),
    );
    if (p.dx < -40 || p.dx > size.width + 40 || p.dy < -40 || p.dy > size.height + 40) {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: p.dx,
      top: p.dy,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: _PulsingDot(color: CfstColors.selfPin),
      ),
    );
  }

  /// 每个命中地区上方显示 IP 个数标签
  ///
  /// 相邻机场（如 NRT/HND、SHA/PVG）投影后几乎重合，标签会叠在一起；
  /// 这里按已放置标签做简单碰撞避让：与已有标签太近时向下错开一行。
  List<Widget> _buildHitLabels(Size size) {
    final out = <Widget>[];
    final placed = <Offset>[];
    for (final h in widget.hits) {
      final p = MercatorProjection.project(
        h.lon,
        h.lat,
        size: size,
        center: _center,
        zoom: _zoom * WorldMapPainter.baseZoomFor(size),
      );
      if (p.dx < 0 || p.dx > size.width || p.dy < 0 || p.dy > size.height) {
        continue;
      }
      var top = p.dy - 26.0;
      // 与已放置标签距离过近时逐行下移，最多错开 4 行
      for (var k = 0; k < 4; k++) {
        final candidate = Offset(p.dx, top);
        final clash = placed.any((q) => (q - candidate).distance < 22);
        if (!clash) break;
        top += 22;
      }
      placed.add(Offset(p.dx, top));
      out.add(
        Positioned(
          left: p.dx,
          top: top,
          child: FractionalTranslation(
            translation: const Offset(-0.5, -0.5),
            child: _CountBadge(count: h.count, code: h.code),
          ),
        ),
      );
    }
    return out;
  }
}

/// 地区上方的数量标签：只显示数字
class _CountBadge extends StatelessWidget {
  final int count;
  final String code;
  const _CountBadge({required this.count, required this.code});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: CfstColors.badgeBg,
            borderRadius: BorderRadius.circular(9),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            '$count',
            style: const TextStyle(
              fontSize: 10.5,
              height: 1.15,
              fontWeight: FontWeight.w700,
              color: CfstColors.badgeText,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        // 小三角指向地区
        CustomPaint(
          size: const Size(8, 4),
          painter: _ArrowPainter(CfstColors.badgeBg),
        ),
      ],
    );
  }
}

class _ArrowPainter extends CustomPainter {
  final Color color;
  _ArrowPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ArrowPainter old) => old.color != color;
}

/// 呼吸脉冲点
class _PulsingDot extends StatefulWidget {
  final Color color;
  const _PulsingDot({required this.color});

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 56,
      height: 56,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              for (final d in [0.0, 0.5])
                Transform.scale(
                  scale: 0.5 + ((t + d) % 1.0) * 1.5,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: widget.color.withValues(
                          alpha: (0.55 * (1 - ((t + d) % 1.0))).clamp(0.0, 1.0),
                        ),
                        width: 1.6,
                      ),
                    ),
                  ),
                ),
              Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: widget.color.withValues(alpha: 0.5),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
