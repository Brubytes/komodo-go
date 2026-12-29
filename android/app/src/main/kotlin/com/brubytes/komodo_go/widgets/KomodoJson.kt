package com.brubytes.komodo_go.widgets

import java.util.Locale
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull

/**
 * Lenient readers for Komodo responses, matching the Dart models: a missing or odd field never
 * fails the whole widget.
 */
class KomodoJson(raw: JsonElement?) {
  val raw: JsonElement? = raw.takeUnless { it is JsonNull }

  private val primitive
    get() = raw as? JsonPrimitive

  operator fun get(key: String) = KomodoJson(obj?.get(key))

  val obj: JsonObject?
    get() = raw as? JsonObject

  val list: List<KomodoJson>
    get() = (raw as? JsonArray)?.map(::KomodoJson) ?: emptyList()

  val string: String?
    get() = primitive?.takeIf { it.isString }?.content

  /** Trimmed, and null when empty. */
  val text: String?
    get() = string?.trim()?.ifEmpty { null }

  val bool: Boolean
    get() = primitive?.takeUnless { it.isString }?.booleanOrNull ?: false

  val double: Double?
    get() = primitive?.takeUnless { it.isString }?.doubleOrNull

  /** States are compared without case and underscores (`NotOk`, `not_ok`). */
  val state: String
    get() = (text ?: "").lowercase(Locale.ROOT).replace("_", "")

  /** Unix time in milliseconds or seconds, as milliseconds; null for "never". */
  val time: Long?
    get() {
      val value = double?.takeIf { it > 0 } ?: return null
      return (if (value >= 1_000_000_000_000) value else value * 1000).toLong()
    }

  /** `id`, or Mongo's `_id.$oid`. */
  val id: String
    get() = this["id"].text ?: this["_id"]["\$oid"].text ?: this["_id"].text ?: ""

  val isTemplate: Boolean
    get() = this["template"].bool

  val resourceState: String
    get() = this["info"]["state"].state

  companion object {
    fun parse(text: String) = KomodoJson(Json.parseToJsonElement(text))
  }
}

enum class ResourceType(val wire: String, val icon: String, private val path: String?) {
  SYSTEM("System", "triangle-alert", null),
  SERVER("Server", "server", "/resources/servers"),
  STACK("Stack", "layers", "/resources/stacks"),
  DEPLOYMENT("Deployment", "rocket", "/resources/deployments"),
  BUILD("Build", "hammer", "/resources/builds"),
  REPO("Repo", "folder-git", "/resources/repos"),
  PROCEDURE("Procedure", "route", "/resources/procedures"),
  ACTION("Action", "clapperboard", "/resources/actions"),
  BUILDER("Builder", "triangle-alert", null),
  ALERTER("Alerter", "triangle-alert", "/settings/komodo/alerters"),
  RESOURCE_SYNC("ResourceSync", "folder-sync", "/resources/syncs");

  /** In-app route of a resource. */
  fun route(id: String, name: String? = null): String {
    if (path == null) return if (this == BUILDER) "/settings/komodo/builders" else "/settings"
    val query = if (name == null || this == ALERTER) "" else "?name=${name.urlComponent()}"
    return "$path/${id.urlComponent()}$query"
  }

  companion object {
    fun parse(wire: String?): ResourceType? {
      val key = (wire ?: "").lowercase(Locale.ROOT).replace("_", "")
      return entries.firstOrNull { it.wire.lowercase(Locale.ROOT) == key }
    }
  }
}

data class ResourceRef(val type: ResourceType, val id: String) {
  companion object {
    /** Komodo sends `{"type": "Server", "id": "…"}` or `{"Server": "…"}`. */
    fun parse(json: KomodoJson): ResourceRef? {
      json.obj?.entries?.singleOrNull()?.let { (key, value) ->
        val type = ResourceType.parse(key)
        val id = KomodoJson(value).string
        if (type != null && id != null) return ResourceRef(type, id)
      }
      val type = ResourceType.parse(json["type"].text) ?: return null
      return ResourceRef(type, json["id"].string ?: return null)
    }
  }
}

private const val UNRESERVED = "-_.!~*'()"

/** Same result as Dart's `Uri.encodeComponent`. */
fun String.urlComponent(): String =
  toByteArray().joinToString("") {
    val char = it.toInt().toChar()
    if (char in 'a'..'z' || char in 'A'..'Z' || char in '0'..'9' || char in UNRESERVED) {
      char.toString()
    } else {
      "%%%02X".format(Locale.ROOT, it)
    }
  }

/** "ServerUnreachable" -> "Server Unreachable", as in the app. */
fun String.humanizedVariant(): String = replace(Regex("(?<=[a-z0-9])(?=[A-Z])"), " ")
