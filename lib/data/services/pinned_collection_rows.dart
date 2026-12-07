import 'package:server_core/server_core.dart' hide ImageType;

import '../../preference/home_section_config.dart';
import '../../preference/preference_constants.dart';
import 'collection_visibility.dart';

/// Home rows for the collections the user pinned, so a pinned collection is
/// one press from Home, the way Plex shows a collection marked for Home.
///
/// Each one is the same collection row the Home settings already offer, so a
/// collection the user turned on there keeps the place they gave it.
class PinnedCollectionRows {
  PinnedCollectionRows._();

  static const _timeout = Duration(seconds: 4);

  /// Rows that sit right under what is being watched.
  static const _watchingRows = {
    HomeSectionType.resume,
    HomeSectionType.resumeAudio,
    HomeSectionType.resumeBook,
    HomeSectionType.nextUp,
  };

  /// Rows that open Home, which the pinned rows follow when nothing is
  /// being watched.
  static const _openingRows = {
    HomeSectionType.mediaBar,
    HomeSectionType.libraryTilesSmall,
    HomeSectionType.libraryButtons,
  };

  /// One Home row per pinned collection, in pin order. Before anything is
  /// pinned in the app, [pinnedNames] pick the collections by name. Fails
  /// soft to no rows, and gives up after a few seconds so Home isn't held.
  static Future<List<HomeSectionConfig>> sectionsFor(
    MediaServerClient client, {
    required List<String> pinnedNames,
  }) async {
    try {
      if (!CollectionVisibilityStore.supports(client)) return const [];
      return await _sectionsFor(client, pinnedNames).timeout(_timeout);
    } catch (_) {
      return const [];
    }
  }

  static Future<List<HomeSectionConfig>> _sectionsFor(
    MediaServerClient client,
    List<String> pinnedNames,
  ) async {
    final visibility = await CollectionVisibilityStore.instance.load(client);
    final pinnedIds = visibility.pinnedIds;
    if (pinnedIds != null && pinnedIds.isEmpty) return const [];
    if (pinnedIds == null && pinnedNames.every((n) => n.trim().isEmpty)) {
      return const [];
    }

    final response = await client.itemsApi.getItems(
      ids: pinnedIds,
      includeItemTypes: const ['BoxSet'],
      recursive: true,
      sortBy: 'SortName',
      enableTotalRecordCount: false,
    );
    final collections = ((response['Items'] as List?) ?? const [])
        .whereType<Map>()
        .map((raw) => raw.cast<String, dynamic>())
        .where((raw) => (raw['Id']?.toString() ?? '').isNotEmpty)
        .toList();

    return [
      for (final c in pick(collections, pinnedIds, pinnedNames))
        if (!visibility.isHidden(c['Id'].toString()))
          HomeSectionConfig.pluginDynamic(
            serverId: client.baseUrl,
            pluginSection: 'collection',
            pluginAdditionalData: c['Id'].toString(),
            pluginDisplayText: c['Name']?.toString() ?? '',
          ),
    ];
  }

  /// The pinned collections out of [collections], in pin order.
  static List<Map<String, dynamic>> pick(
    List<Map<String, dynamic>> collections,
    List<String>? pinnedIds,
    List<String> pinnedNames,
  ) {
    if (pinnedIds != null) {
      final byId = {for (final c in collections) c['Id'].toString(): c};
      return [...pinnedIds.map((id) => byId[id]).nonNulls];
    }
    final picked = <Map<String, dynamic>>[];
    for (final name in pinnedNames) {
      final wanted = name.trim().toLowerCase();
      if (wanted.isEmpty) continue;
      final match = collections.where(
        (c) => c['Name']?.toString().trim().toLowerCase() == wanted,
      );
      if (match.isNotEmpty && !picked.contains(match.first)) {
        picked.add(match.first);
      }
    }
    return picked;
  }

  /// [configs] with [pinned] placed under the rows of what is being watched,
  /// or under the rows that open Home, or first. A collection already on Home
  /// stays where the user put it.
  static List<HomeSectionConfig> insert(
    List<HomeSectionConfig> configs,
    List<HomeSectionConfig> pinned,
  ) {
    final present = {for (final c in configs) c.stableId};
    final adding = [
      for (final p in pinned)
        if (present.add(p.stableId)) p,
    ];
    if (adding.isEmpty) return configs;

    int lastOf(Set<HomeSectionType> types) => configs.lastIndexWhere(
      (c) => c.isBuiltin && types.contains(c.type),
    );
    var at = lastOf(_watchingRows);
    if (at < 0) at = lastOf(_openingRows);
    return [...configs]..insertAll(at + 1, adding);
  }
}
