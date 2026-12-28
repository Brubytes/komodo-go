final _objectId = RegExp(r'^[0-9a-f]{24}$');

/// Label for the repo a build or sync is sourced from.
///
/// Core stores the id of a linked repo and sends its name separately. Older
/// versions leave the name out, so an id is never shown as if it were a name.
String linkedRepoLabel({
  required String linkedRepo,
  required String linkedRepoName,
  required String repo,
}) {
  final name = linkedRepoName.trim();
  if (name.isNotEmpty) return name;
  final linked = linkedRepo.trim();
  if (linked.isEmpty) return repo.trim();
  if (!_objectId.hasMatch(linked)) return linked;
  return repo.trim().isNotEmpty ? repo.trim() : 'Linked repo';
}
