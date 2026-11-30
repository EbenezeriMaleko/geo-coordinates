import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

/// Keeps an SVG icon at its intended size inside InputDecoration's icon slot.
class AuthFormIcon extends StatelessWidget {
  const AuthFormIcon({
    super.key,
    required this.icon,
    this.color,
    this.size = 20,
  });

  final List<List<dynamic>> icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => Center(
    widthFactor: 1,
    heightFactor: 1,
    child: HugeIcon(
      icon: icon,
      color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
      size: size,
    ),
  );
}
