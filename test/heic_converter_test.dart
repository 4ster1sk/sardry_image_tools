// OsHeicToJpegConverter の MethodChannel 連携のテスト。

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sardry_image_tools/sardry_image_tools.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void setHandler(
    MethodChannel channel,
    Future<Object?> Function(MethodCall call) handler,
  ) {
    messenger.setMockMethodCallHandler(channel, handler);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  final input = Uint8List.fromList([1, 2, 3, 4]);
  final output = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 5, 6]);

  test('既定のチャネル名・メソッド名と引数を渡す', () async {
    final calls = <MethodCall>[];
    const channel = MethodChannel(OsHeicToJpegConverter.defaultChannelName);
    setHandler(channel, (call) async {
      calls.add(call);
      return output;
    });

    final converter = OsHeicToJpegConverter(isSupportedPlatform: () => true);
    final result = await converter.convert(input, quality: 80);

    expect(result, output);
    expect(calls, hasLength(1));
    expect(calls.single.method, OsHeicToJpegConverter.defaultMethodName);
    final args = calls.single.arguments as Map<Object?, Object?>;
    expect(args['bytes'], input);
    expect(args['quality'], 80);
  });

  test('quality の既定値は 90', () async {
    final calls = <MethodCall>[];
    const channel = MethodChannel(OsHeicToJpegConverter.defaultChannelName);
    setHandler(channel, (call) async {
      calls.add(call);
      return output;
    });

    final converter = OsHeicToJpegConverter(isSupportedPlatform: () => true);
    final result = await converter.convert(input);

    expect(result, output);
    final args = calls.single.arguments as Map<Object?, Object?>;
    expect(args['bytes'], input);
    expect(args['quality'], 90);
  });

  test('カスタムのチャネル名・メソッド名を使う', () async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('test/custom_channel');
    setHandler(channel, (call) async {
      calls.add(call);
      return output;
    });

    final converter = OsHeicToJpegConverter(
      channelName: 'test/custom_channel',
      methodName: 'customConvert',
      isSupportedPlatform: () => true,
    );
    final result = await converter.convert(input, quality: 75);

    expect(result, output);
    expect(calls.single.method, 'customConvert');
    final args = calls.single.arguments as Map<Object?, Object?>;
    expect(args['bytes'], input);
    expect(args['quality'], 75);
  });

  test('channel を直接注入できる', () async {
    final calls = <MethodCall>[];
    const injected = MethodChannel('test/injected_channel');
    setHandler(injected, (call) async {
      calls.add(call);
      return output;
    });

    final converter = OsHeicToJpegConverter(
      channel: injected,
      channelName: 'test/unused_channel',
      isSupportedPlatform: () => true,
    );
    final result = await converter.convert(input);

    expect(result, output);
    expect(calls, hasLength(1));
    expect(calls.single.method, OsHeicToJpegConverter.defaultMethodName);
  });

  test('isSupportedPlatform が false ならチャネルを呼ばず null を返す', () async {
    var called = false;
    const channel = MethodChannel(OsHeicToJpegConverter.defaultChannelName);
    setHandler(channel, (call) async {
      called = true;
      return output;
    });

    final converter = OsHeicToJpegConverter(isSupportedPlatform: () => false);
    final result = await converter.convert(input);

    expect(result, isNull);
    expect(called, isFalse);
  });

  test('MissingPluginException 時は null を返して警告する', () async {
    final warnings = <String>[];
    final errors = <Object?>[];
    final converter = OsHeicToJpegConverter(
      channelName: 'test/missing_plugin',
      isSupportedPlatform: () => true,
      onWarning: (message, [error, stackTrace]) {
        warnings.add(message);
        errors.add(error);
      },
    );
    final result = await converter.convert(input);

    expect(result, isNull);
    expect(warnings, hasLength(1));
    expect(warnings.single, contains('HEIC 変換プラグインが利用できません'));
    expect(errors.single, isA<MissingPluginException>());
  });

  test('その他の例外時は null を返して警告する', () async {
    final warnings = <String>[];
    final errors = <Object?>[];
    final stackTraces = <StackTrace?>[];
    const channel = MethodChannel('test/error_channel');
    setHandler(channel, (call) async {
      throw PlatformException(code: 'ERR', message: 'failed');
    });

    final converter = OsHeicToJpegConverter(
      channel: channel,
      isSupportedPlatform: () => true,
      onWarning: (message, [error, stackTrace]) {
        warnings.add(message);
        errors.add(error);
        stackTraces.add(stackTrace);
      },
    );
    final result = await converter.convert(input);

    expect(result, isNull);
    expect(warnings, hasLength(1));
    expect(warnings.single, contains('HEIC 変換に失敗しました'));
    expect(errors.single, isA<PlatformException>());
    expect(stackTraces.single, isNotNull);
  });

  test('結果が null または空なら null を返す', () async {
    const channel = MethodChannel('test/empty_channel');
    Object? nextResult;
    setHandler(channel, (call) async => nextResult);

    final converter = OsHeicToJpegConverter(
      channel: channel,
      isSupportedPlatform: () => true,
    );

    nextResult = null;
    expect(await converter.convert(input), isNull);
    nextResult = Uint8List(0);
    expect(await converter.convert(input), isNull);
  });

  test('成功時はバイト列を返す', () async {
    const channel = MethodChannel('test/success_channel');
    setHandler(channel, (call) async => output);

    final converter = OsHeicToJpegConverter(
      channel: channel,
      isSupportedPlatform: () => true,
    );
    final result = await converter.convert(input);

    expect(result, output);
  });

  test('call() 経由でも変換できる', () async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('test/call_channel');
    setHandler(channel, (call) async {
      calls.add(call);
      return output;
    });

    final converter = OsHeicToJpegConverter(
      channel: channel,
      isSupportedPlatform: () => true,
    );
    final HeicToJpegConverter asFunction = converter.call;
    final result = await asFunction(input, quality: 85);

    expect(result, output);
    expect(calls, hasLength(1));
    final args = calls.single.arguments as Map<Object?, Object?>;
    expect(args['quality'], 85);
  });

  test('既定のプラットフォーム判定は Android / iOS のみ対応する', () async {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var called = false;
    const channel = MethodChannel(OsHeicToJpegConverter.defaultChannelName);
    setHandler(channel, (call) async {
      called = true;
      return output;
    });

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      debugDefaultTargetPlatformOverride = platform;
      called = false;
      final converter = OsHeicToJpegConverter();
      expect(await converter.convert(input), output);
      expect(called, isTrue);
    }

    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    called = false;
    final converter = OsHeicToJpegConverter();
    expect(await converter.convert(input), isNull);
    expect(called, isFalse);
  });
}
