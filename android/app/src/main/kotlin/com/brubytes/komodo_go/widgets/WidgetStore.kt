package com.brubytes.komodo_go.widgets

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** A saved Komodo connection as the widgets see it. */
@Serializable
data class WidgetConnection(
  val id: String,
  val name: String,
  /** The bundled demo has no server outside the app, so its widgets show sample data. */
  val isDemo: Boolean = false,
)

@Serializable
data class WidgetCredentials(
  val baseUrl: String,
  /** API key, secret and the user's own proxy headers. */
  val headers: Map<String, String>,
) {
  // Keeps the API key out of logs.
  override fun toString() = "WidgetCredentials"
}

/**
 * What the app hands to its widgets: the connections, and their credentials encrypted with a key
 * that never leaves the Android Keystore.
 */
class WidgetStore(context: Context) {
  @Serializable
  private data class Config(
    val connections: List<WidgetConnection> = emptyList(),
    val activeId: String? = null,
    val dismissedUpdateIds: Set<String> = emptySet(),
  )

  private val prefs = context.getSharedPreferences("komodo_widgets", Context.MODE_PRIVATE)

  private val config: Config
    get() =
      prefs.getString(CONFIG, null)?.let {
        runCatching { Json.decodeFromString<Config>(it) }.getOrNull()
      } ?: Config()

  val connections: List<WidgetConnection>
    get() = config.connections

  val dismissedUpdateIds: Set<String>
    get() = config.dismissedUpdateIds

  /** The connection with [id], or the one open in the app when no id is set. */
  fun connection(id: String?): WidgetConnection? {
    val config = config
    val wanted = id ?: config.activeId ?: return null
    return config.connections.firstOrNull { it.id == wanted }
  }

  fun credentials(connectionId: String): WidgetCredentials? =
    prefs.getString(SECRET + connectionId, null)?.let {
      runCatching { Json.decodeFromString<WidgetCredentials>(Vault.decrypt(it)) }.getOrNull()
    }

  /** Replaces everything. An empty list (logged out) leaves nothing behind. */
  fun save(
    connections: List<WidgetConnection>,
    activeId: String?,
    dismissedUpdateIds: Set<String>,
    credentials: Map<String, WidgetCredentials>,
  ) {
    val editor = prefs.edit()
    prefs.all.keys.filter { it.startsWith(SECRET) }.forEach(editor::remove)
    for ((id, value) in credentials) {
      runCatching { Vault.encrypt(Json.encodeToString(value)) }
        .onSuccess { editor.putString(SECRET + id, it) }
        // Only the kind of failure; a message could quote what was encrypted.
        .onFailure { Log.w("Widgets", "Could not save credentials: ${it.javaClass.simpleName}") }
    }
    val config = Config(connections, activeId, dismissedUpdateIds)
    editor.putString(CONFIG, Json.encodeToString(config)).commit()
  }

  private companion object {
    const val CONFIG = "config"
    const val SECRET = "secret|"
  }
}

private object Vault {
  private const val ALIAS = "komodo_widgets"
  private const val TRANSFORMATION = "AES/GCM/NoPadding"
  private const val IV_LENGTH = 12

  @Synchronized
  private fun key(): SecretKey {
    val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
    (store.getKey(ALIAS, null) as? SecretKey)?.let {
      return it
    }
    val purposes = KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
    val spec =
      KeyGenParameterSpec.Builder(ALIAS, purposes)
        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
        .setKeySize(256)
        .build()
    return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
      .apply { init(spec) }
      .generateKey()
  }

  fun encrypt(text: String): String {
    val cipher = Cipher.getInstance(TRANSFORMATION).apply { init(Cipher.ENCRYPT_MODE, key()) }
    return Base64.encodeToString(cipher.iv + cipher.doFinal(text.toByteArray()), Base64.NO_WRAP)
  }

  fun decrypt(text: String): String {
    val bytes = Base64.decode(text, Base64.NO_WRAP)
    val cipher = Cipher.getInstance(TRANSFORMATION)
    cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes, 0, IV_LENGTH))
    return String(cipher.doFinal(bytes, IV_LENGTH, bytes.size - IV_LENGTH))
  }
}
