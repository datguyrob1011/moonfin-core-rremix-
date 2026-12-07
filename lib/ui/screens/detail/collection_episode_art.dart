import 'package:server_core/server_core.dart';

import '../../../data/models/aggregated_item.dart';

/// Fork tweak: an episode filed in a collection shows its show's poster, so a
/// collection like Christmas Episodes reads as a shelf of shows rather than a
/// row of screenshots. The card still opens the episode itself, since only
/// the picture changes.
///
/// True when [item] is a library episode whose show has a poster to borrow.
bool showsSeriesPoster(AggregatedItem item) {
  if (item.type != 'Episode') return false;
  if (item.serverId == 'seerr' || item.id.startsWith('tmdb:')) return false;
  final tag = item.seriesPrimaryImageTag;
  return item.seriesId != null && tag != null && tag.isNotEmpty;
}

/// The show's poster for an episode card in a collection, or null when
/// [item] isn't such an episode and the card keeps its own picture.
String? seriesPosterUrlFor(
  AggregatedItem item,
  ImageApi imageApi, {
  int? maxHeight,
  int? maxWidth,
}) {
  if (!showsSeriesPoster(item)) return null;
  return imageApi.getPrimaryImageUrl(
    item.seriesId!,
    maxHeight: maxHeight,
    maxWidth: maxWidth,
    tag: item.seriesPrimaryImageTag,
  );
}
