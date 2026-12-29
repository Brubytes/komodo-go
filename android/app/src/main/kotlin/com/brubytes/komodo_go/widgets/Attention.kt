package com.brubytes.komodo_go.widgets

import kotlin.math.roundToInt
import kotlinx.serialization.Serializable

/** One thing that needs attention, as on the app's dashboard. */
@Serializable
data class AttentionItem(
  val icon: String,
  val title: String,
  /** Full reason, the same words as on the dashboard ("Stack unhealthy"). */
  val reason: String,
  /** Short form next to the title ("Unhealthy"). */
  val label: String,
  val critical: Boolean,
  val since: Long? = null,
  val route: String? = null,
)

/**
 * Port of `buildHomeAttention` in `lib/composition/home/home_attention_provider.dart`. Both, and
 * the Swift port, are tested against `test/fixtures/widgets/attention.json`; change them together.
 */
object Attention {
  class Input(
    val servers: List<KomodoJson> = emptyList(),
    val stacks: List<KomodoJson> = emptyList(),
    val deployments: List<KomodoJson> = emptyList(),
    val builds: List<KomodoJson> = emptyList(),
    val repos: List<KomodoJson> = emptyList(),
    val procedures: List<KomodoJson> = emptyList(),
    val actions: List<KomodoJson> = emptyList(),
    val syncs: List<KomodoJson> = emptyList(),
    val alerts: List<KomodoJson> = emptyList(),
    val updates: List<KomodoJson> = emptyList(),
    val dismissedUpdateIds: Set<String> = emptySet(),
  )

  private const val UPDATE_WINDOW = 24 * 60 * 60 * 1000L

  /** Alerts that only repeat the state of their resource. */
  private val stateAlerts =
    setOf(
      "ServerUnreachable", "ContainerStateChange", "ContainerUnhealthy", "StackStateChange",
      "StackUnhealthy", "BuildFailed", "RepoBuildFailed", "ProcedureFailed", "ActionFailed",
    )

  private val order =
    compareByDescending<AttentionItem> { it.critical }
      .thenBy { it.since != null }
      .thenByDescending { it.since ?: 0 }

  fun build(input: Input, now: Long): List<AttentionItem> {
    val items = mutableListOf<AttentionItem>()
    fun add(
      type: ResourceType,
      json: KomodoJson,
      reason: String,
      label: String,
      critical: Boolean = true,
    ) {
      val name = json["name"].string ?: ""
      items +=
        AttentionItem(type.icon, name, reason, label, critical, route = type.route(json.id, name))
    }

    for (server in input.servers) {
      if (server.resourceState == "notok") {
        add(ResourceType.SERVER, server, "Server unreachable", "Unreachable")
      }
    }
    for ((type, list) in
      listOf(ResourceType.STACK to input.stacks, ResourceType.DEPLOYMENT to input.deployments)) {
      for (item in list) {
        if (item.isTemplate) continue
        when (item.resourceState) {
          "unhealthy" -> add(type, item, "${type.wire} unhealthy", "Unhealthy")
          "dead" -> add(type, item, "${type.wire} dead", "Dead")
          "restarting" -> add(type, item, "${type.wire} restarting", "Restarting", false)
        }
      }
    }
    for ((type, label, list) in
      listOf(
        Triple(ResourceType.BUILD, "Build", input.builds),
        Triple(ResourceType.REPO, "Repo", input.repos),
        Triple(ResourceType.PROCEDURE, "Procedure", input.procedures),
        Triple(ResourceType.ACTION, "Action", input.actions),
        Triple(ResourceType.RESOURCE_SYNC, "Sync", input.syncs),
      )) {
      for (item in list) {
        if (!item.isTemplate && item.resourceState == "failed") {
          add(type, item, "$label failed", "Failed", false)
        }
      }
    }

    val withAlert = mutableSetOf<Int>()
    for (alert in input.alerts) {
      val level = alert["level"].state
      if (alert["resolved"].bool || level == "ok") continue
      val (variant, data) = payload(alert["data"])
      val target = ResourceRef.parse(alert["target"]) ?: inferTarget(variant, data)
      val route = target?.let { it.type.route(it.id) }
      val since = alert["ts"].time
      if (route != null && variant in stateAlerts) {
        val known = items.indexOfFirst { it.route?.substringBefore('?') == route }
        if (known >= 0) {
          val item = items[known]
          // The alert decides the severity, the highest one if there are several.
          val isFirst = withAlert.add(known)
          items[known] =
            item.copy(
              since = item.since ?: since,
              critical = level == "critical" || (!isFirst && item.critical),
            )
          continue
        }
      }
      val title = if (variant.isEmpty()) "Alert" else variant.humanizedVariant()
      items +=
        AttentionItem(
          icon = target?.type?.icon ?: "triangle-alert",
          title =
            listOf("name", "server_name", "message").firstNotNullOfOrNull {
              data[it].string?.ifEmpty { null }
            } ?: title,
          reason = title,
          label = shortLabel(variant, data) ?: title,
          critical = level == "critical",
          since = since,
          route = route,
        )
    }

    addFailedUpdates(input, now, items)
    return items.sortedWith(order)
  }

  private fun addFailedUpdates(input: Input, now: Long, items: MutableList<AttentionItem>) {
    fun status(update: KomodoJson): String {
      val status = update["status"].state
      return if (status == "complete" || status == "completed") {
        if (update["success"].bool) "success" else "failed"
      } else {
        status
      }
    }
    val lastSuccess = mutableMapOf<Pair<String, ResourceRef>, Long>()
    for (update in input.updates) {
      if (status(update) != "success") continue
      val target = ResourceRef.parse(update["target"]) ?: continue
      val time = update["start_ts"].time ?: continue
      val key = (update["operation"].string ?: "") to target
      lastSuccess[key] = maxOf(lastSuccess[key] ?: 0, time)
    }
    val failedBuilds =
      input.builds.filter { !it.isTemplate && it.resourceState == "failed" }.map { it.id }.toSet()
    val names = resourceNames(input)

    for (update in input.updates) {
      if (status(update) != "failed") continue
      val time = update["start_ts"].time ?: continue
      if (time < now - UPDATE_WINDOW || update.id in input.dismissedUpdateIds) continue
      val operation = update["operation"].string ?: ""
      val target = ResourceRef.parse(update["target"])
      if (target != null) {
        if (
          target.type == ResourceType.BUILD && operation == "RunBuild" && target.id in failedBuilds
        ) {
          continue
        }
        if ((lastSuccess[operation to target] ?: 0) > time) continue
      }
      val title = operation.ifEmpty { "Update" }
      items +=
        AttentionItem(
          icon = target?.type?.icon ?: "triangle-alert",
          title = target?.let { names[it] ?: it.type.wire } ?: title,
          reason = "Failed update",
          label = "${title.humanizedVariant()} failed",
          critical = false,
          since = time,
          route =
            if (update.id.isEmpty()) null else "/notifications/updates/${update.id.urlComponent()}",
        )
    }
  }

  private fun resourceNames(input: Input): Map<ResourceRef, String> = buildMap {
    for ((type, list) in
      listOf(
        ResourceType.SERVER to input.servers,
        ResourceType.STACK to input.stacks,
        ResourceType.DEPLOYMENT to input.deployments,
        ResourceType.BUILD to input.builds,
        ResourceType.REPO to input.repos,
        ResourceType.PROCEDURE to input.procedures,
        ResourceType.ACTION to input.actions,
        ResourceType.RESOURCE_SYNC to input.syncs,
      )) {
      for (item in list) item["name"].text?.let { put(ResourceRef(type, item.id), it) }
    }
  }

  /** `{type, data}`, or `{Variant: {…}}`. */
  private fun payload(json: KomodoJson): Pair<String, KomodoJson> {
    val variant = json["type"].text ?: json["variant"].text
    if (variant != null) {
      val key = listOf("data", "payload", "params", "value").firstOrNull { json[it].obj != null }
      return variant to (key?.let { json[it] } ?: json)
    }
    json.obj?.entries?.singleOrNull()?.let {
      return it.key to KomodoJson(it.value)
    }
    return "Unknown" to KomodoJson(null)
  }

  private fun inferTarget(variant: String, data: KomodoJson): ResourceRef? {
    if (variant == "ScheduleRun") {
      val type = ResourceType.parse(data["resource_type"].text)
      val id = data["id"].text
      if (type != null && id != null) return ResourceRef(type, id)
    }
    val type =
      when (variant) {
        "ServerUnreachable", "ServerDockerUnavailable", "ServerCpu", "ServerMem", "ServerDisk",
        "ServerVersionMismatch" -> ResourceType.SERVER
        "ContainerStateChange", "ContainerUnhealthy", "DeploymentImageUpdateAvailable",
        "DeploymentAutoUpdated" -> ResourceType.DEPLOYMENT
        "StackStateChange", "StackUnhealthy", "StackImageUpdateAvailable",
        "StackAutoUpdated" -> ResourceType.STACK
        "ResourceSyncPendingUpdates" -> ResourceType.RESOURCE_SYNC
        "BuildFailed" -> ResourceType.BUILD
        "RepoBuildFailed" -> ResourceType.REPO
        "ProcedureFailed" -> ResourceType.PROCEDURE
        "ActionFailed" -> ResourceType.ACTION
        "AwsBuilderTerminationFailed" -> ResourceType.BUILDER
        else -> return null
      }
    val id =
      listOf(
          "id", "resource_id", "server_id", "deployment_id", "stack_id", "build_id", "repo_id",
          "procedure_id", "action_id", "sync_id", "alerter_id", "builder_id",
        )
        .firstNotNullOfOrNull { data[it].text } ?: return null
    return ResourceRef(type, id)
  }

  /** What a glance needs: "Disk 91% full" says more than "Server Disk". */
  private fun shortLabel(variant: String, data: KomodoJson): String? {
    fun share(): Int? {
      val used = data["used_gb"].double ?: return null
      val total = data["total_gb"].double?.takeIf { it > 0 } ?: return null
      return (used / total * 100).roundToInt()
    }
    return when (variant) {
      "ServerDisk" -> share()?.let { "Disk $it% full" }
      "ServerMem" -> share()?.let { "Memory $it%" }
      "ServerCpu" -> data["percentage"].double?.let { "CPU ${it.roundToInt()}%" }
      "ServerUnreachable" -> "Unreachable"
      "ServerDockerUnavailable" -> "Docker down"
      "ServerVersionMismatch" -> "Version mismatch"
      "StackUnhealthy", "ContainerUnhealthy" -> "Unhealthy"
      "StackStateChange", "ContainerStateChange" ->
        data["to"].text?.replace("_", " ")?.replaceFirstChar { it.uppercase() }
      "BuildFailed", "RepoBuildFailed", "ProcedureFailed", "ActionFailed" -> "Failed"
      "ResourceSyncPendingUpdates" -> "Sync pending"
      "StackImageUpdateAvailable", "DeploymentImageUpdateAvailable" -> "Update available"
      "StackAutoUpdated", "DeploymentAutoUpdated" -> "Auto updated"
      else -> null
    }
  }
}
