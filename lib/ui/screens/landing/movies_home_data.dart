import '../../../data/models/aggregated_item.dart';

/// Fork: choices behind the Movies and Shows homes that don't need a server,
/// kept apart so they can be tested.

/// Which kind of library a home page is for.
enum LandingKind {
  movies,
  shows;

  /// The Jellyfin item type the page's posters are.
  String get itemType => this == shows ? 'Series' : 'Movie';
}

/// The genres with the most movies, biggest first, skipping any too small to
/// fill a row. Ties keep their original order.
List<String> topGenres(
  Map<String, int> counts, {
  int max = 5,
  int minCount = 6,
}) {
  final entries = counts.entries.where((e) => e.value >= minCount).toList();
  final order = {for (final (i, e) in counts.entries.indexed) e.key: i};
  entries.sort((a, b) {
    final byCount = b.value.compareTo(a.value);
    return byCount != 0 ? byCount : order[a.key]!.compareTo(order[b.key]!);
  });
  return entries.take(max).map((e) => e.key).toList();
}

/// The banner's movie: the first candidate with a backdrop, preferring one
/// that also has a logo to lay over it. Null when none has a backdrop.
AggregatedItem? pickHero(List<AggregatedItem> candidates) {
  final withBackdrop = candidates
      .where((c) => c.backdropImageTags.isNotEmpty)
      .toList();
  if (withBackdrop.isEmpty) return null;
  return withBackdrop.firstWhere(
    (c) => (c.logoImageTag ?? '').isNotEmpty,
    orElse: () => withBackdrop.first,
  );
}

/// A "Because you watched" row: items of [type] only (movies by default),
/// without the one it's based on or repeats, unwatched ones first.
List<AggregatedItem> becauseYouWatchedRow(
  AggregatedItem watched,
  List<AggregatedItem> similar, {
  String type = 'Movie',
}) {
  final seen = <String>{watched.id};
  final movies = [
    for (final item in similar)
      if (item.type == type && seen.add(item.id)) item,
  ];
  return [
    ...movies.where((m) => !m.isPlayed),
    ...movies.where((m) => m.isPlayed),
  ];
}

/// "2019 · PG-13 · 1h 52m" for the banner, leaving out what's missing.
String heroMetaLine(AggregatedItem item) {
  final parts = <String>[];
  final year = item.productionYear;
  if (year != null) parts.add('$year');
  final rating = item.rawData['OfficialRating'] as String?;
  if (rating != null && rating.isNotEmpty) parts.add(rating);
  final ticks = item.rawData['RunTimeTicks'];
  if (ticks is num && ticks > 0) {
    final minutes = (ticks / 600000000).round();
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    parts.add(hours > 0 ? '${hours}h ${rest}m' : '${rest}m');
  }
  return parts.join(' · ');
}

/// The series behind the last few episodes watched, newest first, one per
/// show, as (id, name) pairs.
List<({String id, String name})> recentlyWatchedSeries(
  List<AggregatedItem> playedEpisodes, {
  int max = 2,
}) {
  final seen = <String>{};
  final out = <({String id, String name})>[];
  for (final episode in playedEpisodes) {
    final id = episode.seriesId;
    final name = episode.seriesName?.trim() ?? '';
    if (id == null || id.isEmpty || name.isEmpty || !seen.add(id)) continue;
    out.add((id: id, name: name));
    if (out.length == max) break;
  }
  return out;
}

/// The networks (Jellyfin studios) with the most shows, biggest first, each
/// with its shows. Networks too small to fill a row are skipped, ties keep
/// the order they were first seen in.
List<({String name, List<AggregatedItem> items})> topNetworks(
  List<AggregatedItem> shows, {
  int max = 3,
  int minCount = 6,
  int rowLength = 24,
}) {
  final byName = <String, List<AggregatedItem>>{};
  for (final show in shows) {
    final studios = (show.rawData['Studios'] as List?) ?? const [];
    final names = <String>{
      for (final s in studios)
        if (s is Map && (s['Name'] as String?)?.trim().isNotEmpty == true)
          (s['Name'] as String).trim(),
    };
    for (final name in names) {
      (byName[name] ??= []).add(show);
    }
  }
  final counts = {for (final e in byName.entries) e.key: e.value.length};
  return [
    for (final name in topGenres(counts, max: max, minCount: minCount))
      (name: name, items: byName[name]!.take(rowLength).toList()),
  ];
}

/// Next Up without the episodes Continue Watching already shows.
List<AggregatedItem> withoutRepeats(
  List<AggregatedItem> items,
  List<AggregatedItem> shownAbove,
) {
  final ids = {for (final i in shownAbove) i.id};
  return [
    for (final i in items)
      if (!ids.contains(i.id)) i,
  ];
}

/// What a wide card says: an episode leads with its show and puts
/// "S1:E3 · Title" under it, anything else is its name and year.
({String title, String? subtitle}) wideCardText(AggregatedItem item) {
  if (item.type == 'Episode') {
    final series = item.seriesName?.trim() ?? '';
    final s = item.rawData['ParentIndexNumber'];
    final e = item.rawData['IndexNumber'];
    final code = (s is num && e is num) ? 'S${s.toInt()}:E${e.toInt()}' : null;
    final sub = [?code, if (item.name.isNotEmpty) item.name].join(' · ');
    if (series.isNotEmpty) {
      return (title: series, subtitle: sub.isEmpty ? null : sub);
    }
  }
  return (title: item.name, subtitle: item.productionYear?.toString());
}
