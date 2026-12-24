/// What only the phone's own system can do for the app (ADR 65): letting it
/// read the notes folder, and opening a file in another app.
library;

import 'dart:io';

import 'package:flutter/services.dart';

/// The Android side of the app, `MainActivity.kt`. Off Android it is not
/// there, and every folder is as readable as its permissions make it.
abstract final class Phone {
  static const MethodChannel _channel = MethodChannel('aantekening/phone');

  /// Where what is kept on the phone, and synced to it, lies.
  static const String sharedStorage = '/storage/emulated/0';

  /// Whether the app may read the files other apps put on the phone.
  static Future<bool> mayReadFiles() async =>
      !Platform.isAndroid ||
      (await _channel.invokeMethod<bool>('mayReadFiles') ?? false);

  /// Shows the system's setting that lets it, to be turned on there.
  static Future<void> askToReadFiles() =>
      _channel.invokeMethod<void>('askToReadFiles');

  /// Opens the file at [path], in the app's cache, in whichever app opens
  /// its kind; false if none does.
  static Future<bool> openFile(String path, String mimeType) async =>
      await _channel.invokeMethod<bool>('openFile', <String, Object?>{
        'path': path,
        'mimeType': mimeType,
      }) ??
      false;
}
