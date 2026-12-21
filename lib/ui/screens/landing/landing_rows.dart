import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../../data/models/aggregated_item.dart';
import '../../../preference/user_preferences.dart';
import '../../../util/platform_detection.dart';
import '../../navigation/destinations.dart';
import '../../widgets/media_card.dart';
import 'movies_home_data.dart';

/// Fork: layout shared by the landing pages (the holiday hub, a show's
/// holiday page and the Movies home).
class LandingLayout {
  final bool compact;

  const LandingLayout(this.compact);

  factory LandingLayout.of(BuildContext context) => LandingLayout(
    !PlatformDetection.isTV &&
        (PlatformDetection.useMobileUi ||
            MediaQuery.sizeOf(context).width < 600),
  );

  double get sidePadding => compact ? 16 : 60;
  double get posterWidth => compact ? 120 : 170;
  double get showTileWidth => compact ? 220 : 320;
  double get episodeWidth => compact ? 220 : 340;
  double get gap => compact ? 10 : 18;
}

/// A titled horizontal row of cards.
class LandingRow extends StatelessWidget {
  final String title;
  final int itemCount;
  final double cardWidth;
  final double cardAspectRatio;
  final bool hasSubtitle;
  final IndexedWidgetBuilder itemBuilder;

  const LandingRow({
    super.key,
    required this.title,
    required this.itemCount,
    required this.cardWidth,
    required this.cardAspectRatio,
    required this.itemBuilder,
    this.hasSubtitle = false,
  });

  @override
  Widget build(BuildContext context) {
    final layout = LandingLayout.of(context);
    final expansion = GetIt.instance<UserPreferences>().get(
      UserPreferences.cardFocusExpansion,
    );
    final imageHeight = cardWidth / cardAspectRatio;
    // A focused card grows upward from the bottom of its artwork, so the
    // whole of its growth, plus its ring, has to fit under the row's title.
    final headroom =
        MediaCard.focusHeadroom(imageHeight, expansion: expansion) +
        MediaCard.focusRingOutset;
    final cardHeight = MediaCard.layoutHeight(
      context,
      width: cardWidth,
      aspectRatio: cardAspectRatio,
      hasSubtitle: hasSubtitle,
    );
    final gap = expansion && !layout.compact
        ? MediaCard.focusGap(cardWidth, minimum: layout.gap)
        : layout.gap;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            layout.sidePadding,
            18,
            layout.sidePadding,
            0,
          ),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              color: AppColorScheme.onSurface,
              fontSize: layout.compact ? 15 : 20,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
        ),
        SizedBox(
          height: cardHeight + headroom + 12,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: EdgeInsets.fromLTRB(
              layout.sidePadding,
              headroom + 6,
              layout.sidePadding,
              0,
            ),
            itemCount: itemCount,
            separatorBuilder: (_, _) => SizedBox(width: gap),
            itemBuilder: itemBuilder,
          ),
        ),
      ],
    );
  }
}

Color landingFocusColor() => Color(
  GetIt.instance<UserPreferences>().get(UserPreferences.focusColor).colorValue,
);

/// A movie or show poster on a landing page. Opens the item.
class LandingPosterCard extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;
  final double width;
  final FocusNode? focusNode;
  final VoidCallback? onFocus;

  const LandingPosterCard({
    super.key,
    required this.item,
    required this.imageApi,
    required this.width,
    this.focusNode,
    this.onFocus,
  });

  @override
  Widget build(BuildContext context) {
    final prefs = GetIt.instance<UserPreferences>();
    final tag = item.primaryImageTag;
    return MediaCard(
      posterBadgeItemId: item.id,
      title: item.name,
      imageUrl: tag == null
          ? null
          : imageApi.getPrimaryImageUrl(item.id, maxHeight: 420, tag: tag),
      width: width,
      aspectRatio: 2 / 3,
      itemType: item.type,
      focusColor: landingFocusColor(),
      cardFocusExpansion: prefs.get(UserPreferences.cardFocusExpansion),
      isFavorite: item.isFavorite,
      isPlayed: item.isPlayed,
      playedPercentage: item.playedPercentage,
      watchedBehavior: prefs.get(UserPreferences.watchedIndicatorBehavior),
      focusNode: focusNode,
      onFocus: onFocus,
      onTap: () => context.push(
        Destinations.itemOrPhoto(
          item.id,
          serverId: item.serverId,
          type: item.type,
          channelId: item.channelId,
        ),
      ),
    );
  }
}

/// A wide card for Continue Watching and Next Up: the item's thumb, backdrop
/// or episode picture with its progress bar. Opens the item.
class LandingWideCard extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;
  final double width;
  final FocusNode? focusNode;
  final VoidCallback? onFocus;

  const LandingWideCard({
    super.key,
    required this.item,
    required this.imageApi,
    required this.width,
    this.focusNode,
    this.onFocus,
  });

  String? _imageUrl() {
    final thumb = item.thumbImageTag;
    if (thumb != null) {
      return imageApi.getThumbImageUrl(item.id, maxWidth: 640, tag: thumb);
    }
    final backdrops = item.backdropImageTags;
    if (backdrops.isNotEmpty) {
      return imageApi.getBackdropImageUrl(
        item.id,
        maxWidth: 640,
        tag: backdrops.first,
      );
    }
    final primary = item.primaryImageTag;
    if (primary != null) {
      return imageApi.getPrimaryImageUrl(item.id, maxWidth: 640, tag: primary);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final prefs = GetIt.instance<UserPreferences>();
    final text = wideCardText(item);
    return MediaCard(
      title: text.title,
      subtitle: text.subtitle,
      imageUrl: _imageUrl(),
      width: width,
      aspectRatio: 16 / 9,
      itemType: item.type,
      focusColor: landingFocusColor(),
      cardFocusExpansion: prefs.get(UserPreferences.cardFocusExpansion),
      playedPercentage: item.playedPercentage,
      watchedBehavior: prefs.get(UserPreferences.watchedIndicatorBehavior),
      focusNode: focusNode,
      onFocus: onFocus,
      onTap: () =>
          context.push(Destinations.item(item.id, serverId: item.serverId)),
    );
  }
}
