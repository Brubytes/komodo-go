package com.brubytes.komodo_go

import android.util.Base64
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.security.KeyStore

/**
 * Hands the CAs the user installed to Dart, which only knows the system ones. Channel
 * `app.komodo_go/user_certificates`, see `lib/core/platform/user_certificates.dart`.
 */
object UserCertificates {
  fun register(messenger: BinaryMessenger) {
    // Reads files, so not on the main thread.
    val queue = messenger.makeBackgroundTaskQueue()
    MethodChannel(
        messenger,
        "app.komodo_go/user_certificates",
        StandardMethodCodec.INSTANCE,
        queue,
      )
      .setMethodCallHandler { call, result ->
        if (call.method != "list") return@setMethodCallHandler result.notImplemented()
        try {
          result.success(list())
        } catch (e: Exception) {
          result.error("unavailable", e.message, null)
        }
      }
  }

  /** As PEM. Android's store marks certificates from the user with a "user:" alias. */
  private fun list(): List<String> {
    val store = KeyStore.getInstance("AndroidCAStore").apply { load(null) }
    return store
      .aliases()
      .asSequence()
      .filter { it.startsWith("user:") }
      .mapNotNull { store.getCertificate(it)?.encoded }
      .map {
        val body = Base64.encodeToString(it, Base64.DEFAULT)
        "-----BEGIN CERTIFICATE-----\n$body-----END CERTIFICATE-----\n"
      }
      .toList()
  }
}
