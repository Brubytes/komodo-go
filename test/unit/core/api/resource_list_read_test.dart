import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/api/resource_list_read.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements KomodoApiClient;

void main() {
  setUpAll(() {
    registerFallbackValue(
      const RpcRequest<dynamic>(type: 'fallback', params: <String, dynamic>{}),
    );
  });

  test('reads the complete list with one unlimited request', () async {
    final client = _MockApiClient();
    when(() => client.capabilities).thenReturn(KomodoApiCapabilities.v23);
    when(
      () => client.read(any()),
    ).thenAnswer((_) async => List<dynamic>.generate(151, (index) => index));

    final result = await readFullList(
      client,
      type: 'ListActions',
      params: const ResourceListOptions().params(),
    );

    expect(result, hasLength(151));
    final request =
        verify(() => client.read(captureAny())).captured.single
            as RpcRequest<dynamic>;
    // Without a limit, Core would cut the list at its default page size.
    expect(request.params, containsPair('limit', 0));
    expect(request.params, containsPair('page', 0));
  });

  test('Komodo 2.2 performs one unpaginated list request', () async {
    final client = _MockApiClient();
    when(() => client.capabilities).thenReturn(KomodoApiCapabilities.v22);
    when(
      () => client.read(any()),
    ).thenAnswer((_) async => List<dynamic>.generate(80, (index) => index));

    final result = await readFullList(
      client,
      type: 'ListActions',
      params: const ResourceListOptions(
        terms: 'deploy',
        sortDesc: true,
      ).params(),
    );

    expect(result, hasLength(80));
    final request =
        verify(
              () => client.read(captureAny()),
            ).captured.single
            as RpcRequest<dynamic>;
    expect(request.params, <String, dynamic>{
      'query': <String, dynamic>{
        'names': <String>[],
        'templates': 'Include',
        'tags': <String>[],
        'tag_behavior': 'All',
        'specific': <String, dynamic>{},
      },
    });
  });

  test('ResourceListOptions forwards v2.3 filters and ordering', () {
    final params = const ResourceListOptions(
      terms: 'api',
      names: ['prod'],
      tags: ['critical'],
      tagBehavior: 'Any',
      templates: 'Exclude',
      sortBy: 'UpdatedAt',
      sortDesc: true,
    ).params();

    expect(params, <String, dynamic>{
      'query': <String, dynamic>{
        'terms': 'api',
        'names': <String>['prod'],
        'templates': 'Exclude',
        'tags': <String>['critical'],
        'tag_behavior': 'Any',
        'specific': <String, dynamic>{},
      },
      'sort_by': 'UpdatedAt',
      'sort_desc': true,
    });
  });
}
