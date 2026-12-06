import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/features/terminals/data/models/terminal_models.dart';
import 'package:komodo_go/features/terminals/data/repositories/terminal_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'terminals_provider.g.dart';

@riverpod
Future<List<TerminalInfo>> targetTerminals(
  Ref ref,
  TerminalTarget target,
) async {
  final repository = ref.watch(terminalRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listTerminals(target));
}

@riverpod
class TerminalActions extends _$TerminalActions {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  Future<TerminalInfo?> createTerminal({
    required TerminalTarget target,
    required String name,
    String? command,
  }) async {
    final repository = ref.read(terminalRepositoryProvider);
    if (repository == null) {
      state = AsyncValue.error('Not authenticated', StackTrace.current);
      return null;
    }
    state = const AsyncValue.loading();
    final result = await repository.createTerminal(
      target: target,
      name: name,
      command: command,
    );
    if (!ref.mounted) return null;
    return result.fold(
      (failure) {
        state = AsyncValue.error(failure.displayMessage, StackTrace.current);
        return null;
      },
      (created) {
        state = const AsyncValue.data(null);
        ref.invalidate(targetTerminalsProvider(target));
        return created;
      },
    );
  }

  Future<bool> deleteTerminal({
    required TerminalTarget target,
    required String terminal,
  }) async {
    final repository = ref.read(terminalRepositoryProvider);
    if (repository == null) return false;
    state = const AsyncValue.loading();
    final result = await repository.deleteTerminal(
      target: target,
      terminal: terminal,
    );
    if (!ref.mounted) return false;
    return result.fold(
      (failure) {
        state = AsyncValue.error(failure.displayMessage, StackTrace.current);
        return false;
      },
      (_) {
        state = const AsyncValue.data(null);
        ref.invalidate(targetTerminalsProvider(target));
        return true;
      },
    );
  }
}
