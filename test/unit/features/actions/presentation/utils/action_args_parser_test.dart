import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/features/actions/presentation/utils/action_args_parser.dart';

void main() {
  group('parseActionRuntimeArgs', () {
    test('returns null for empty or whitespace input', () {
      expect(parseActionRuntimeArgs(''), isNull);
      expect(parseActionRuntimeArgs('   \n\t  '), isNull);
    });

    test('parses KEY=value lines with comments, quotes, and equals signs', () {
      final result = parseActionRuntimeArgs('''
# comment line
ENV=prod
TOKEN="abc=123="
SINGLE='hello world'

EMPTY=
''');
      expect(result, <String, dynamic>{
        'ENV': 'prod',
        'TOKEN': 'abc=123=',
        'SINGLE': 'hello world',
        'EMPTY': '',
      });
    });

    test('returns null when only comments are entered', () {
      expect(parseActionRuntimeArgs('# only a comment'), isNull);
    });

    test('parses JSON objects with typed values', () {
      final result = parseActionRuntimeArgs(
        '{"dry_run": true, "retries": 3, "tag": "v1"}',
      );
      expect(result, <String, dynamic>{
        'dry_run': true,
        'retries': 3,
        'tag': 'v1',
      });
    });

    test('returns null for empty JSON object', () {
      expect(parseActionRuntimeArgs('{}'), isNull);
    });

    test('throws FormatException on invalid JSON', () {
      expect(
        () => parseActionRuntimeArgs('{bad json}'),
        throwsA(isA<FormatException>()),
      );
    });

    test('throws FormatException on lines missing =', () {
      expect(
        () => parseActionRuntimeArgs('INVALID_LINE'),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
