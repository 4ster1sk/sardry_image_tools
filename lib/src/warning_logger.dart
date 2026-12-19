/// 画像処理中の警告を出力するロガーの型。
typedef ImageToolsWarningLogger = void Function(
  String message, [
  Object? error,
  StackTrace? stackTrace,
]);
