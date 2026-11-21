import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// 顶部暖紫渐变区（对应 HTML 的 .header：渐变 + 两团 blob + 标题 + 定位胶囊）
class HeaderGradient extends StatelessWidget {
  final double height;
  final String title;
  final Widget? capsule;
  final double titleTop;
  final double capsuleTop;

  const HeaderGradient({
    super.key,
    this.height = 280,
    this.title = '位置',
    this.capsule,
    this.titleTop = 72,
    this.capsuleTop = 128,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 渐变底
          Positioned.fill(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    CfstColors.headerTop,
                    Color(0xFF7B586B),
                    CfstColors.headerMid,
                    CfstColors.headerBottom,
                    Color(0x0013141B),
                  ],
                  stops: [0.0, 0.2, 0.45, 0.72, 1.0],
                ),
              ),
            ),
          ),
          // 两团柔光
          Positioned(
            top: titleTop * 0.4,
            left: 0,
            right: 0,
            child: Center(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                child: Container(
                  width: 320,
                  height: 96,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(48),
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFB08498).withValues(alpha: 0.55),
                        const Color(0xFF7A586B).withValues(alpha: 0.35),
                        const Color(0xFF503A4A).withValues(alpha: 0),
                      ],
                      stops: const [0, 0.55, 0.85],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: titleTop * 0.6,
            left: 0,
            right: 0,
            child: Center(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 34, sigmaY: 34),
                child: Container(
                  width: 230,
                  height: 62,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(40),
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFC496AA).withValues(alpha: 0.42),
                        const Color(0xFF7A586B).withValues(alpha: 0),
                      ],
                      stops: const [0, 0.85],
                    ),
                  ),
                ),
              ),
            ),
          ),
          // 标题
          Positioned(
            top: titleTop,
            left: 0,
            right: 0,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                height: 1.1,
                fontWeight: FontWeight.w600,
                letterSpacing: 2.6,
                color: Colors.white,
                shadows: [
                  Shadow(
                    color: Color(0x40000000),
                    blurRadius: 12,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
          // 定位胶囊
          if (capsule != null)
            Positioned(
              top: capsuleTop,
              left: 0,
              right: 0,
              child: Center(child: capsule!),
            ),
        ],
      ),
    );
  }
}

/// 「国家 · IP」玻璃胶囊（对应 HTML 的 .loc-pill）
class LocationPill extends StatelessWidget {
  final String country;
  final String ip;
  final bool loading;
  final bool maskIp;
  final VoidCallback? onTap;

  const LocationPill({
    super.key,
    required this.country,
    required this.ip,
    this.loading = false,
    this.maskIp = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A26).withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(CfstColors.textSecondary),
                    ),
                  )
                else
                  Text(
                    country,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 1,
                      color: CfstColors.textPrimary,
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    '·',
                    style: TextStyle(fontSize: 18, color: CfstColors.textTertiary),
                  ),
                ),
                // IP 文本 + 右侧打码块（呼应设计稿的 mask 元素）
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      maskIp ? _mask(ip) : ip,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.5,
                        color: CfstColors.textPrimary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (!loading && !maskIp) ...[
                      const SizedBox(width: 8),
                      _maskBlock(),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _maskBlock() => Container(
        width: 68,
        height: 28,
        decoration: BoxDecoration(
          color: const Color(0xFF0A0A10),
          borderRadius: BorderRadius.circular(7),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.9),
              blurRadius: 7,
              blurStyle: BlurStyle.inner,
            ),
          ],
        ),
      );

  static String _mask(String ip) {
    if (ip.contains(':')) {
      final p = ip.split(':');
      if (p.length > 2) return '${p[0]}:${p[1]}:***';
      return ip;
    }
    final p = ip.split('.');
    if (p.length == 4) return '${p[0]}.${p[1]}.***.${p[3]}';
    return ip;
  }
}
