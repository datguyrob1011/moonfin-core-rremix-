import '../../../data/models/aggregated_item.dart';

/// Fork: choices behind the Movies home that don't need a server, kept apart
/// so they can be tested.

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

/// A "Because you watched" row: movies only, without the movie it's based on
/// or repeats, unwatched ones first.
List<AggregatedItem> becauseYouWatchedRow(
  AggregatedItem watched,
  List<AggregatedItem> similar,
) {
  final seen = <String>{watched.id};
  final movies = [
    for (final item in similar)
      if (item.type == 'Movie' && seen.add(item.id)) item,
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
