import 'package:flutter/services.dart';

const _channel = MethodChannel('app.komodo_go/device_timezone');

/// The TZ identifier of the device, such as "Europe/Berlin".
///
/// Dart only knows the abbreviation ("CET"), which Komodo Core does not
/// accept. Empty when the platform cannot tell; Komodo then uses the timezone
/// of Core.
Future<String> deviceTimezone({MethodChannel channel = _channel}) async {
  try {
    return (await channel.invokeMethod<String>('getTimezone'))?.trim() ?? '';
  } on MissingPluginException {
    return '';
  } on PlatformException {
    return '';
  }
}
