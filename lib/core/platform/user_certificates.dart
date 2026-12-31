import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:komodo_go/core/utils/debug_log.dart';

/// Certificate authorities the user installed on their Android device, for
/// example their own CA for a homelab.
///
/// `dart:io` reads only Android's system certificates, so these are handed to
/// it by the app. iOS checks certificates itself and needs nothing here.
class UserCertificates {
  UserCertificates({
    this.channel = const MethodChannel('app.komodo_go/user_certificates'),
    bool? supported,
    void Function(Uint8List pem)? trust,
  }) : supported =
           supported ??
           (!kIsWeb && defaultTargetPlatform == TargetPlatform.android),
       _trust = trust ?? _trustByDefault;

  static final instance = UserCertificates();

  final MethodChannel channel;
  final bool supported;
  final void Function(Uint8List pem) _trust;
  final _trusted = <String>{};

  /// Trusts all CAs installed by the user, for every connection opened from
  /// now on. Call it again to pick up new ones; a removed CA stays trusted
  /// until the app restarts.
  Future<void> load() async {
    if (!supported) return;
    final List<String> certificates;
    try {
      certificates = await channel.invokeListMethod<String>('list') ?? const [];
    } on MissingPluginException {
      return;
    } on PlatformException catch (e) {
      debugLog('Could not be read', name: 'Certificates', error: e);
      return;
    }
    for (final pem in certificates) {
      if (_trusted.contains(pem)) continue;
      try {
        _trust(Uint8List.fromList(pem.codeUnits));
        _trusted.add(pem);
      } on TlsException catch (e) {
        // One unusable certificate must not hide the others.
        debugLog('Skipped a certificate', name: 'Certificates', error: e);
      }
    }
  }

  /// The default context is used by the API client and the terminal socket.
  static void _trustByDefault(Uint8List pem) =>
      SecurityContext.defaultContext.setTrustedCertificatesBytes(pem);
}
