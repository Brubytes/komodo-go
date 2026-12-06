import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/features/servers/data/models/server_docker.dart';

void main() {
  group('DockerImageListItem', () {
    test('deletes by repo:tag name so multi-tagged images work', () {
      final image = DockerImageListItem.fromJson(const {
        'id': 'sha256:ed2dcc5679354d1c17b64f71343e311652c575a6',
        'name': 'alpine:3.21',
      });

      expect(image.deleteIdentifier, 'alpine:3.21');
      expect(
        image.apiIdentifier,
        'sha256:ed2dcc5679354d1c17b64f71343e311652c575a6',
      );
      expect(image.isDangling, isFalse);
    });

    for (final name in ['', '<none>', '<none>:<none>', 'sha256:abc']) {
      test('falls back to the image ID for unusable name "$name"', () {
        final image = DockerImageListItem.fromJson({
          'id': 'sha256:abc',
          'name': name,
        });

        expect(image.deleteIdentifier, 'sha256:abc');
        expect(image.isDangling, isTrue);
        expect(image.displayName, 'abc');
      });
    }
  });

  group('DockerNetworkListItem', () {
    for (final name in [
      'bridge',
      'host',
      'none',
      'docker_gwbridge',
      'ingress',
    ]) {
      test('$name is built in', () {
        expect(
          DockerNetworkListItem.fromJson({'name': name}).isBuiltIn,
          isTrue,
        );
      });
    }

    test('custom networks are not built in', () {
      expect(
        DockerNetworkListItem.fromJson(const {'name': 'edge-net'}).isBuiltIn,
        isFalse,
      );
    });
  });
}
