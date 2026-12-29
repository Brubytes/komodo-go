package com.brubytes.komodo_go.widgets

import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

sealed class KomodoException(message: String) : Exception(message) {
  /** No answer: offline, VPN off, server down. */
  class Unreachable : KomodoException("Unreachable")

  /** The API key is wrong or may not do this. */
  class Denied : KomodoException("Denied")

  class Failed(message: String) : KomodoException(message)
}

/** Komodo's RPC-style API: `POST /read` or `/execute` with `{type, params}`. */
class KomodoClient(private val credentials: WidgetCredentials) {
  suspend fun read(type: String, params: JsonObject = JsonObject(emptyMap())): KomodoJson =
    call("read", type, params)

  suspend fun execute(type: String, params: JsonObject): KomodoJson = call("execute", type, params)

  private suspend fun call(module: String, type: String, params: JsonObject): KomodoJson =
    withContext(Dispatchers.IO) {
      val body = JsonObject(mapOf("type" to JsonPrimitive(type), "params" to params)).toString()
      val (status, answer) =
        try {
          post(url(credentials.baseUrl, module), body)
        } catch (_: IOException) {
          throw KomodoException.Unreachable()
        } catch (_: IllegalArgumentException) {
          // A header or address that cannot be sent.
          throw KomodoException.Unreachable()
        }
      when (status) {
        in 200..299 ->
          runCatching { KomodoJson.parse(answer) }
            .getOrElse { throw KomodoException.Failed("Unexpected answer") }
        401, 403 -> throw KomodoException.Denied()
        502, 503, 504 -> throw KomodoException.Unreachable()
        else -> throw KomodoException.Failed("HTTP $status")
      }
    }

  private fun post(url: URL, body: String): Pair<Int, String> {
    val connection = url.openConnection() as HttpURLConnection
    try {
      connection.connectTimeout = TIMEOUT
      connection.readTimeout = TIMEOUT
      connection.useCaches = false
      // A redirect would carry the API key to another host.
      connection.instanceFollowRedirects = false
      connection.requestMethod = "POST"
      connection.doOutput = true
      for ((key, value) in credentials.headers) connection.setRequestProperty(key, value)
      connection.setRequestProperty("Content-Type", "application/json")
      connection.outputStream.use { it.write(body.toByteArray()) }
      val status = connection.responseCode
      val stream = if (status < 400) connection.inputStream else connection.errorStream
      return status to (stream?.use { it.readBytes().decodeToString() } ?: "")
    } finally {
      connection.disconnect()
    }
  }

  companion object {
    private const val TIMEOUT = 12_000

    /** Without a scheme the app assumes HTTPS (`normalizeTransportBaseUrl`). */
    fun url(baseUrl: String, module: String): URL {
      val base = baseUrl.trim().trimEnd('/')
      val hasScheme = base.startsWith("http://") || base.startsWith("https://")
      return URL("${if (hasScheme) base else "https://$base"}/$module")
    }
  }
}
