import 'package:flutter/material.dart';

// Waiting must not continuously repaint the software-rendered web canvas.
class StaticLoadingIndicator extends StatelessWidget {
  const StaticLoadingIndicator({super.key});

  @override
  Widget build(BuildContext context) => Icon(
        Icons.hourglass_empty,
        semanticLabel: (Localizations.localeOf(context).languageCode == 'zh'
            ? '正在加载…'
            : 'Loading…'),
      );
}

class StaticProgressIndicator extends StatelessWidget {
  const StaticProgressIndicator({super.key, this.value, this.minHeight = 4});

  final double? value;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final label = (Localizations.localeOf(context).languageCode == 'zh'
        ? '正在加载…'
        : 'Loading…');
    final progress = value;
    if (progress == null) return Text(label, textAlign: TextAlign.center);
    final fraction = progress.clamp(0.0, 1.0);
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: label,
      value: '${(fraction * 100).round()}%',
      child: SizedBox(
        height: minHeight,
        child: ColoredBox(
          color: colors.surfaceContainerHighest,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: fraction,
              heightFactor: 1,
              child: ColoredBox(color: colors.primary),
            ),
          ),
        ),
      ),
    );
  }
}
