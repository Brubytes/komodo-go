import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:komodo_go/core/api/transport_base_url.dart';
import 'package:komodo_go/features/terminals/data/models/terminal_models.dart';

/// Abstraction over a live Komodo PTY session (real WebSocket or demo shell).
abstract class TerminalConnection {
  Stream<String> get output;
  Stream<void> get done;
  bool get isConnected;

  void sendInput(String data);
  void sendResize({required int cols, required int rows});
  Future<void> close();
}

/// Pure-Dart WebSocket client for Komodo Core's `/ws/terminal` endpoint.
///
/// Komodo Core uses `serde_qs` for query parsing and requires literal unencoded
/// `[` and `]` brackets in the HTTP request line (whereas Dart's `Uri` encodes
/// them to `%5B`/`%5D`, causing HTTP 400). This client performs the RFC 6455
/// HTTP/1.1 Upgrade manually with raw brackets and hands the upgraded socket to
/// `WebSocket.fromUpgradedSocket`.
///
/// Wire framing verified against Komodo Core v2.3.4:
/// - Auth first text frame: `{"type":"ApiKeys","params":{"key":...,"secret":...}}`
/// - Server acknowledges auth with text frame `"LOGGED_IN"`
/// - Client stdin binary frame: `[...utf8Bytes, 0x01]`
/// - Client resize binary frame: `[...utf8Bytes(json({"rows":r,"cols":c})), 0xFF]`
/// - Server stdout frames: raw UTF-8 PTY byte chunks
class KomodoTerminalSocket implements TerminalConnection {
  KomodoTerminalSocket._(this._socket) {
    _utf8Sink = const Utf8Decoder(
      allowMalformed: true,
    ).startChunkedConversion(_CallbackStringSink(_emitOutput));
    _sub = _socket.listen(
      _onFrame,
      onError: (Object error, StackTrace stack) {
        if (!_loginCompleter.isCompleted) {
          _loginCompleter.completeError(error, stack);
        }
        if (!_outputController.isClosed) {
          _outputController.addError(error, stack);
        }
      },
      onDone: _finish,
    );
  }

  final WebSocket _socket;

  // Single-subscription controllers buffer events until the view subscribes,
  // so output that arrives right after LOGGED_IN (the initial prompt) is kept.
  final _outputController = StreamController<String>();
  final _doneController = StreamController<void>();
  final _loginCompleter = Completer<void>();
  late final StreamSubscription<dynamic> _sub;
  late final ByteConversionSink _utf8Sink;
  var _loggedIn = false;
  var _connected = true;
  var _finished = false;

  @override
  Stream<String> get output => _outputController.stream;

  @override
  Stream<void> get done => _doneController.stream;

  @override
  bool get isConnected => _connected && _loggedIn;

  /// Connects to Komodo Core `/ws/terminal`, authenticates with API keys, and
  /// resolves once `"LOGGED_IN"` is received.
  static Future<KomodoTerminalSocket> connect({
    required String baseUrl,
    required String apiKey,
    required String apiSecret,
    required TerminalTarget target,
    required String terminalName,
    String? initCommand,
    Map<String, String> additionalHeaders = const {},
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final endpoint = resolveEndpoint(baseUrl);

    final queryBuffer = StringBuffer(target.toRawQueryString())
      ..write('&terminal=${Uri.encodeQueryComponent(terminalName)}');
    if (initCommand != null && initCommand.trim().isNotEmpty) {
      queryBuffer.write(
        '&init[command]=${Uri.encodeQueryComponent(initCommand.trim())}',
      );
    }
    final rawTarget = '${endpoint.basePath}/ws/terminal?$queryBuffer';

    final ws = await _upgradeRawWebSocket(
      host: endpoint.host,
      port: endpoint.port,
      isSecure: endpoint.isSecure,
      rawRequestTarget: rawTarget,
      additionalHeaders: additionalHeaders,
      timeout: timeout,
    );

    final client = KomodoTerminalSocket._(ws);
    try {
      ws.add(
        jsonEncode({
          'type': 'ApiKeys',
          'params': {'key': apiKey, 'secret': apiSecret},
        }),
      );
      await client._loginCompleter.future.timeout(timeout);
    } on Object {
      await client.close();
      rethrow;
    }
    return client;
  }

  /// Resolves host, port, TLS and base path from a saved Komodo base URL.
  ///
  /// Uses the same normalization as the HTTP client (HTTPS when no scheme is
  /// given) and keeps any base path prefix and explicit port.
  @visibleForTesting
  static TerminalEndpoint resolveEndpoint(String baseUrl) {
    final normalized = normalizeTransportBaseUrl(baseUrl);
    final Uri parsed;
    try {
      parsed = Uri.parse(normalized);
    } on FormatException catch (e) {
      throw ArgumentError.value(
        baseUrl,
        'baseUrl',
        'Invalid Komodo URL: ${e.message}',
      );
    }
    if (parsed.host.isEmpty) {
      throw ArgumentError.value(
        baseUrl,
        'baseUrl',
        'Invalid Komodo URL: no host found',
      );
    }
    final isSecure = parsed.scheme == 'https' || parsed.scheme == 'wss';
    final port = parsed.hasPort ? parsed.port : (isSecure ? 443 : 80);
    final basePath = parsed.path.endsWith('/')
        ? parsed.path.substring(0, parsed.path.length - 1)
        : parsed.path;
    return TerminalEndpoint(
      host: parsed.host,
      port: port,
      isSecure: isSecure,
      basePath: basePath,
    );
  }

  /// Builds the HTTP `Host` header value, bracketing IPv6 literals and
  /// omitting default ports.
  @visibleForTesting
  static String hostHeader({
    required String host,
    required int port,
    required bool isSecure,
  }) {
    final hostPart = host.contains(':') && !host.startsWith('[')
        ? '[$host]'
        : host;
    final isDefaultPort =
        (isSecure && port == 443) || (!isSecure && port == 80);
    return isDefaultPort ? hostPart : '$hostPart:$port';
  }

  /// Expected `Sec-WebSocket-Accept` value for a `Sec-WebSocket-Key`
  /// (RFC 6455 section 4.2.2).
  @visibleForTesting
  static String computeAcceptKey(String key) {
    const guid = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
    return base64Encode(sha1.convert(utf8.encode('$key$guid')).bytes);
  }

  /// Validates the server's HTTP upgrade response. Throws [HttpException] when
  /// the status code is not 101 or the accept key does not match [key].
  @visibleForTesting
  static void verifyUpgradeResponse(
    String headerText, {
    required String key,
    required String requestTarget,
  }) {
    final lines = headerText.split('\r\n');
    final statusLine = lines.first;
    final statusParts = statusLine.split(' ');
    final statusCode = statusParts.length >= 2
        ? int.tryParse(statusParts[1])
        : null;
    if (!statusParts.first.startsWith('HTTP/') || statusCode != 101) {
      throw HttpException(
        'WebSocket upgrade failed ($statusLine) for $requestTarget',
      );
    }

    String? accept;
    for (final line in lines.skip(1)) {
      final idx = line.indexOf(':');
      if (idx <= 0) continue;
      final name = line.substring(0, idx).trim().toLowerCase();
      if (name == 'sec-websocket-accept') {
        accept = line.substring(idx + 1).trim();
      }
    }
    if (accept != computeAcceptKey(key)) {
      throw HttpException(
        'WebSocket upgrade failed (invalid Sec-WebSocket-Accept) '
        'for $requestTarget',
      );
    }
  }

  /// Encodes terminal input into Komodo's binary frame format (`[...bytes, 0x01]`).
  static Uint8List encodeInputFrame(String data) {
    final payload = utf8.encode(data);
    final frame = Uint8List(payload.length + 1)
      ..setRange(0, payload.length, payload)
      ..[payload.length] = 0x01;
    return frame;
  }

  /// Encodes a resize event into Komodo's binary frame format (`[...json, 0xFF]`).
  static Uint8List encodeResizeFrame({required int cols, required int rows}) {
    final payload = utf8.encode(jsonEncode({'rows': rows, 'cols': cols}));
    final frame = Uint8List(payload.length + 1)
      ..setRange(0, payload.length, payload)
      ..[payload.length] = 0xFF;
    return frame;
  }

  void _emitOutput(String text) {
    if (text.isEmpty || _outputController.isClosed) return;
    _outputController.add(text);
  }

  void _onFrame(dynamic data) {
    if (!_loggedIn) {
      if (data is String && data == 'LOGGED_IN') {
        _loggedIn = true;
        if (!_loginCompleter.isCompleted) _loginCompleter.complete();
        return;
      }
      if (data is String) {
        if (!_loginCompleter.isCompleted) {
          _loginCompleter.completeError(
            StateError('Terminal authentication rejected: $data'),
          );
        }
        return;
      }
    }

    if (_finished) return;
    if (data is List<int>) {
      // One chunked decoder per socket so multibyte characters split across
      // frames are reassembled instead of garbled.
      _utf8Sink.add(data);
    } else if (data is String) {
      _emitOutput(data);
    }
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    _connected = false;
    if (!_loginCompleter.isCompleted) {
      _loginCompleter.completeError(
        const SocketException('Terminal closed before login completed'),
      );
    }
    try {
      _utf8Sink.close();
    } on Object {
      // Flushing a trailing partial sequence is best effort.
    }
    if (!_doneController.isClosed) {
      _doneController.add(null);
      unawaited(_doneController.close());
    }
    if (!_outputController.isClosed) {
      unawaited(_outputController.close());
    }
  }

  @override
  void sendInput(String data) {
    if (!isConnected || data.isEmpty) return;
    _socket.add(encodeInputFrame(data));
  }

  @override
  void sendResize({required int cols, required int rows}) {
    if (!isConnected || cols <= 0 || rows <= 0) return;
    _socket.add(encodeResizeFrame(cols: cols, rows: rows));
  }

  @override
  Future<void> close() async {
    _connected = false;
    await _sub.cancel();
    // Cancelling the subscription prevents onDone, so finish explicitly.
    _finish();
    await _socket.close();
  }

  static Future<WebSocket> _upgradeRawWebSocket({
    required String host,
    required int port,
    required bool isSecure,
    required String rawRequestTarget,
    required Map<String, String> additionalHeaders,
    required Duration timeout,
  }) async {
    final rawSocket = isSecure
        ? await SecureSocket.connect(host, port, timeout: timeout)
        : await Socket.connect(host, port, timeout: timeout);

    final random = Random.secure();
    final nonce = base64Encode(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );

    final request = StringBuffer()
      ..write('GET $rawRequestTarget HTTP/1.1\r\n')
      ..write(
        'Host: ${hostHeader(host: host, port: port, isSecure: isSecure)}\r\n',
      )
      ..write('Upgrade: websocket\r\n')
      ..write('Connection: Upgrade\r\n')
      ..write('Sec-WebSocket-Key: $nonce\r\n')
      ..write('Sec-WebSocket-Version: 13\r\n');
    for (final entry in additionalHeaders.entries) {
      final key = entry.key.trim();
      final value = entry.value.trim();
      if (key.isEmpty || value.isEmpty) continue;
      if (key.contains('\r') || key.contains('\n')) continue;
      if (value.contains('\r') || value.contains('\n')) continue;
      request.write('$key: $value\r\n');
    }
    request.write('\r\n');

    final buffer = <int>[];
    final headerEndCompleter = Completer<List<int>>();
    final wsBytesController = StreamController<Uint8List>();
    late StreamSubscription<Uint8List> socketSub;

    socketSub = rawSocket.listen(
      (chunk) {
        if (headerEndCompleter.isCompleted) {
          if (!wsBytesController.isClosed) wsBytesController.add(chunk);
          return;
        }
        buffer.addAll(chunk);
        final endIdx = _findHeaderEnd(buffer);
        if (endIdx != -1) {
          final headersBytes = buffer.sublist(0, endIdx);
          if (endIdx + 4 < buffer.length) {
            wsBytesController.add(
              Uint8List.fromList(buffer.sublist(endIdx + 4)),
            );
          }
          headerEndCompleter.complete(headersBytes);
        }
      },
      onError: (Object error, StackTrace stack) {
        if (!headerEndCompleter.isCompleted) {
          headerEndCompleter.completeError(error, stack);
        } else if (!wsBytesController.isClosed) {
          wsBytesController.addError(error, stack);
        }
      },
      onDone: () {
        if (!headerEndCompleter.isCompleted) {
          headerEndCompleter.completeError(
            const SocketException('Connection closed during WebSocket upgrade'),
          );
        }
        if (!wsBytesController.isClosed) {
          unawaited(wsBytesController.close());
        }
      },
    );
    wsBytesController.onCancel = socketSub.cancel;

    try {
      rawSocket.add(utf8.encode(request.toString()));
      await rawSocket.flush().timeout(timeout);
      final headerBytes = await headerEndCompleter.future.timeout(timeout);
      verifyUpgradeResponse(
        utf8.decode(headerBytes, allowMalformed: true),
        key: nonce,
        requestTarget: rawRequestTarget,
      );
    } on Object {
      await socketSub.cancel();
      rawSocket.destroy();
      if (!wsBytesController.isClosed) {
        unawaited(wsBytesController.close());
      }
      rethrow;
    }

    // Pings keep proxies from closing an idle session, and a missing answer
    // reveals a dead connection.
    return WebSocket.fromUpgradedSocket(
      _BridgedSocket(rawSocket, wsBytesController.stream),
      serverSide: false,
    )..pingInterval = const Duration(seconds: 20);
  }

  static int _findHeaderEnd(List<int> bytes) {
    for (var i = 0; i <= bytes.length - 4; i++) {
      if (bytes[i] == 13 &&
          bytes[i + 1] == 10 &&
          bytes[i + 2] == 13 &&
          bytes[i + 3] == 10) {
        return i;
      }
    }
    return -1;
  }
}

/// Resolved connection details for Komodo's terminal WebSocket.
@immutable
class TerminalEndpoint {
  const TerminalEndpoint({
    required this.host,
    required this.port,
    required this.isSecure,
    required this.basePath,
  });

  final String host;
  final int port;
  final bool isSecure;

  /// Base path prefix without a trailing slash (empty when none).
  final String basePath;
}

class _CallbackStringSink implements Sink<String> {
  _CallbackStringSink(this._onData);

  final void Function(String) _onData;

  @override
  void add(String data) => _onData(data);

  @override
  void close() {}
}

class _BridgedSocket extends Stream<Uint8List> implements Socket {
  _BridgedSocket(this._inner, this._stream);

  final Socket _inner;
  final Stream<Uint8List> _stream;

  @override
  StreamSubscription<Uint8List> listen(
    void Function(Uint8List event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return _stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  Encoding get encoding => _inner.encoding;
  @override
  set encoding(Encoding value) => _inner.encoding = value;
  @override
  void add(List<int> data) => _inner.add(data);
  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _inner.addError(error, stackTrace);
  @override
  Future<dynamic> addStream(Stream<List<int>> stream) =>
      _inner.addStream(stream);
  @override
  InternetAddress get address => _inner.address;
  @override
  Future<dynamic> close() => _inner.close();
  @override
  void destroy() => _inner.destroy();
  @override
  Future<dynamic> get done => _inner.done;
  @override
  Future<dynamic> flush() => _inner.flush();
  @override
  int get port => _inner.port;
  @override
  InternetAddress get remoteAddress => _inner.remoteAddress;
  @override
  int get remotePort => _inner.remotePort;
  @override
  bool setOption(SocketOption option, bool enabled) =>
      _inner.setOption(option, enabled);
  @override
  Uint8List getRawOption(RawSocketOption option) => _inner.getRawOption(option);
  @override
  void setRawOption(RawSocketOption option) => _inner.setRawOption(option);
  @override
  void write(Object? object) => _inner.write(object);
  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) =>
      _inner.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => _inner.writeCharCode(charCode);
  @override
  void writeln([Object? object = '']) => _inner.writeln(object);
}

/// Simulated interactive terminal session used in Demo Mode.
class DemoTerminalSocket implements TerminalConnection {
  DemoTerminalSocket({required this.targetLabel, required this.shell}) {
    scheduleMicrotask(() {
      if (_outputController.isClosed) return;
      _outputController.add(
        '\x1b[32mConnected to $targetLabel ($shell · Komodo Demo)\x1b[0m\r\n'
        'Type \x1b[1mhelp\x1b[0m, \x1b[1mdocker ps\x1b[0m, \x1b[1muname -a\x1b[0m, or \x1b[1muptime\x1b[0m.\r\n'
        '\r\n'
        'root@$targetLabel:~# docker ps --format "table {{.Names}}\\t{{.Status}}"\r\n'
        'NAMES           STATUS\r\n'
        'api-gateway     Up 14 days (healthy)\r\n'
        'postgres-main   Up 14 days (healthy)\r\n'
        'caddy-edge      Up 6 days (healthy)\r\n'
        'root@$targetLabel:~# ',
      );
    });
  }

  final String targetLabel;
  final String shell;
  final _outputController = StreamController<String>.broadcast();
  final _doneController = StreamController<void>.broadcast();
  final _lineBuffer = StringBuffer();
  var _connected = true;

  @override
  Stream<String> get output => _outputController.stream;

  @override
  Stream<void> get done => _doneController.stream;

  @override
  bool get isConnected => _connected;

  @override
  void sendInput(String data) {
    if (!_connected) return;
    for (final codeUnit in data.codeUnits) {
      if (codeUnit == 3) {
        // Ctrl+C
        _lineBuffer.clear();
        _outputController.add('^C\r\nroot@$targetLabel:~# ');
      } else if (codeUnit == 13 || codeUnit == 10) {
        final cmd = _lineBuffer.toString().trim();
        _lineBuffer.clear();
        _outputController.add('\r\n');
        _runDemoCommand(cmd);
      } else if (codeUnit == 127 || codeUnit == 8) {
        if (_lineBuffer.isNotEmpty) {
          final current = _lineBuffer.toString();
          _lineBuffer
            ..clear()
            ..write(current.substring(0, current.length - 1));
          _outputController.add('\b \b');
        }
      } else if (codeUnit >= 32) {
        final ch = String.fromCharCode(codeUnit);
        _lineBuffer.write(ch);
        _outputController.add(ch);
      }
    }
  }

  void _runDemoCommand(String cmd) {
    switch (cmd) {
      case '':
        break;
      case 'help':
        _outputController.add(
          'Demo commands: help, uname -a, uptime, docker ps, ls, whoami, clear\r\n',
        );
      case 'uname -a':
        _outputController.add(
          'Linux $targetLabel 6.8.0-komodo #1 SMP arm64 GNU/Linux\r\n',
        );
      case 'uptime':
        _outputController.add(
          ' 14:05:12 up 14 days,  3:22,  1 user,  load average: 1.12, 0.94, 0.78\r\n',
        );
      case 'whoami':
        _outputController.add('root\r\n');
      case 'ls':
        _outputController.add('compose.yaml  data  logs  nginx.conf\r\n');
      case 'docker ps':
        _outputController.add(
          'CONTAINER ID   IMAGE                      STATUS\r\n'
          '6f5b7a0a014a   komodo-core:2.3.4          Up 14 days\r\n'
          '9c7a54a9a43c   postgres:16-alpine         Up 14 days\r\n',
        );
      case 'clear':
        _outputController.add('\x1b[2J\x1b[H');
      default:
        _outputController.add('sh: $cmd: command simulated in demo mode\r\n');
    }
    _outputController.add('root@$targetLabel:~# ');
  }

  @override
  void sendResize({required int cols, required int rows}) {}

  @override
  Future<void> close() async {
    _connected = false;
    if (!_doneController.isClosed) {
      _doneController.add(null);
      await _doneController.close();
    }
    if (!_outputController.isClosed) {
      await _outputController.close();
    }
  }
}
