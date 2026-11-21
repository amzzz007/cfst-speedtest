import 'package:flutter/material.dart';

/// CFST Flutter 版配色 —— 对应改版设计稿（暖紫渐变头部 + 深色仪表盘）
class CfstColors {
  CfstColors._();

  // 背景层次
  static const bg = Color(0xFF0B0B10);
  static const surface = Color(0xFF13141B);
  static const surfaceAlt = Color(0xFF1D1E29);
  static const card = Color(0xFF242531);
  static const cardTop = Color(0xFF2B2C3A);

  // 品牌紫
  static const primary = Color(0xFF8363FF);
  static const primaryDeep = Color(0xFF6B4CF2);
  static const primarySoft = Color(0xFF9A8CFF);
  static const navActive = Color(0xFF5C4BD9);

  // 头部暖紫
  static const headerTop = Color(0xFF8A6276);
  static const headerMid = Color(0xFF574356);
  static const headerBottom = Color(0xFF302B3A);

  // 强调色
  static const mint = Color(0xFF2DE2AD);
  static const pink = Color(0xFFE88AA3);
  static const warning = Color(0xFFFFB020);
  static const danger = Color(0xFFFF5D6C);

  // 文本
  static const textPrimary = Color(0xFFF4F4F8);
  static const textSecondary = Color(0xFFB9BAC8);
  static const textTertiary = Color(0xFF8D8FA3);
  static const divider = Color(0x14FFFFFF);

  // 地图
  static const landFill = Color(0xFF55556B);
  static const landStroke = Color(0xFF6C6D86);
}

class CfstTheme {
  CfstTheme._();

  static ThemeData dark() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: CfstColors.bg,
      colorScheme: base.colorScheme.copyWith(
        primary: CfstColors.primary,
        secondary: CfstColors.primarySoft,
        surface: CfstColors.surface,
        error: CfstColors.danger,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: CfstColors.textPrimary,
        displayColor: CfstColors.textPrimary,
      ),
      dividerTheme: const DividerThemeData(
        color: CfstColors.divider,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: CfstColors.surfaceAlt,
        contentTextStyle: TextStyle(color: CfstColors.textPrimary),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// 统一圆角 / 间距 token
class CfstRadius {
  CfstRadius._();
  static const double card = 22;
  static const double chip = 14;
  static const double button = 16;
  static const double navActive = 18;
}

class CfstGap {
  CfstGap._();
  static const double page = 20;
  static const double section = 18;
  static const double card = 14;
}
