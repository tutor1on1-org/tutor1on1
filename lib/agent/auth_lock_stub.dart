Future<T> authLock<T>(Future<T> Function() action) => action();
