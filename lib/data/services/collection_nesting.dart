import 'package:server_core/server_core.dart' hide ImageType;

import '../utils/bounded_concurrency.dart';

/// Which collections in a Collections library sit inside another collection,
/// and which ones are pinned to the top.
///
/// Jellyfin lists every collection at the top of a Collections library, even
/// one that only exists as a child of another (Holiday > Christmas > ...), and
/// has no setting to hide them. Plex calls this a collection's visibility; here
/// the app works it out from the collections themselves.
class CollectionLayout {
  /// Collections that are a child of another collection. They stay reachable
  /// by opening their parent.
  final Set<String> nestedIds;

  /// Top-level collections to show first, in pin order, as raw item maps.
  final List<Map<String, dynamic>> pinned;

  const CollectionLayout({required this.nestedIds, required this.pinned});

  static const empty = CollectionLayout(nestedIds: {}, pinned: []);
}

class CollectionNesting {
  CollectionNesting._();

  static const _concurrency = 6;
  static const _cacheFor = Duration(minutes: 5);
  static final _cache = <String, (DateTime, CollectionLayout)>{};

  /// Forgets what was read, so the next browse reads the collections again.
  static void clearCache() => _cache.clear();

  /// Reads every collection in [libraryId] and the collections each one
  /// holds. [pinnedNames] match collection names without regard to case.
  /// Fails soft: on any error the library shows as Jellyfin lists it.
  static Future<CollectionLayout> layoutFor(
    MediaServerClient client,
    String libraryId, {
    required List<String> pinnedNames,
    required String fields,
  }) async {
    final key = '${client.baseUrl}|${client.userId}|$libraryId|'
        '${pinnedNames.join(',')}';
    final cached = _cache[key];
    if (cached != null && DateTime.now().difference(cached.$1) < _cacheFor) {
      return cached.$2;
    }

    try {
      final response = await client.itemsApi.getItems(
        parentId: libraryId,
        includeItemTypes: const ['BoxSet'],
        recursive: true,
        sortBy: 'SortName',
        fields: fields,
      );
      final collections = ((response['Items'] as List?) ?? const [])
          .whereType<Map>()
          .map((raw) => raw.cast<String, dynamic>())
          .where((raw) => (raw['Id']?.toString() ?? '').isNotEmpty)
          .toList();

      final children = await mapBounded<Map<String, dynamic>, List<String>>(
        collections,
        _concurrency,
        (collection) async {
          final inner = await client.itemsApi.getItems(
            parentId: collection['Id'].toString(),
            includeItemTypes: const ['BoxSet'],
            enableTotalRecordCount: false,
          );
          return ((inner['Items'] as List?) ?? const [])
              .whereType<Map>()
              .map((raw) => raw['Id']?.toString() ?? '')
              .where((id) => id.isNotEmpty)
              .toList();
        },
      );

      final layout = buildLayout(
        collections: collections,
        childIds: [for (final ids in children) ids ?? const <String>[]],
        pinnedNames: pinnedNames,
      );
      _cache[key] = (DateTime.now(), layout);
      return layout;
    } catch (_) {
      return CollectionLayout.empty;
    }
  }

  /// Works out the layout from [collections] and, for each one at the same
  /// position, the ids of the collections it holds.
  static CollectionLayout buildLayout({
    required List<Map<String, dynamic>> collections,
    required List<List<String>> childIds,
    required List<String> pinnedNames,
  }) {
    final nested = <String>{};
    for (var i = 0; i < collections.length && i < childIds.length; i++) {
      final ownId = collections[i]['Id']?.toString();
      for (final id in childIds[i]) {
        if (id != ownId) nested.add(id);
      }
    }

    final pinned = <Map<String, dynamic>>[];
    for (final name in pinnedNames) {
      final wanted = name.trim().toLowerCase();
      if (wanted.isEmpty) continue;
      for (final collection in collections) {
        final id = collection['Id']?.toString();
        final title = collection['Name']?.toString().trim().toLowerCase();
        if (title == wanted &&
            !nested.contains(id) &&
            !pinned.any((p) => p['Id'] == collection['Id'])) {
          pinned.add(collection);
        }
      }
    }
    return CollectionLayout(nestedIds: nested, pinned: pinned);
  }
}
