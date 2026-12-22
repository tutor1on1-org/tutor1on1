class TextCompositionGuard {
  TextCompositionGuard({
    required bool Function() isFocused,
    required void Function() onEnd,
  });

  bool get isComposing => false;

  void dispose() {}
}
