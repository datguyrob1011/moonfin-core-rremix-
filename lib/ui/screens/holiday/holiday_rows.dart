import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../../data/models/aggregated_item.dart';
import '../../../preference/preference_constants.dart';
import '../../../preference/user_preferences.dart';
import '../../../util/platform_detection.dart';
import '../../navigation/destinations.dart';
import '../../widgets/media_card.dart';
import 'gift_wrap_frame.dart';
import 'holiday_hub_data.dart';

/// Layout shared by the hub and a show's page.
class HolidayLayout {
  final bool compact;

  const HolidayLayout(this.compact);

  factory HolidayLayout.of(BuildContext context) => HolidayLayout(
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
class HolidayRow extends StatelessWidget {
  final String title;
  final int itemCount;
  final double cardWidth;
  final double cardAspectRatio;
  final bool hasSubtitle;
  final IndexedWidgetBuilder itemBuilder;

  const HolidayRow({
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
    final layout = HolidayLayout.of(context);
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

Color? _focusColor() => Color(
  GetIt.instance<UserPreferences>().get(UserPreferences.focusColor).colorValue,
);

/// A movie or show poster on the hub. Opens the item.
class HolidayPosterCard extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;
  final double width;
  final FocusNode? focusNode;
  final VoidCallback? onFocus;

  const HolidayPosterCard({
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
      focusColor: _focusColor(),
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

/// A show wrapped as a present. Opens the show's holiday page.
class HolidayShowTile extends StatelessWidget {
  final HolidayShow show;
  final String collectionId;
  final String collectionName;
  final ImageApi imageApi;
  final int index;
  final double width;
  final String? serverId;
  final FocusNode? focusNode;
  final VoidCallback? onFocus;

  const HolidayShowTile({
    super.key,
    required this.show,
    required this.collectionId,
    required this.collectionName,
    required this.imageApi,
    required this.index,
    required this.width,
    this.serverId,
    this.focusNode,
    this.onFocus,
  });

  @override
  Widget build(BuildContext context) {
    final prefs = GetIt.instance<UserPreferences>();
    final count = show.episodes.length;
    final logoUrl = show.logoItemId == null
        ? null
        : imageApi.getLogoImageUrl(
            show.logoItemId!,
            maxWidth: 600,
            tag: show.logoTag,
          );
    return MediaCard(
      title: show.seriesName,
      subtitle:
          '$count ${holidayWordFor(collectionName)} '
          '${count == 1 ? 'episode' : 'episodes'}',
      width: width,
      aspectRatio: 16 / 9,
      itemType: 'Series',
      focusColor: _focusColor(),
      cardFocusExpansion: prefs.get(UserPreferences.cardFocusExpansion),
      watchedBehavior: WatchedIndicatorBehavior.never,
      focusNode: focusNode,
      onFocus: onFocus,
      imageOverlays: [
        Positioned.fill(
          child: GiftWrapFrame(
            paper: GiftWrapPaper.forIndex(index),
            logoUrl: logoUrl,
            name: show.seriesName,
          ),
        ),
      ],
      onTap: () => context.push(
        Destinations.holidayShowOf(
          collectionId,
          show.seriesId,
          serverId: serverId,
        ),
      ),
    );
  }
}
