import '../../../data/models/aggregated_item.dart';

/// Fork feature: the holiday hub. A library whose name reads as seasonal
/// opens a page of rows instead of the plain grid: holiday movies, one
/// gift-wrapped tile per show for episode collections, and the rest of the
/// library's seasonal folders.

final _holidayLibraryPattern = RegExp(
  r'holiday|christmas|xmas|seasonal',
  caseSensitive: false,
);

final _holidayCollectionPattern = RegExp(
  r'christmas|holiday|xmas|halloween|thanksgiving|hanukkah|easter|valentine|new year',
  caseSensitive: false,
);

final _christmasPattern = RegExp(r'christmas|xmas', caseSensitive: false);

/// Whether a library with this name opens the holiday hub.
bool isHolidayLibraryName(String name) => _holidayLibraryPattern.hasMatch(name);

/// Whether a collection with this name belongs on the hub.
bool isHolidayCollectionName(String name) =>
    _holidayCollectionPattern.hasMatch(name);

/// Christmas rows lead, then other holidays, keeping the server's order
/// within each group.
int holidayRank(String name) => _christmasPattern.hasMatch(name) ? 0 : 1;

/// A collection counts as an episode collection when most of it is episodes,
/// so a stray special filed alongside doesn't change how it shows.
bool isEpisodeCollection(List<AggregatedItem> items) {
  if (items.isEmpty) return false;
  final episodes = items.where((i) => i.type == 'Episode').length;
  return episodes * 2 > items.length;
}

/// A library folder is left off the hub when a collection already covers it,
/// like a "Christmas" folder next to a "Christmas Movies" collection.
bool folderCoveredByCollection(String folderName, Iterable<String> names) {
  final folder = folderName.trim().toLowerCase();
  if (folder.isEmpty) return false;
  return names.any((n) => n.toLowerCase().contains(folder));
}

/// One show on the hub: its episodes from one collection, with the artwork
/// its tile and its page draw from.
class HolidayShow {
  final String seriesId;
  final String seriesName;
  final String? logoItemId;
  final String? logoTag;
  final String? backdropItemId;
  final String? backdropTag;
  final String? posterTag;
  final List<AggregatedItem> episodes;

  const HolidayShow({
    required this.seriesId,
    required this.seriesName,
    required this.episodes,
    this.logoItemId,
    this.logoTag,
    this.backdropItemId,
    this.backdropTag,
    this.posterTag,
  });
}

String _sortKey(String name) =>
    name.toLowerCase().replaceFirst(RegExp(r'^(the|a|an)\s+'), '');

int compareEpisodes(AggregatedItem a, AggregatedItem b) {
  final season = (a.parentIndexNumber ?? 0).compareTo(b.parentIndexNumber ?? 0);
  if (season != 0) return season;
  return (a.indexNumber ?? 0).compareTo(b.indexNumber ?? 0);
}

/// Groups a collection's episodes by show, shows by name and episodes in
/// airing order. Anything that isn't an episode of a known show is skipped.
List<HolidayShow> groupEpisodesBySeries(List<AggregatedItem> items) {
  final bySeries = <String, List<AggregatedItem>>{};
  for (final item in items) {
    final seriesId = item.seriesId;
    if (item.type != 'Episode' || seriesId == null || seriesId.isEmpty) {
      continue;
    }
    bySeries.putIfAbsent(seriesId, () => []).add(item);
  }
  final shows = bySeries.entries.map((entry) {
    final episodes = [...entry.value]..sort(compareEpisodes);
    final withLogo = episodes.firstWhere(
      (e) => (e.seriesLogoImageTag ?? '').isNotEmpty,
      orElse: () => episodes.first,
    );
    final withBackdrop = episodes.firstWhere(
      (e) => e.parentBackdropImageTags.isNotEmpty,
      orElse: () => episodes.first,
    );
    final logoTag = withLogo.seriesLogoImageTag;
    final backdropTags = withBackdrop.parentBackdropImageTags;
    final posterTag = episodes
        .map((e) => e.seriesPrimaryImageTag ?? '')
        .firstWhere((t) => t.isNotEmpty, orElse: () => '');
    return HolidayShow(
      seriesId: entry.key,
      seriesName: episodes
          .map((e) => e.seriesName ?? '')
          .firstWhere((n) => n.isNotEmpty, orElse: () => ''),
      logoItemId: (logoTag ?? '').isNotEmpty
          ? (withLogo.parentLogoItemId ?? entry.key)
          : null,
      logoTag: (logoTag ?? '').isNotEmpty ? logoTag : null,
      backdropItemId: backdropTags.isNotEmpty
          ? (withBackdrop.parentBackdropItemId ?? entry.key)
          : null,
      backdropTag: backdropTags.isNotEmpty ? backdropTags.first : null,
      posterTag: posterTag.isEmpty ? null : posterTag,
      episodes: episodes,
    );
  }).toList();
  shows.sort(
    (a, b) => _sortKey(a.seriesName).compareTo(_sortKey(b.seriesName)),
  );
  return shows;
}

/// "S4 E8" for an episode, or an empty string when the numbers are missing.
String episodeNumberLabel(AggregatedItem episode) {
  final season = episode.parentIndexNumber;
  final number = episode.indexNumber;
  if (season == null && number == null) return '';
  if (season == null) return 'E$number';
  if (number == null) return 'S$season';
  return 'S$season E$number';
}

/// The word a show tile and page use for its episodes, taken from the
/// collection's name: "Christmas" for a Christmas collection, else "Holiday".
String holidayWordFor(String collectionName) =>
    _christmasPattern.hasMatch(collectionName) ? 'Christmas' : 'Holiday';
