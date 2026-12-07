import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../../auth/repositories/user_repository.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../preference/user_preferences.dart';
import '../../../util/platform_detection.dart';
import '../../navigation/destinations.dart';
import '../../widgets/bounded_network_image.dart';
import '../../widgets/focus/focusable_toolbar_button.dart';
import '../../widgets/focus/request_initial_focus.dart';
import '../../widgets/media_card.dart';
import 'gift_wrap_frame.dart';
import 'holiday_hub_data.dart';
import 'holiday_hub_screen.dart' show holidayItemFields;
import '../landing/landing_rows.dart';

/// One show's holiday page: its backdrop and logo over a row of just the
/// episodes the collection holds for it. Each episode opens itself.
class HolidayShowScreen extends StatefulWidget {
  final String collectionId;
  final String seriesId;
  final String? serverId;

  const HolidayShowScreen({
    super.key,
    required this.collectionId,
    required this.seriesId,
    this.serverId,
  });

  @override
  State<HolidayShowScreen> createState() => _HolidayShowScreenState();
}

class _HolidayShowScreenState extends State<HolidayShowScreen> {
  final _client = GetIt.instance<MediaServerClient>();
  final _prefs = GetIt.instance<UserPreferences>();
  final _firstFocus = FocusNode(debugLabel: 'holiday-show-first');

  HolidayShow? _show;
  String _collectionName = '';
  AggregatedItem? _focused;
  bool _loading = true;
  String? _error;

  String get _serverId =>
      widget.serverId ??
      GetIt.instance<UserRepository>().currentUser?.serverId ??
      '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _firstFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final collectionFuture = _client.itemsApi.getItem(
        widget.collectionId,
        fields: '',
      );
      final response = await _client.itemsApi.getItems(
        parentId: widget.collectionId,
        fields: holidayItemFields,
        enableUserData: true,
      );
      final items = ((response['Items'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(
            (raw) => AggregatedItem(
              id: raw['Id']?.toString() ?? '',
              serverId: _serverId,
              rawData: raw,
            ),
          )
          .where((i) => i.seriesId == widget.seriesId)
          .toList();
      final shows = groupEpisodesBySeries(items);
      final collection = await collectionFuture;
      if (!mounted) return;
      setState(() {
        _show = shows.isEmpty ? null : shows.first;
        _collectionName = collection['Name'] as String? ?? '';
        _focused = _show?.episodes.first;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = LandingLayout.of(context);
    final show = _show;
    final hideBackdrops = _prefs.get(UserPreferences.hideBackdropsInLibraries);
    final backdropUrl = show?.backdropItemId == null || hideBackdrops
        ? null
        : _client.imageApi.getBackdropImageUrl(
            show!.backdropItemId!,
            maxWidth: 1920,
            tag: show.backdropTag,
          );
    return RequestInitialFocus(
      targetNode: _loading || show != null ? _firstFocus : null,
      child: Scaffold(
        backgroundColor: AppColorScheme.background,
        body: Stack(
          children: [
            if (backdropUrl != null)
              Positioned.fill(
                child: BoundedNetworkImage(
                  imageUrl: backdropUrl,
                  alignment: Alignment.topCenter,
                  maxWidth: 1920,
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColorScheme.background.withAlpha(110),
                      AppColorScheme.background.withAlpha(225),
                      AppColorScheme.background,
                    ],
                    stops: const [0, 0.5, 0.8],
                  ),
                ),
              ),
            ),
            SafeArea(child: _content(layout)),
          ],
        ),
      ),
    );
  }

  Widget _content(LandingLayout layout) {
    final back = Padding(
      padding: EdgeInsets.fromLTRB(
        layout.sidePadding,
        12,
        layout.sidePadding,
        0,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FocusableToolbarButton(
          icon: Icons.arrow_back,
          tooltip: 'Back',
          onTap: () =>
              PlatformDetection.isWeb ? context.popOrHome() : context.pop(),
        ),
      ),
    );
    if (_loading) {
      return Column(
        children: [
          back,
          const Expanded(child: Center(child: CircularProgressIndicator())),
        ],
      );
    }
    final show = _show;
    if (show == null) {
      return Column(
        children: [
          back,
          Expanded(
            child: Center(
              child: Text(
                _error == null
                    ? 'No episodes of this show are in the collection now.'
                    : "Couldn't load this show.",
                style: TextStyle(
                  color: AppColorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final logoUrl = show.logoItemId == null
        ? null
        : _client.imageApi.getLogoImageUrl(
            show.logoItemId!,
            maxWidth: 800,
            tag: show.logoTag,
          );
    final logoWidth = layout.compact ? 220.0 : 420.0;
    final focused = _focused;
    final overview = focused?.overview ?? '';
    return ListView(
      padding: const EdgeInsets.only(bottom: 48),
      children: [
        back,
        SizedBox(height: layout.compact ? 8 : 24),
        Center(
          child: SizedBox(
            width: logoWidth,
            height: logoWidth * 9 / 16 * 0.7,
            child: GiftWrapFrame(
              paper: GiftWrapPaper.forIndex(show.seriesName.length),
              logoUrl: logoUrl,
              name: show.seriesName,
            ),
          ),
        ),
        LandingRow(
          title:
              '${show.seriesName} ${holidayWordFor(_collectionName)} Episodes',
          itemCount: show.episodes.length,
          cardWidth: layout.episodeWidth,
          cardAspectRatio: 16 / 9,
          hasSubtitle: true,
          itemBuilder: (context, i) =>
              _episodeCard(show.episodes[i], i, layout),
        ),
        if (overview.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(
              layout.sidePadding,
              8,
              layout.sidePadding,
              0,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Text(
                overview,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColorScheme.onSurface.withValues(alpha: 0.8),
                  fontSize: layout.compact ? 13 : 17,
                  height: 1.35,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _episodeCard(AggregatedItem episode, int index, LandingLayout layout) {
    final tag = episode.primaryImageTag;
    final number = episodeNumberLabel(episode);
    final year = episode.productionYear;
    return MediaCard(
      posterBadgeItemId: episode.id,
      title: episode.name,
      subtitle: [
        if (number.isNotEmpty) number,
        if (year != null) '$year',
      ].join(' · '),
      imageUrl: tag == null
          ? null
          : _client.imageApi.getPrimaryImageUrl(
              episode.id,
              maxHeight: 400,
              tag: tag,
            ),
      width: layout.episodeWidth,
      aspectRatio: 16 / 9,
      itemType: 'Episode',
      focusColor: Color(_prefs.get(UserPreferences.focusColor).colorValue),
      cardFocusExpansion: _prefs.get(UserPreferences.cardFocusExpansion),
      isPlayed: episode.isPlayed,
      playedPercentage: episode.playedPercentage,
      watchedBehavior: _prefs.get(UserPreferences.watchedIndicatorBehavior),
      focusNode: index == 0 ? _firstFocus : null,
      onFocus: () {
        if (_focused?.id != episode.id) setState(() => _focused = episode);
      },
      onTap: () => context.push(
        Destinations.item(episode.id, serverId: episode.serverId),
      ),
    );
  }
}
