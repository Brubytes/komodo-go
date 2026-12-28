import 'dart:async';

import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/demo/demo_config.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/features/terminals/data/models/terminal_models.dart';
import 'package:komodo_go/features/terminals/data/services/komodo_terminal_socket.dart';
import 'package:komodo_go/features/terminals/presentation/providers/terminals_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

enum _ConnectionState { connecting, connected, disconnected, error }

/// Interactive WebSocket terminal view for Komodo servers and containers.
class TerminalSessionView extends ConsumerStatefulWidget {
  const TerminalSessionView({
    required this.target,
    required this.title,
    this.initialShell,
    this.socketFactory,
    super.key,
  });

  final TerminalTarget target;
  final String title;
  final String? initialShell;

  /// Optional test hook to inject a fake [TerminalConnection].
  final Future<TerminalConnection> Function(
    TerminalTarget target,
    String terminalName,
    String shell,
  )?
  socketFactory;

  @override
  ConsumerState<TerminalSessionView> createState() =>
      _TerminalSessionViewState();
}

class _TerminalSessionViewState extends ConsumerState<TerminalSessionView> {
  late final Terminal _terminal;
  late final TerminalController _controller;
  late final FocusNode _terminalFocusNode;
  var _keyboardFocused = false;

  TerminalConnection? _connection;
  StreamSubscription<String>? _outputSub;
  StreamSubscription<void>? _doneSub;

  _ConnectionState _status = _ConnectionState.connecting;
  String? _errorMessage;
  String _activeTerminalName = 'main';
  late String _activeShell;
  double _fontSize = 13;
  var _disposed = false;

  // Coalesce bursty PTY output chunks into one Terminal.write per frame (~16ms)
  // and debounce intermediate resize events during keyboard/split animations.
  final StringBuffer _pendingOutput = StringBuffer();
  Timer? _outputFlushTimer;
  Timer? _resizeDebounceTimer;
  (int, int)? _lastSentSize;
  (int, int)? _pendingResize;

  /// Incremented for every bootstrap/connect/delete so results of superseded
  /// in-flight connects can be detected and closed.
  var _connectGeneration = 0;

  /// Longer in the background and the system has likely cut the socket, even
  /// if that was not reported yet.
  static const _maxBackgroundTime = Duration(seconds: 5);

  late final AppLifecycleListener _lifecycleListener;
  DateTime? _hiddenAt;

  bool _isStale(int generation) =>
      _disposed || !mounted || generation != _connectGeneration;

  void _enqueueOutput(String chunk) {
    if (chunk.isEmpty) return;
    _pendingOutput.write(chunk);
    _outputFlushTimer ??= Timer(
      const Duration(milliseconds: 16),
      _flushOutput,
    );
  }

  void _flushOutput() {
    _outputFlushTimer?.cancel();
    _outputFlushTimer = null;
    if (_disposed || _pendingOutput.isEmpty) {
      _pendingOutput.clear();
      return;
    }
    final batch = _pendingOutput.toString();
    _pendingOutput.clear();
    _terminal.write(batch);
  }

  void _scheduleResize(int cols, int rows) {
    if (cols <= 0 || rows <= 0) return;
    final next = (cols, rows);
    if (next == _lastSentSize && _resizeDebounceTimer == null) return;
    _pendingResize = next;
    _resizeDebounceTimer?.cancel();
    _resizeDebounceTimer = Timer(const Duration(milliseconds: 80), () {
      _resizeDebounceTimer = null;
      final size = _pendingResize;
      _pendingResize = null;
      if (_disposed || size == null || size == _lastSentSize) return;
      _lastSentSize = size;
      _connection?.sendResize(cols: size.$1, rows: size.$2);
    });
  }

  @override
  void initState() {
    super.initState();
    _activeShell = widget.initialShell ?? widget.target.defaultShell;
    _terminal = Terminal(maxLines: 5000)
      ..onOutput = (data) {
        _connection?.sendInput(data);
      }
      ..onResize = (width, height, pixelWidth, pixelHeight) {
        _scheduleResize(width, height);
      };
    _controller = TerminalController();
    _terminalFocusNode = FocusNode()..addListener(_handleTerminalFocus);
    _lifecycleListener = AppLifecycleListener(
      onHide: () {
        // A session that ended before stays ended.
        if (_status == _ConnectionState.connected) _hiddenAt = DateTime.now();
      },
      onResume: _handleResume,
    );
    unawaited(_bootstrapSession());
  }

  /// Reattaches to the session that was open when the app was left.
  void _handleResume() {
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    if (hiddenAt == null) return;
    final isDemo =
        ref.read(activeConnectionProvider)?.connectionId == demoConnectionId;
    if (isDemo) return;
    final dropped = _status != _ConnectionState.connected;
    final away = DateTime.now().difference(hiddenAt);
    if (dropped || away >= _maxBackgroundTime) {
      unawaited(_connectActiveSession());
    }
  }

  void _handleTerminalFocus() {
    if (!mounted) return;
    final focused = _terminalFocusNode.hasFocus;
    if (focused == _keyboardFocused) return;
    setState(() => _keyboardFocused = focused);
  }

  void _toggleKeyboard() {
    if (_terminalFocusNode.hasFocus) {
      _terminalFocusNode.unfocus();
      FocusManager.instance.primaryFocus?.unfocus();
    } else {
      _terminalFocusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _lifecycleListener.dispose();
    _outputFlushTimer?.cancel();
    _outputFlushTimer = null;
    _pendingOutput.clear();
    _resizeDebounceTimer?.cancel();
    _resizeDebounceTimer = null;
    unawaited(_disconnect());
    _terminalFocusNode
      ..removeListener(_handleTerminalFocus)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _bootstrapSession() async {
    final generation = ++_connectGeneration;
    setState(() {
      _status = _ConnectionState.connecting;
      _errorMessage = null;
    });

    try {
      final existing = await ref.read(
        targetTerminalsProvider(widget.target).future,
      );
      if (_isStale(generation)) return;

      if (existing.isNotEmpty) {
        _activeTerminalName = existing.first.name;
        if (existing.first.command.isNotEmpty) {
          _activeShell = existing.first.command;
        }
      } else {
        final created = await ref
            .read(terminalActionsProvider.notifier)
            .createTerminal(
              target: widget.target,
              name: _activeTerminalName,
              command: _activeShell,
            );
        if (_isStale(generation)) return;
        if (created != null && created.name.isNotEmpty) {
          _activeTerminalName = created.name;
        }
      }

      await _connectActiveSession();
    } on Object catch (error) {
      if (_isStale(generation)) return;
      setState(() {
        _status = _ConnectionState.error;
        _errorMessage = error.toString();
      });
    }
  }

  Future<void> _connectActiveSession() async {
    final generation = ++_connectGeneration;
    await _disconnect();
    if (_isStale(generation)) return;

    setState(() {
      _status = _ConnectionState.connecting;
      _errorMessage = null;
    });

    try {
      final TerminalConnection conn;
      if (widget.socketFactory != null) {
        conn = await widget.socketFactory!(
          widget.target,
          _activeTerminalName,
          _activeShell,
        );
      } else {
        final active = ref.read(activeConnectionProvider);
        if (active == null) {
          throw StateError('No active Komodo connection.');
        }
        if (active.connectionId == demoConnectionId) {
          conn = DemoTerminalSocket(
            targetLabel: widget.title.toLowerCase().replaceAll(' ', '-'),
            shell: _activeShell,
          );
        } else {
          conn = await KomodoTerminalSocket.connect(
            baseUrl: active.credentials.baseUrl,
            apiKey: active.credentials.apiKey,
            apiSecret: active.credentials.apiSecret,
            target: widget.target,
            terminalName: _activeTerminalName,
            initCommand: _activeShell,
            additionalHeaders: active.credentials.additionalHeaders(),
          );
        }
      }

      if (_isStale(generation)) {
        await conn.close();
        return;
      }

      _connection = conn;
      _lastSentSize = null;
      _resetScreen();
      _outputSub = conn.output.listen(
        _enqueueOutput,
        onError: (Object err) {
          if (_disposed || !mounted) return;
          _flushOutput();
          setState(() {
            _status = _ConnectionState.error;
            _errorMessage = err.toString();
          });
        },
      );
      _doneSub = conn.done.listen((_) {
        if (_disposed || !mounted) return;
        _flushOutput();
        _terminal.write('\r\n\x1b[33m[Session closed]\x1b[0m\r\n');
        setState(() => _status = _ConnectionState.disconnected);
      });

      if (_terminal.viewWidth > 0 && _terminal.viewHeight > 0) {
        _lastSentSize = (_terminal.viewWidth, _terminal.viewHeight);
        conn.sendResize(cols: _terminal.viewWidth, rows: _terminal.viewHeight);
      }

      setState(() => _status = _ConnectionState.connected);
    } on Object catch (error) {
      if (_isStale(generation)) return;
      setState(() {
        _status = _ConnectionState.error;
        _errorMessage = error.toString();
      });
    }
  }

  /// The server replays a session's history on connect, so whatever is on
  /// screen would appear twice. Also leaves modes a full-screen program set.
  void _resetScreen() {
    _terminal
      ..write(
        '\x1b[?1049l\x1b[?1l\x1b[?2004l'
        '\x1b[?1000l\x1b[?1002l\x1b[?1003l'
        '\x1b>\x1b[r\x1b[?25h\x1b[0m',
      )
      ..buffer.clear()
      ..setCursor(0, 0);
  }

  Future<void> _disconnect() async {
    _outputFlushTimer?.cancel();
    _outputFlushTimer = null;
    _pendingOutput.clear();
    _resizeDebounceTimer?.cancel();
    _resizeDebounceTimer = null;
    _lastSentSize = null;
    _pendingResize = null;
    await _outputSub?.cancel();
    _outputSub = null;
    await _doneSub?.cancel();
    _doneSub = null;
    final existing = _connection;
    _connection = null;
    if (existing != null) {
      try {
        await existing.close();
      } on Object {
        // Best effort close.
      }
    }
  }

  Future<void> _createNewSession() async {
    final result = await showDialog<({String name, String shell})>(
      context: context,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (_) =>
          _NewTerminalDialog(defaultShell: widget.target.defaultShell),
    );
    if (result == null || !mounted) return;

    final created = await ref
        .read(terminalActionsProvider.notifier)
        .createTerminal(
          target: widget.target,
          name: result.name,
          command: result.shell,
        );
    if (!mounted) return;
    if (created == null) {
      final err = ref.read(terminalActionsProvider).asError?.error;
      AppSnackBar.show(
        context,
        err != null ? 'Failed: $err' : 'Failed to create terminal',
        tone: AppSnackBarTone.error,
      );
      return;
    }

    _activeTerminalName = created.name;
    _activeShell = result.shell;
    await _connectActiveSession();
  }

  Future<void> _deleteActiveSession() async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete terminal session?',
      message: 'Terminate and remove session "$_activeTerminalName"?',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    // Supersede any in-flight connect so it doesn't reattach after delete.
    _connectGeneration++;
    await _disconnect();
    final ok = await ref
        .read(terminalActionsProvider.notifier)
        .deleteTerminal(target: widget.target, terminal: _activeTerminalName);
    if (!mounted) return;
    if (ok) {
      AppSnackBar.show(
        context,
        'Deleted session "$_activeTerminalName"',
        tone: AppSnackBarTone.success,
      );
      setState(() => _status = _ConnectionState.disconnected);
      return;
    }
    final error = ref.read(terminalActionsProvider).asError?.error;
    AppSnackBar.show(
      context,
      error != null
          ? 'Failed to delete session: $error'
          : 'Failed to delete session',
      tone: AppSnackBarTone.error,
    );
    // The session still exists, so attach to it again.
    await _connectActiveSession();
  }

  /// Sends a cursor key in the form the running program asked for: vim, less
  /// and others switch on application cursor keys.
  void _sendArrow(String letter) {
    final prefix = _terminal.cursorKeysMode ? '\x1bO' : '\x1b[';
    _connection?.sendInput('$prefix$letter');
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;
    // Honors bracketed paste, so the shell does not run pasted lines one by
    // one.
    _terminal.paste(text);
  }

  @override
  Widget build(BuildContext context) {
    final terminalsAsync = ref.watch(targetTerminalsProvider(widget.target));
    // Keep the autoDispose actions notifier alive while this screen is shown,
    // so create/delete requests are not cut off mid-flight.
    ref.watch(terminalActionsProvider);
    final terminals = terminalsAsync.value ?? const <TerminalInfo>[];
    final scheme = Theme.of(context).colorScheme;

    final appBarStatus = switch (_status) {
      _ConnectionState.connected => const MainAppBarStatus(
        label: 'Connected',
        tone: PillTone.success,
      ),
      _ConnectionState.connecting => const MainAppBarStatus(
        label: 'Connecting…',
        tone: PillTone.warning,
      ),
      _ConnectionState.disconnected => const MainAppBarStatus(
        label: 'Disconnected',
      ),
      _ConnectionState.error => const MainAppBarStatus(
        label: 'Error',
        tone: PillTone.alert,
      ),
    };

    return Scaffold(
      appBar: MainAppBar(
        title: widget.title,
        icon: AppIcons.terminal,
        status: appBarStatus,
        actions: [
          IconButton(
            tooltip: 'New terminal session',
            icon: const Icon(AppIcons.add),
            onPressed: () => unawaited(_createNewSession()),
          ),
          IconButton(
            tooltip: 'Reconnect',
            icon: const Icon(AppIcons.refresh),
            onPressed: () => unawaited(_connectActiveSession()),
          ),
          IconButton(
            tooltip: 'Delete session',
            icon: Icon(AppIcons.delete, color: scheme.error),
            onPressed: () => unawaited(_deleteActiveSession()),
          ),
        ],
      ),
      body: Column(
        children: [
          if (terminals.isNotEmpty)
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: terminals.length,
                separatorBuilder: (_, _) => const Gap(AppSpacing.xs),
                itemBuilder: (context, index) {
                  final session = terminals[index];
                  final selected = session.name == _activeTerminalName;
                  return Center(
                    child: ChoiceChip(
                      label: Text(session.name),
                      selected: selected,
                      selectedColor: scheme.primary,
                      checkmarkColor: scheme.onPrimary,
                      labelStyle: TextStyle(
                        color: selected
                            ? scheme.onPrimary
                            : scheme.onSurfaceVariant,
                        fontWeight: selected ? FontWeight.w600 : null,
                      ),
                      visualDensity: VisualDensity.compact,
                      // Without a callback the chip would look disabled.
                      onSelected: (_) {
                        if (selected) return;
                        setState(() {
                          _activeTerminalName = session.name;
                          if (session.command.isNotEmpty) {
                            _activeShell = session.command;
                          }
                        });
                        _terminal.buffer.clear();
                        unawaited(_connectActiveSession());
                      },
                    ),
                  );
                },
              ),
            ),
          Expanded(
            child: _status == _ConnectionState.error
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(AppIcons.error, size: 36, color: scheme.error),
                          const Gap(AppSpacing.sm),
                          Text(
                            'Terminal connection failed',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          if (_errorMessage != null) ...[
                            const Gap(AppSpacing.xs),
                            Text(
                              _errorMessage!,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                          const Gap(AppSpacing.md),
                          FilledButton.icon(
                            onPressed: () => unawaited(_bootstrapSession()),
                            icon: const Icon(AppIcons.refresh, size: 16),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                : RepaintBoundary(
                    child: TerminalView(
                      _terminal,
                      controller: _controller,
                      focusNode: _terminalFocusNode,
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      textStyle: TerminalStyle(fontSize: _fontSize),
                    ),
                  ),
          ),
          _MobileTerminalKeyBar(
            keyboardVisible: _keyboardFocused,
            onToggleKeyboard: _toggleKeyboard,
            onKey: (sequence) => _connection?.sendInput(sequence),
            onArrow: _sendArrow,
            onPaste: () => unawaited(_pasteFromClipboard()),
            onZoomOut: () =>
                setState(() => _fontSize = (_fontSize - 1).clamp(9, 22)),
            onZoomIn: () =>
                setState(() => _fontSize = (_fontSize + 1).clamp(9, 22)),
          ),
        ],
      ),
    );
  }
}

class _MobileTerminalKeyBar extends StatelessWidget {
  const _MobileTerminalKeyBar({
    required this.keyboardVisible,
    required this.onToggleKeyboard,
    required this.onKey,
    required this.onArrow,
    required this.onPaste,
    required this.onZoomOut,
    required this.onZoomIn,
  });

  final bool keyboardVisible;
  final VoidCallback onToggleKeyboard;
  final ValueChanged<String> onKey;
  final ValueChanged<String> onArrow;
  final VoidCallback onPaste;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomIn;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget keyButton(String label, VoidCallback onTap, {String? tooltip}) {
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Tooltip(
              message: tooltip ?? label,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: Row(
          children: [
            Expanded(
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 6,
                ),
                children: [
                  keyButton('ESC', () => onKey('\x1b')),
                  keyButton('TAB', () => onKey('\t')),
                  keyButton(
                    'Ctrl+C',
                    () => onKey('\x03'),
                    tooltip: 'Interrupt',
                  ),
                  keyButton('Ctrl+D', () => onKey('\x04'), tooltip: 'EOF'),
                  keyButton(
                    'Ctrl+L',
                    () => onKey('\x0c'),
                    tooltip: 'Clear screen',
                  ),
                  keyButton(
                    '↑',
                    () => onArrow('A'),
                    tooltip: 'Up',
                  ),
                  keyButton(
                    '↓',
                    () => onArrow('B'),
                    tooltip: 'Down',
                  ),
                  keyButton(
                    '←',
                    () => onArrow('D'),
                    tooltip: 'Left',
                  ),
                  keyButton(
                    '→',
                    () => onArrow('C'),
                    tooltip: 'Right',
                  ),
                  keyButton('|', () => onKey('|')),
                  keyButton('/', () => onKey('/')),
                  keyButton('~', () => onKey('~')),
                  keyButton('Paste', onPaste),
                  keyButton('A-', onZoomOut, tooltip: 'Smaller font'),
                  keyButton('A+', onZoomIn, tooltip: 'Larger font'),
                ],
              ),
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              indent: 8,
              endIndent: 8,
              color: scheme.outlineVariant,
            ),
            IconButton(
              key: const ValueKey('terminal_keyboard_toggle'),
              tooltip: keyboardVisible ? 'Hide keyboard' : 'Show keyboard',
              icon: Icon(
                keyboardVisible ? AppIcons.keyboardHide : AppIcons.keyboard,
                size: 20,
              ),
              onPressed: onToggleKeyboard,
            ),
          ],
        ),
      ),
    );
  }
}

class _NewTerminalDialog extends StatefulWidget {
  const _NewTerminalDialog({required this.defaultShell});

  final String defaultShell;

  @override
  State<_NewTerminalDialog> createState() => _NewTerminalDialogState();
}

class _NewTerminalDialogState extends State<_NewTerminalDialog> {
  final _nameController = TextEditingController();
  late final TextEditingController _shellController;
  String? _error;

  @override
  void initState() {
    super.initState();
    _shellController = TextEditingController(text: widget.defaultShell);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _shellController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a session name');
      return;
    }
    final shell = _shellController.text.trim().isEmpty
        ? widget.defaultShell
        : _shellController.text.trim();
    Navigator.of(context).pop((name: name, shell: shell));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New terminal session'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Session name',
              hintText: 'e.g. debug',
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const Gap(AppSpacing.sm),
          TextField(
            controller: _shellController,
            decoration: const InputDecoration(
              labelText: 'Shell / command',
              hintText: 'bash or sh',
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Open')),
      ],
    );
  }
}
