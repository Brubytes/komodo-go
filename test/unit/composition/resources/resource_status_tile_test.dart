import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/composition/resources/resource_status_tile.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';

void main() {
  test('counts states with the most urgent first and skips templates', () {
    final counts = countResourceStates(
      ['ok', 'new', 'dead', 'ok', 'busy', 'template'],
      (item) => switch (item) {
        'ok' => ('Running', PillTone.success),
        'new' => ('Down', PillTone.info),
        'dead' => ('Stopped', PillTone.alert),
        'busy' => ('Deploying', PillTone.warning),
        _ => null,
      },
    );
    expect(counts, const [
      ResourceStatusCount('Stopped', PillTone.alert, 1),
      ResourceStatusCount('Deploying', PillTone.warning, 1),
      ResourceStatusCount('Down', PillTone.info, 1),
      ResourceStatusCount('Running', PillTone.success, 2),
    ]);
  });
}
