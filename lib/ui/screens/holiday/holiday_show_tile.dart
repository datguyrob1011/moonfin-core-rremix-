import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../../preference/preference_constants.dart';
import '../../../preference/user_preferences.dart';
import '../../navigation/destinations.dart';
import '../../widgets/media_card.dart';
import '../landing/landing_rows.dart';
import 'gift_wrap_frame.dart';
import 'holiday_hub_data.dart';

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
      focusColor: landingFocusColor(),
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
