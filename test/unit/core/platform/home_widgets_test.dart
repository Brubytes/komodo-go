import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/platform/home_widgets.dart';

void main() {
  test('opens pages of the app', () {
    final link = HomeWidgetLink.tryParse({
      'route': '/resources/stacks/1?name=a%2Bb',
      'connection': 'c',
    });
    expect(link?.route, '/resources/stacks/1?name=a%2Bb');
    expect(link?.connectionId, 'c');
    expect(HomeWidgetLink.tryParse({'route': '/'})?.connectionId, isNull);
  });

  test('ignores everything else, since any app can send a link', () {
    for (final route in [
      null,
      7,
      '',
      'https://example.com/resources',
      '//example.com/resources',
      '/login',
      '/resourcesx',
      '/resources/servers/1/terminal',
    ]) {
      expect(
        HomeWidgetLink.tryParse({'route': route}),
        isNull,
        reason: '$route',
      );
    }
    expect(HomeWidgetLink.tryParse(null), isNull);
  });
}
