import 'package:flutter/material.dart';

int resolveProgressDisplayPercent({required bool lit, required int percent}) =>
    lit ? 100 : percent.clamp(0, 100);

Color resolveProgressDisplayColor({
  required double ratio,
  required bool isLit,
}) {
  final clamped = ratio.clamp(0.0, 1.0);
  if (isLit) {
    return Colors.green.shade300;
  }
  return Color.lerp(
        Colors.grey.shade300,
        Colors.orange.shade300,
        clamped,
      ) ??
      Colors.grey.shade300;
}
