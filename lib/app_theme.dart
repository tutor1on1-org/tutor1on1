import 'package:flutter/material.dart';

ThemeData buildTutor1on1Theme() {
  return ThemeData(
    useMaterial3: true,
    splashFactory: NoSplash.splashFactory,
    elevatedButtonTheme: const ElevatedButtonThemeData(style: _staticButton),
    filledButtonTheme: const FilledButtonThemeData(style: _staticButton),
    outlinedButtonTheme: const OutlinedButtonThemeData(style: _staticButton),
    textButtonTheme: const TextButtonThemeData(style: _staticButton),
    iconButtonTheme: const IconButtonThemeData(style: _staticButton),
    dialogTheme: const DialogThemeData(
      barrierColor: Colors.transparent,
      elevation: 0,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: _StaticPageTransitionsBuilder(),
      TargetPlatform.iOS: _StaticPageTransitionsBuilder(),
      TargetPlatform.macOS: _StaticPageTransitionsBuilder(),
      TargetPlatform.windows: _StaticPageTransitionsBuilder(),
      TargetPlatform.linux: _StaticPageTransitionsBuilder(),
      TargetPlatform.fuchsia: _StaticPageTransitionsBuilder(),
    }),
    colorSchemeSeed: Colors.teal,
    fontFamily: 'Microsoft YaHei UI',
    fontFamilyFallback: const [
      'Microsoft YaHei',
      'Noto Sans CJK SC',
      'Source Han Sans SC',
      'PingFang SC',
      'SimHei',
    ],
  );
}

const _staticButton = ButtonStyle(
  animationDuration: Duration.zero,
  splashFactory: NoSplash.splashFactory,
);

class _StaticPageTransitionsBuilder extends PageTransitionsBuilder {
  const _StaticPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      child;
}
