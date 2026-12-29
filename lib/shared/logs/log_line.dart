enum LogSeverity { error, warning, normal }

/// One parsed log line: an optional leading timestamp, a detected severity
/// and the remaining message, with terminal escape codes removed.
class LogLine {
  const LogLine({
    required this.raw,
    required this.message,
    this.service,
    this.date,
    this.time,
    this.severity = LogSeverity.normal,
  });

  /// The full line without escape codes, used for copying.
  final String raw;
  final String message;

  /// Compose service prefix (`redis-1` in `redis-1  | ...`), if any.
  final String? service;

  /// Local `yyyy-MM-dd` of a leading ISO timestamp, if any.
  final String? date;

  /// Local `HH:mm:ss` of a leading ISO timestamp, if any.
  final String? time;
  final LogSeverity severity;
}

/// Either a date divider or a log line, in display order.
sealed class LogEntry {
  const LogEntry();
}

class LogDateDivider extends LogEntry {
  const LogDateDivider(this.date);

  final String date;
}

class LogLineEntry extends LogEntry {
  const LogLineEntry(this.line);

  final LogLine line;
}

// CSI sequences (colours, cursor moves) and OSC sequences (titles, links).
final _ansiPattern = RegExp(
  r'\x1B(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1B]*(?:\x07|\x1B\\)|[@-Z\\-_])',
);

// `docker compose logs` prefixes each line with `<name>  | `. The name is
// usually `service-1`, but a `container_name:` replaces it verbatim.
final _servicePattern = RegExp(r'^([A-Za-z0-9][\w.-]*)\s+\|\s?');

// Without a Docker timestamp after the prefix, only a replica-suffixed name
// (`redis-1`) counts, so ordinary `a | b` output is not mistaken for one.
final _replicaName = RegExp(r'-\d+$');

// Docker/Komodo timestamps, e.g. 2026-10-10T09:41:07.123456789Z.
final _timestampPattern = RegExp(
  r'^(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2}:\d{2})(?:[.,]\d+)?'
  r'(Z|[+-]\d{2}:?\d{2})?\s+',
);

// An app's own timestamp at the start of its message, e.g. Go's
// `2026/10/11 08:12:02`, Python's `2026-10-11 08:12:02,123 -`, ISO in
// brackets, or logrus' `time="2026-10-11T08:12:02Z"`.
final _echoedTimestampPattern = RegExp(
  r'^(?:\[|time=")?\d{4}[-/]\d{2}[-/]\d{2}[T ](\d{2}):(\d{2}):(\d{2})'
  r'(?:[.,]\d+)?(?:Z|[+-]\d{2}:?\d{2}| ?UTC)?(?:\]|")?(?:\s+[-|](?=\s))?\s+',
);

const _errorWords = {
  'error', 'err', 'fatal', 'crit', 'critical', //
  'panic', 'emerg', 'alert', 'exception',
};
const _warningWords = {'warn', 'warning'};

String stripAnsi(String input) =>
    input.contains('\x1B') ? input.replaceAll(_ansiPattern, '') : input;

LogLine parseLogLine(String input) => _parse(input).line;

/// Everything read from one line. A refresh returns mostly the lines of the
/// one before, so parsed lines are reused.
class _ParsedLine {
  _ParsedLine(String input) : _raw = stripAnsi(input).replaceAll('\r', '') {
    final prefix = _splitPrefix(_raw);
    service = prefix.service;
    _timestamp = prefix.timestamp;
    _rest = prefix.rest;
    // Without the separator after the timestamp, so keys compare cleanly.
    sortKey = _timestamp?.group(0)?.trimRight();
  }

  final String _raw;
  late final RegExpMatch? _timestamp;
  late final String _rest;

  /// Compose service of the line, if any.
  late final String? service;

  /// Sortable timestamp (after any compose prefix), if any.
  late final String? sortKey;

  late final LogLineEntry entry = LogLineEntry(line);

  late final LogLine line = _toLine();

  LogLine _toLine() {
    final written = _timestamp?.group(2);
    final message = written == null
        ? _rest
        : _stripEchoedTimestamp(_rest, written);
    final shown = _localDateTime(_timestamp);
    return LogLine(
      raw: _raw,
      message: message,
      service: service,
      date: shown?.date,
      time: shown?.time,
      severity: _severityOf(message),
    );
  }
}

/// Parsed lines by their text. The older half is dropped once the newer one
/// holds as much as the longest log shown.
var _recentLines = <String, _ParsedLine>{};
var _olderLines = <String, _ParsedLine>{};
var _recentCharacters = 0;
const _maxRecentCharacters = 500000;

_ParsedLine _parse(String input) {
  final recent = _recentLines[input];
  if (recent != null) return recent;
  final parsed = _olderLines.remove(input) ?? _ParsedLine(input);
  _recentCharacters += input.length;
  if (_recentCharacters > _maxRecentCharacters) {
    _olderLines = _recentLines;
    _recentLines = {};
    _recentCharacters = input.length;
  }
  return _recentLines[input] = parsed;
}

/// The last minute converted by [_localDateTime]; most lines share it with
/// the line before.
({String written, String date, String minute})? _lastMinute;

/// Docker writes UTC; the rest of the app shows local time. Timestamps without
/// a zone are left as written.
({String date, String time})? _localDateTime(RegExpMatch? timestamp) {
  if (timestamp == null) return null;
  final date = timestamp.group(1)!;
  final time = timestamp.group(2)!;
  final zone = timestamp.group(3);
  if (zone == null) return (date: date, time: time);
  final written = '${date}T${time.substring(0, 5)}$zone';
  var minute = _lastMinute;
  if (minute == null || minute.written != written) {
    final parsed = DateTime.tryParse('${date}T${time.substring(0, 5)}:00$zone');
    if (parsed == null) return (date: date, time: time);
    final local = parsed.toLocal().toIso8601String();
    _lastMinute = minute = (
      written: written,
      date: local.substring(0, 10),
      minute: local.substring(11, 17),
    );
  }
  return (date: minute.date, time: '${minute.minute}${time.substring(6)}');
}

/// Splits an optional compose prefix and Docker timestamp off [line].
({String? service, RegExpMatch? timestamp, String rest}) _splitPrefix(
  String line,
) {
  final serviceMatch = _servicePattern.firstMatch(line);
  if (serviceMatch != null) {
    final afterPrefix = line.substring(serviceMatch.end);
    final timestamp = _timestampPattern.firstMatch(afterPrefix);
    final service = serviceMatch.group(1)!;
    if (timestamp != null || _replicaName.hasMatch(service)) {
      return (
        service: service,
        timestamp: timestamp,
        rest: timestamp == null
            ? afterPrefix
            : afterPrefix.substring(timestamp.end),
      );
    }
  }
  final timestamp = _timestampPattern.firstMatch(line);
  return (
    service: null,
    timestamp: timestamp,
    rest: timestamp == null ? line : line.substring(timestamp.end),
  );
}

/// Drops an app timestamp that repeats Docker's [dockerTime] (`HH:mm:ss`).
///
/// Only minutes and seconds are compared (within two seconds), so apps that
/// log in local time still match; anything else is left untouched.
String _stripEchoedTimestamp(String message, String dockerTime) {
  // A digit, `[` or `time=`, or there is nothing to match.
  if (message.isEmpty) return message;
  final first = message.codeUnitAt(0);
  if (!_isDigit(first) && first != 0x5B && first != 0x74) return message;
  final match = _echoedTimestampPattern.firstMatch(message);
  if (match == null || match.end >= message.length) return message;
  int secondOfHour(String minutes, String seconds) =>
      int.parse(minutes) * 60 + int.parse(seconds);
  final docker = secondOfHour(
    dockerTime.substring(3, 5),
    dockerTime.substring(6, 8),
  );
  final echoed = secondOfHour(match.group(2)!, match.group(3)!);
  final diff = (docker - echoed).abs();
  if (diff > 2 && 3600 - diff > 2) return message;
  return message.substring(match.end);
}

bool _isDigit(int char) => char >= 0x30 && char <= 0x39;

bool _isWordChar(int char) =>
    _isDigit(char) ||
    char >= 0x41 && char <= 0x5A ||
    char >= 0x61 && char <= 0x7A ||
    char == 0x5F;

LogSeverity _severityOf(String message) {
  // Only the start of the message, where level markers live, so a request
  // path like /errors/ further along doesn't flag an info line. Compares
  // whole words by hand: a pattern here took most of the parsing time.
  final end = message.length > 80 ? 80 : message.length;
  var severity = LogSeverity.normal;
  var start = -1;
  for (var i = 0; i <= end; i++) {
    if (i < end && _isWordChar(message.codeUnitAt(i))) {
      if (start < 0) start = i;
      continue;
    }
    if (start >= 0 && i - start >= 3 && i - start <= 9) {
      final word = message.substring(start, i).toLowerCase();
      if (_errorWords.contains(word)) return LogSeverity.error;
      if (_warningWords.contains(word)) severity = LogSeverity.warning;
    }
    start = -1;
  }
  return severity;
}

/// Parses [text] into display entries, inserting a date divider before the
/// first line of each new day.
List<LogEntry> parseLogEntries(String text) {
  if (text.isEmpty) return const [];
  final entries = <LogEntry>[];
  String? currentDate;
  for (final rawLine in text.split('\n')) {
    final entry = _parse(rawLine).entry;
    final date = entry.line.date;
    if (date != null && date != currentDate) {
      entries.add(LogDateDivider(date));
      currentDate = date;
    }
    entries.add(entry);
  }
  return entries;
}

/// Compose service of a raw line, or null without a prefix.
String? logLineService(String line) => _parse(line).service;

/// Merges log streams (stdout/stderr) into one chronological text.
///
/// `docker compose logs` prints one service after another and Komodo returns
/// stderr separately, so neither stream is in time order on its own. When
/// every entry carries a timestamp, entries are sorted by it (ties keep
/// their original order). Lines without a timestamp stay attached to the
/// line before them. Otherwise the streams are simply concatenated.
String mergeLogStreams(String first, String second) {
  final text = [first, second].where((part) => part.isNotEmpty).join('\n');
  if (text.isEmpty) return text;
  final lines = text.split('\n');
  // A record is a line with a timestamp plus its continuations.
  final records = <({String key, int start})>[];
  var sorted = true;
  for (var i = 0; i < lines.length; i++) {
    final key = _parse(lines[i]).sortKey;
    if (key == null) {
      if (i == 0) return text;
      continue;
    }
    if (records.isNotEmpty && records.last.key.compareTo(key) > 0) {
      sorted = false;
    }
    records.add((key: key, start: i));
  }
  if (sorted) return text;
  final order = List.generate(records.length, (index) => index)
    ..sort((a, b) {
      final byKey = records[a].key.compareTo(records[b].key);
      return byKey != 0 ? byKey : a.compareTo(b);
    });
  final buffer = StringBuffer();
  for (final record in order) {
    final end = record + 1 < records.length
        ? records[record + 1].start
        : lines.length;
    for (var i = records[record].start; i < end; i++) {
      if (buffer.isNotEmpty) buffer.write('\n');
      buffer.write(lines[i]);
    }
  }
  return buffer.toString();
}
