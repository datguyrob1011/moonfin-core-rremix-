import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart' hide ImageType;

/// Which collections the user pinned to the top of Collections (and onto
/// Home) and which ones they hid, as chosen in the app.
///
/// Plex keeps these as each collection's "visibility". Jellyfin has no such
/// setting, so the app keeps them in the user's own display preferences on the
/// server, where every device signed in as that user reads the same choice.
@immutable
class CollectionVisibility {
  /// Collections hidden from the top of Collections.
  final Set<String> hiddenIds;

  /// Pinned collections in pin order, or null when nothing was ever pinned
  /// or unpinned in the app, which leaves the pins to the by-name default.
  final List<String>? pinnedIds;

  const CollectionVisibility({this.hiddenIds = const {}, this.pinnedIds});

  static const empty = CollectionVisibility();

  static const hiddenKey = 'hiddenCollections';
  static const pinnedKey = 'pinnedCollections';

  factory CollectionVisibility.fromCustomPrefs(Map<String, String> prefs) {
    List<String> ids(String? raw) => (raw ?? '')
        .split(',')
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList();
    final pinned = prefs[pinnedKey];
    return CollectionVisibility(
      hiddenIds: ids(prefs[hiddenKey]).toSet(),
      pinnedIds: pinned == null ? null : ids(pinned),
    );
  }

  Map<String, String> toCustomPrefs() => {
    hiddenKey: hiddenIds.join(','),
    if (pinnedIds != null) pinnedKey: pinnedIds!.join(','),
  };

  bool isHidden(String id) => hiddenIds.contains(id);

  CollectionVisibility copyWith({
    Set<String>? hiddenIds,
    List<String>? pinnedIds,
  }) => CollectionVisibility(
    hiddenIds: hiddenIds ?? this.hiddenIds,
    pinnedIds: pinnedIds ?? this.pinnedIds,
  );
}

/// Reads and saves [CollectionVisibility], and tells listeners when the user
/// changes it so Collections and Home can show the change.
class CollectionVisibilityStore extends ChangeNotifier {
  CollectionVisibilityStore._();

  static final instance = CollectionVisibilityStore._();

  /// The display preferences entry the choices live in, under the app's own
  /// client name so other Jellyfin apps leave it alone.
  static const prefsId = 'moonfin-collections';
  static const _client = 'moonfin';
  static const _cacheFor = Duration(minutes: 5);

  final _cache = <String, (DateTime, CollectionVisibility)>{};

  static String _key(MediaServerClient client) =>
      '${client.baseUrl}|${client.userId}';

  /// Only Jellyfin and Emby keep per-user display preferences the app can
  /// write its own keys into.
  static bool supports(MediaServerClient client) =>
      client.serverType == ServerType.jellyfin ||
      client.serverType == ServerType.emby;

  /// The last choices read or saved for this server and user, if any.
  CollectionVisibility? cachedFor(MediaServerClient client) =>
      _cache[_key(client)]?.$2;

  /// The user's choices, read again after a few minutes so a change made on
  /// another device shows up. Fails soft to the last known choices.
  Future<CollectionVisibility> load(MediaServerClient client) async {
    if (!supports(client)) return CollectionVisibility.empty;
    final cached = _cache[_key(client)];
    if (cached != null && DateTime.now().difference(cached.$1) < _cacheFor) {
      return cached.$2;
    }
    try {
      final prefs = await client.displayPreferencesApi.getDisplayPreferences(
        prefsId,
        client: _client,
      );
      final visibility = CollectionVisibility.fromCustomPrefs(
        prefs.customPrefs,
      );
      _cache[_key(client)] = (DateTime.now(), visibility);
      return visibility;
    } catch (_) {
      return cached?.$2 ?? CollectionVisibility.empty;
    }
  }

  /// Hides [collectionId] from the top of Collections, or shows it again. A
  /// hidden collection is unpinned too.
  Future<void> setHidden(
    MediaServerClient client,
    String collectionId, {
    required bool hidden,
  }) async {
    final current = await load(client);
    final hiddenIds = {...current.hiddenIds};
    var pinned = current.pinnedIds;
    if (hidden) {
      hiddenIds.add(collectionId);
      if (pinned != null && pinned.contains(collectionId)) {
        pinned = [...pinned]..remove(collectionId);
      }
    } else {
      hiddenIds.remove(collectionId);
    }
    await _save(
      client,
      CollectionVisibility(hiddenIds: hiddenIds, pinnedIds: pinned),
    );
  }

  /// Pins [collectionId] after the collections already pinned, or unpins it.
  ///
  /// The first pin or unpin made in the app turns [defaultPinnedIds], the
  /// collections pinned by name so far, into a list the user owns.
  Future<void> setPinned(
    MediaServerClient client,
    String collectionId, {
    required bool pinned,
    List<String> defaultPinnedIds = const [],
  }) async {
    final current = await load(client);
    final ids = [...(current.pinnedIds ?? defaultPinnedIds)]
      ..remove(collectionId);
    if (pinned) ids.add(collectionId);
    final hiddenIds = pinned
        ? ({...current.hiddenIds}..remove(collectionId))
        : current.hiddenIds;
    await _save(
      client,
      CollectionVisibility(hiddenIds: hiddenIds, pinnedIds: ids),
    );
  }

  Future<void> _save(
    MediaServerClient client,
    CollectionVisibility visibility,
  ) async {
    final api = client.displayPreferencesApi;
    DisplayPreferences existing;
    try {
      existing = await api.getDisplayPreferences(prefsId, client: _client);
    } catch (_) {
      existing = const DisplayPreferences(id: prefsId);
    }
    await api.saveDisplayPreferences(
      prefsId,
      DisplayPreferences(
        id: existing.id.isEmpty ? prefsId : existing.id,
        sortBy: existing.sortBy,
        sortOrder: existing.sortOrder,
        viewType: existing.viewType,
        customPrefs: {...existing.customPrefs, ...visibility.toCustomPrefs()},
      ),
      client: _client,
    );
    _cache[_key(client)] = (DateTime.now(), visibility);
    notifyListeners();
  }

  /// Forgets what was read, so the next look asks the server again.
  void clearCache() => _cache.clear();
}
