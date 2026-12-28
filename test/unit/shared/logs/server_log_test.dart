import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/shared/logs/server_log.dart';

void main() {
  group('ServerLogSnapshot.capped', () {
    test('retains only the selected number of matching lines', () {
      final source = List.generate(
        1000,
        (index) => 'TASK $index ${List.filled(240, '*').join()}',
      ).join('\n');

      final capped = ServerLogSnapshot(stdout: source).capped(tail: 200);

      expect(capped.truncated, isTrue);
      expect(capped.combined, startsWith('[Output truncated'));
      expect(capped.stdout, isNot(contains('TASK 799 ')));
      expect(capped.stdout, contains('TASK 800 '));
      expect(capped.stdout, contains('TASK 999 '));
      expect(capped.stdout.split('\n'), hasLength(200));
    });

    test('caps a pathological single line by character count', () {
      final capped = ServerLogSnapshot(
        stdout: List.filled(300000, 'x').join(),
      ).capped(tail: 200);

      expect(capped.truncated, isTrue);
      expect(capped.stdout.length, 250000);
    });

    test('leaves small output unchanged', () {
      const source = ServerLogSnapshot(stdout: 'PLAY one\nTASK two');

      final capped = source.capped(tail: 200);

      expect(capped.truncated, isFalse);
      expect(capped.combined, 'PLAY one\nTASK two');
    });
  });

  group('ServerLogSnapshot.capped with several services', () {
    String lines(String service, int count, {int padding = 0}) => List.generate(
      count,
      (i) =>
          '$service  | 2026-10-10T09:${(i ~/ 60).toString().padLeft(2, '0')}:'
          '${(i % 60).toString().padLeft(2, '0')}.000000000Z '
          '$service line $i ${'x' * padding}',
    ).join('\n');

    test('keeps the tail of every service', () {
      final capped = ServerLogSnapshot(
        stdout: '${lines('api-1', 150)}\n${lines('db-1', 150)}',
      ).capped(tail: 100);

      expect(capped.truncated, isTrue);
      expect(capped.stdout, isNot(contains('api-1 line 49 ')));
      expect(capped.stdout, contains('api-1 line 50 '));
      expect(capped.stdout, contains('db-1 line 50 '));
      expect(capped.stdout.split('\n'), hasLength(200));
    });

    test('is not truncated when each service stays within the tail', () {
      final capped = ServerLogSnapshot(
        stdout: '${lines('api-1', 100)}\n${lines('db-1', 100)}\n',
      ).capped(tail: 100);

      expect(capped.truncated, isFalse);
    });

    test('drops the oldest lines, not a service, at the size limit', () {
      final capped = ServerLogSnapshot(
        stdout:
            '${lines('api-1', 100, padding: 100)}\n'
            '${lines('db-1', 100, padding: 100)}',
      ).capped(tail: 100, maxCharacters: 5000);

      expect(capped.truncated, isTrue);
      expect(capped.stdout, contains('api-1 line 99 '));
      expect(capped.stdout, contains('db-1 line 99 '));
      expect(capped.stdout, isNot(contains('line 10 ')));
    });
  });
}
