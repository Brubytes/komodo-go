/// Fixed ids Komodo Core uses when it runs something by itself.
const _systemOperators = {
  '000000000000000000000000': 'System',
  '000000000000000000000001': 'Procedure',
  '000000000000000000000002': 'Action',
  '000000000000000000000003': 'Git Webhook',
  '000000000000000000000004': 'Auto Redeploy',
  '000000000000000000000005': 'Resource Sync',
  '000000000000000000000006': 'Stack Wizard',
  '000000000000000000000007': 'Build Manager',
  '000000000000000000000008': 'Repo Manager',
};

final _objectId = RegExp(r'^[a-fA-F0-9]{24}$');

/// Readable name of who ran an update: the first of [candidates] that is a
/// name or a known system id. Null when there are only ids of unknown users.
String? updateOperatorLabel(Iterable<String> candidates) {
  for (final candidate in candidates) {
    final value = candidate.trim();
    if (value.isEmpty) continue;
    final system = _systemOperators[value];
    if (system != null) return system;
    if (!_objectId.hasMatch(value)) return value;
  }
  return null;
}
