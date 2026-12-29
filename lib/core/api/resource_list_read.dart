import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/query_templates.dart';

/// Common filters and ordering supported by Komodo v2.3 resource list APIs.
class ResourceListOptions {
  const ResourceListOptions({
    this.terms = '',
    this.names = const [],
    this.tags = const [],
    this.tagBehavior = 'All',
    this.templates = 'Include',
    this.sortBy = 'Name',
    this.sortDesc = false,
  });

  final String terms;
  final List<String> names;
  final List<String> tags;
  final String tagBehavior;
  final String templates;
  final String sortBy;
  final bool sortDesc;

  Map<String, dynamic> params({Map<String, dynamic>? specific}) =>
      <String, dynamic>{
        'query': emptyQuery(
          specific: specific,
          terms: terms,
          names: names,
          tags: tags,
          tagBehavior: tagBehavior,
          templates: templates,
        ),
        'sort_by': sortBy,
        'sort_desc': sortDesc,
      };
}

/// Reads a complete resource list using the connected Core's API generation.
///
/// Repository list methods historically returned the complete collection. This
/// helper retains that contract with a single request: Komodo 2.2 does not
/// paginate, and 2.3+ returns everything for `limit: 0` (without a limit it
/// would truncate the list to its default page size).
Future<List<dynamic>> readFullList(
  KomodoApiClient client, {
  required String type,
  required Map<String, dynamic> params,
}) async {
  if (!client.capabilities.supportsPaginatedResourceLists) {
    final legacyParams = Map<String, dynamic>.from(params)
      ..remove('sort_by')
      ..remove('sort_desc');
    final query = legacyParams['query'];
    if (query is Map) {
      legacyParams['query'] = Map<String, dynamic>.from(query)..remove('terms');
    }

    final response = await client.read(
      RpcRequest(type: type, params: legacyParams),
    );
    return response as List<dynamic>? ?? const <dynamic>[];
  }

  final response = await client.read(
    RpcRequest(
      type: type,
      params: <String, dynamic>{...params, 'page': 0, 'limit': 0},
    ),
  );
  return response as List<dynamic>? ?? const <dynamic>[];
}
