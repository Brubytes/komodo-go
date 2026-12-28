import 'package:komodo_go/shared/logs/log_line.dart';

class ServerLogSnapshot {
  const ServerLogSnapshot({
    this.stage = '',
    this.command = '',
    this.stdout = '',
    this.stderr = '',
    this.success = false,
    this.startTs = 0,
    this.endTs = 0,
    this.truncated = false,
  });

  factory ServerLogSnapshot.fromJson(Map<String, dynamic> json) {
    return ServerLogSnapshot(
      stage: json['stage']?.toString() ?? '',
      command: json['command']?.toString() ?? '',
      stdout: json['stdout']?.toString() ?? '',
      stderr: json['stderr']?.toString() ?? '',
      success: json['success'] == true,
      startTs: (json['start_ts'] as num?)?.toInt() ?? 0,
      endTs: (json['end_ts'] as num?)?.toInt() ?? 0,
    );
  }

  final String stage;
  final String command;
  final String stdout;
  final String stderr;
  final bool success;
  final int startTs;
  final int endTs;
  final bool truncated;

  static final _combinedCache = Expando<String>('ServerLogSnapshot.combined');

  String get combined {
    if (stdout.isEmpty && stderr.isEmpty) {
      return truncated ? '[Output truncated to the selected tail limit]' : '';
    }
    final cached = _combinedCache[this];
    if (cached != null) return cached;

    // Interleave by timestamp so stderr lines land in their real position.
    final output = mergeLogStreams(stdout.trim(), stderr.trim());
    final result = !truncated
        ? output
        : [
            '[Output truncated to the selected tail limit]',
            if (output.isNotEmpty) output,
          ].join('\n');
    _combinedCache[this] = result;
    return result;
  }

  /// Caps eagerly-rendered log output before it reaches Flutter's text layout.
  ///
  /// Komodo's search endpoints do not accept a tail argument, so a broad
  /// server-side match can otherwise return substantially more output than the
  /// selected tail count suggests.
  ServerLogSnapshot capped({required int tail, int maxCharacters = 250000}) {
    final cappedStdout = _capLogText(
      stdout,
      maxLines: tail,
      maxCharacters: maxCharacters,
    );
    final cappedStderr = _capLogText(
      stderr,
      maxLines: tail,
      maxCharacters: maxCharacters,
    );
    return ServerLogSnapshot(
      stage: stage,
      command: command,
      stdout: cappedStdout.text,
      stderr: cappedStderr.text,
      success: success,
      startTs: startTs,
      endTs: endTs,
      truncated: truncated || cappedStdout.truncated || cappedStderr.truncated,
    );
  }
}

({String text, bool truncated}) _capLogText(
  String input, {
  required int maxLines,
  required int maxCharacters,
}) {
  if (input.isEmpty) return (text: input, truncated: false);

  // `docker compose logs --tail` counts per service and prints one service
  // after another, so a cap over the whole text would drop quiet services.
  final lines =
      (input.endsWith('\n') ? input.substring(0, input.length - 1) : input)
          .split('\n');
  var text = input;
  if (lines.length > maxLines) {
    final kept = <String>[];
    final countByService = <String?, int>{};
    for (final line in lines.reversed) {
      final service = logLineService(line);
      final count = countByService[service] ?? 0;
      if (count == maxLines) continue;
      countByService[service] = count + 1;
      kept.add(line);
    }
    if (kept.length < lines.length) text = kept.reversed.join('\n');
  }
  final linesDropped = text.length < input.length;

  if (text.length <= maxCharacters) {
    return (text: text, truncated: linesDropped);
  }
  // Drop the oldest output, not the first service.
  text = mergeLogStreams(text, '');
  var start = text.length - maxCharacters;
  final nextNewline = text.indexOf('\n', start);
  if (nextNewline >= 0 && nextNewline < text.length - 1) {
    start = nextNewline + 1;
  }
  return (text: text.substring(start), truncated: true);
}

enum LogSearchCombinator {
  and('And'),
  or('Or');

  LogSearchCombinator(this.apiValue);

  /// Komodo's Rust enum uses its case-sensitive variant names on the wire.
  final String apiValue;
}

class ServerLogRequest {
  const ServerLogRequest({
    this.services = const [],
    this.terms = const [],
    this.combinator = LogSearchCombinator.and,
    this.invert = false,
    this.tail = 200,
    this.timestamps = true,
  });

  final List<String> services;
  final List<String> terms;
  final LogSearchCombinator combinator;
  final bool invert;
  final int tail;
  final bool timestamps;

  bool get isSearch => terms.isNotEmpty;
}

class SavedLogFilter {
  const SavedLogFilter({
    required this.name,
    required this.terms,
    required this.combinator,
    required this.invert,
    required this.timestamps,
  });

  factory SavedLogFilter.fromJson(Map<String, dynamic> json) {
    return SavedLogFilter(
      name: json['name']?.toString() ?? '',
      terms: (json['terms'] as List<dynamic>? ?? const [])
          .map((value) => value.toString())
          .toList(),
      combinator: json['combinator'] == 'or'
          ? LogSearchCombinator.or
          : LogSearchCombinator.and,
      invert: json['invert'] == true,
      timestamps: json['timestamps'] != false,
    );
  }

  final String name;
  final List<String> terms;
  final LogSearchCombinator combinator;
  final bool invert;
  final bool timestamps;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'terms': terms,
    'combinator': combinator.name,
    'invert': invert,
    'timestamps': timestamps,
  };
}
