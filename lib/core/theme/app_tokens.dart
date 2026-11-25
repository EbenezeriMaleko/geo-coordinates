import 'package:flutter/material.dart';

abstract final class AppColors {
  static const navy = Color(0xFF001F3F);
  static const blue = Color(0xFF0074D9);
  static const cyan = Color(0xFF1D9BC3);
  static const ink = Color(0xFF172B4D);
  static const muted = Color(0xFF66788A);
  static const canvas = Color(0xFFF5F7FA);
  static const border = Color(0xFFD8E0E8);
  static const danger = Color(0xFFC62828);

  static const darkCanvas = Color(0xFF101820);
  static const darkSurface = Color(0xFF17232F);
  static const darkBorder = Color(0xFF334454);
}

abstract final class AppSpacing {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
}

abstract final class AppRadii {
  static const small = 4.0;
  static const medium = 6.0;
  static const large = 8.0;
}

abstract final class AppSizes {
  static const controlHeight = 44.0;
  static const iconButton = 40.0;
  static const pageMaxWidth = 720.0;
}
