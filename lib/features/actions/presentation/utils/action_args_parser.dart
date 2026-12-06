import 'dart:convert';

/// Parses optional runtime argument overrides for `RunAction`.
///
/// Accepts either:
/// - empty / whitespace-only input -> returns `null` (use default args)
/// - a JSON object (starting with `{`) -> decoded `Map<String, dynamic>`
/// - `KEY=VALUE` lines (blank lines and `#` comments ignored)
///
/// Throws a [FormatException] with a user-facing message when invalid.
Map<String, dynamic>? parseActionRuntimeArgs(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return null;

  if (trimmed.startsWith('{')) {
    final Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException catch (error) {
      throw FormatException('Invalid JSON arguments: ${error.message}');
    }
    if (decoded is! Map) {
      throw const FormatException('JSON arguments must be an object.');
    }
    final result = <String, dynamic>{
      for (final entry in decoded.entries) entry.key.toString(): entry.value,
    };
    return result.isEmpty ? null : result;
  }

  final result = <String, dynamic>{};
  final lines = trimmed.split(RegExp(r'\r?\n'));
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final equalsIndex = line.indexOf('=');
    if (equalsIndex <= 0) {
      throw FormatException(
        'Line ${i + 1} must be in KEY=value format (or enter a JSON object).',
      );
    }
    final key = line.substring(0, equalsIndex).trim();
    if (key.isEmpty) {
      throw FormatException('Line ${i + 1} has an empty key.');
    }
    final rawValue = line.substring(equalsIndex + 1).trim();
    result[key] = _unquote(rawValue);
  }

  return result.isEmpty ? null : result;
}

String _unquote(String value) {
  if (value.length >= 2) {
    final first = value[0];
    final last = value[value.length - 1];
    if ((first == '"' && last == '"') || (first == "'" && last == "'")) {
      return value.substring(1, value.length - 1);
    }
  }
  return value;
}
