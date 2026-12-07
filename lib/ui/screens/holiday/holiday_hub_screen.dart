import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../../auth/repositories/user_repository.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/services/background_service.dart';
import '../../../preference/user_preferences.dart';
import '../../../util/platform_detection.dart';
import '../../navigation/destinations.dart';
import '../../widgets/focus/focusable_toolbar_button.dart';
import '../../widgets/focus/request_initial_focus.dart';
import '../../widgets/fullscreen_backdrop_switcher.dart';
import 'holiday_hub_data.dart';
import 'holiday_rows.dart';

/// Fields the hub's cards and backdrops read.
const holidayItemFields =
    'Type,UserData,Overview,ProductionYear,SeriesName,SeriesId,'
    'ParentIndexNumber,IndexNumber,ImageTags,BackdropImageTags,'
    'ParentBackdropItemId,ParentBackdropImageTags,SeriesPrimaryImageTag,'
    'ParentLogoItemId,ParentLogoImageTag,PrimaryImageAspectRatio';

/// Opens the holiday hub for a seasonal library and the usual grid for every
/// other one. The library's name is looked up once per session.
class HolidayHubGate extends StatefulWidget {
  final String libraryId;
  final String? serverId;
  final Widget fallback;

  const HolidayHubGate({
    super.key,
    required this.libraryId,
    required this.fallback,
    this.serverId,
  });

  static final _names = <String, String>{};

  @override
  State<HolidayHubGate> createState() => _HolidayHubGateState();
}

class _HolidayHubGateState extends State<HolidayHubGate> {
  String? _name;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _name = HolidayHubGate._names[widget.libraryId];
    if (_name == null) unawaited(_lookUp());
  }

  Future<void> _lookUp() async {
    try {
      final client = GetIt.instance<MediaServerClient>();
      final data = await client.itemsApi.getItem(widget.libraryId, fields: '');
      final name = data['Name'] as String? ?? '';
      HolidayHubGate._names[widget.libraryId] = name;
      if (mounted) setState(() => _name = name);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _name;
    if (_failed) return widget.fallback;
    if (name == null) {
      return Scaffold(backgroundColor: AppColorScheme.background);
    }
    if (!isHolidayLibraryName(name)) return widget.fallback;
    return HolidayHubScreen(
      libraryId: widget.libraryId,
      libraryName: name,
      serverId: widget.serverId,
    );
  }
}

sealed class _HubRow {
  final String title;
  const _HubRow(this.title);
}

class _PosterRow extends _HubRow {
  final List<AggregatedItem> items;
  const _PosterRow(super.title, this.items);
}

class _ShowRow extends _HubRow {
  final String collectionId;
  final List<HolidayShow> shows;
  const _ShowRow(super.title, this.collectionId, this.shows);
}

class HolidayHubScreen extends StatefulWidget {
  final String libraryId;
  final String libraryName;
  final String? serverId;

  const HolidayHubScreen({
    super.key,
    required this.libraryId,
    required this.libraryName,
    this.serverId,
  });

  @override
  State<HolidayHubScreen> createState() => _HolidayHubScreenState();
}

class _HolidayHubScreenState extends State<HolidayHubScreen> {
  final _client = GetIt.instance<MediaServerClient>();
  final _prefs = GetIt.instance<UserPreferences>();
  final _firstCardFocus = FocusNode(debugLabel: 'holiday-hub-first');

  List<_HubRow> _rows = const [];
  bool _loading = true;
  String? _error;
  String? _backdropUrl;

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
    _firstCardFocus.dispose();
    super.dispose();
  }

  List<AggregatedItem> _wrap(Map<String, dynamic> response) =>
      ((response['Items'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(
            (raw) => AggregatedItem(
              id: raw['Id']?.toString() ?? '',
              serverId: _serverId,
              rawData: raw,
            ),
          )
          .where((item) => item.id.isNotEmpty)
          .toList();

  Future<List<AggregatedItem>> _children(
    String parentId, {
    bool recursive = false,
    List<String>? types,
    String sortBy = 'SortName',
    int? limit,
  }) async => _wrap(
    await _client.itemsApi.getItems(
      parentId: parentId,
      recursive: recursive,
      includeItemTypes: types,
      sortBy: sortBy,
      sortOrder: 'Ascending',
      limit: limit,
      fields: holidayItemFields,
      enableUserData: true,
    ),
  );

  Future<void> _load() async {
    try {
      final collectionsFuture = _client.itemsApi.getItems(
        includeItemTypes: const ['BoxSet'],
        recursive: true,
        sortBy: 'SortName',
        sortOrder: 'Ascending',
        fields: 'ImageTags',
      );
      final foldersFuture = _children(widget.libraryId);

      final collections =
          _wrap(await collectionsFuture)
              .where((c) => isHolidayCollectionName(c.name))
              .toList()
            ..sort(
              (a, b) => holidayRank(a.name).compareTo(holidayRank(b.name)),
            );
      final contents = await Future.wait(
        collections.map((c) => _children(c.id, sortBy: 'Random')),
      );

      final movieRows = <_HubRow>[];
      final showRows = <_HubRow>[];
      for (var i = 0; i < collections.length; i++) {
        final items = contents[i];
        if (items.isEmpty) continue;
        if (isEpisodeCollection(items)) {
          final shows = groupEpisodesBySeries(items);
          if (shows.isNotEmpty) {
            showRows.add(
              _ShowRow(collections[i].name, collections[i].id, shows),
            );
          }
        } else {
          movieRows.add(_PosterRow(collections[i].name, items));
        }
      }

      final names = collections.map((c) => c.name).toList();
      final folders = (await foldersFuture)
          .where((f) => f.isFolder && !folderCoveredByCollection(f.name, names))
          .toList();
      final folderContents = await Future.wait(
        folders.map(
          (f) => _children(
            f.id,
            recursive: true,
            types: const ['Movie', 'Series'],
            sortBy: 'Random',
            limit: 60,
          ),
        ),
      );
      final folderRows = <_HubRow>[
        for (var i = 0; i < folders.length; i++)
          if (folderContents[i].isNotEmpty)
            _PosterRow(folders[i].name, folderContents[i]),
      ];

      // Lead with the first movie row, then the show tiles, the way a
      // streaming hub opens on a shelf of films before the specials.
      final rows = <_HubRow>[
        ...movieRows.take(1),
        ...showRows,
        ...movieRows.skip(1),
        ...folderRows,
      ];
      if (rows.isEmpty) {
        final everything = await _children(
          widget.libraryId,
          recursive: true,
          types: const ['Movie', 'Series'],
          sortBy: 'Random',
          limit: 100,
        );
        if (everything.isNotEmpty) {
          rows.add(_PosterRow(widget.libraryName, everything));
        }
      }
      if (!mounted) return;
      setState(() {
        _rows = rows;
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

  void _showBackdropFor(AggregatedItem item) {
    final tags = item.backdropImageTags;
    if (tags.isEmpty) return;
    _setBackdrop(
      _client.imageApi.getBackdropImageUrl(
        item.id,
        maxWidth: 1920,
        tag: tags.first,
      ),
    );
  }

  void _showBackdropForShow(HolidayShow show) {
    if (show.backdropItemId == null) return;
    _setBackdrop(
      _client.imageApi.getBackdropImageUrl(
        show.backdropItemId!,
        maxWidth: 1920,
        tag: show.backdropTag,
      ),
    );
  }

  void _setBackdrop(String url) {
    if (url == _backdropUrl || !mounted) return;
    setState(() => _backdropUrl = url);
  }

  void _openGrid() => context.push(
    Destinations.library(
      widget.libraryId,
      serverId: widget.serverId,
      gridView: true,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final layout = HolidayLayout.of(context);
    final hideBackdrops = _prefs.get(UserPreferences.hideBackdropsInLibraries);
    final backdrop = !layout.compact && !hideBackdrops ? _backdropUrl : null;
    return RequestInitialFocus(
      // Named while loading too, so the remote waits for the first card
      // rather than landing on the home button.
      targetNode: _loading || _rows.isNotEmpty ? _firstCardFocus : null,
      child: Scaffold(
        backgroundColor: AppColorScheme.background,
        body: Stack(
          children: [
            if (backdrop != null)
              Positioned.fill(
                child: FullscreenBackdropSwitcher(
                  imageUrl: backdrop,
                  duration: BackgroundService.transitionDuration,
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColorScheme.background.withAlpha(
                        backdrop == null ? 230 : 120,
                      ),
                      AppColorScheme.background.withAlpha(235),
                      AppColorScheme.background,
                    ],
                    stops: const [0, 0.45, 1],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(layout),
                  Expanded(child: _body(layout)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(HolidayLayout layout) {
    final muted = AppColorScheme.onSurface.withValues(alpha: 0.7);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        layout.sidePadding,
        12,
        layout.sidePadding,
        4,
      ),
      child: Row(
        children: [
          FocusableToolbarButton(
            icon: PlatformDetection.isTV ? Icons.home : Icons.arrow_back,
            tooltip: PlatformDetection.isTV ? 'Home' : 'Back',
            onTap: () => PlatformDetection.isTV
                ? context.go(Destinations.home)
                : (PlatformDetection.isWeb
                      ? context.popOrHome()
                      : context.pop()),
          ),
          const SizedBox(width: 16),
          Icon(
            Icons.ac_unit,
            color: const Color(0xFFE53935),
            size: layout.compact ? 22 : 30,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              widget.libraryName,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColorScheme.onSurface,
                fontSize: layout.compact ? 24 : 36,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ),
          FocusableToolbarButton(
            icon: Icons.grid_view_rounded,
            tooltip: 'Browse all',
            onTap: _openGrid,
          ),
          if (!layout.compact) ...[
            const SizedBox(width: 8),
            Text('Browse all', style: TextStyle(color: muted, fontSize: 16)),
          ],
        ],
      ),
    );
  }

  Widget _body(HolidayLayout layout) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || _rows.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error == null
                  ? 'Nothing seasonal here yet.'
                  : "Couldn't load the holiday page.",
              style: TextStyle(
                color: AppColorScheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 12),
            TextButton(onPressed: _openGrid, child: const Text('Browse all')),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 48),
      itemCount: _rows.length,
      itemBuilder: (context, rowIndex) {
        final row = _rows[rowIndex];
        final first = rowIndex == 0;
        return switch (row) {
          _PosterRow(:final items) => HolidayRow(
            title: row.title,
            itemCount: items.length,
            cardWidth: layout.posterWidth,
            cardAspectRatio: 2 / 3,
            itemBuilder: (context, i) => HolidayPosterCard(
              item: items[i],
              imageApi: _client.imageApi,
              width: layout.posterWidth,
              focusNode: first && i == 0 ? _firstCardFocus : null,
              onFocus: () => _showBackdropFor(items[i]),
            ),
          ),
          _ShowRow(:final collectionId, :final shows) => HolidayRow(
            title: row.title,
            itemCount: shows.length,
            cardWidth: layout.showTileWidth,
            cardAspectRatio: 16 / 9,
            hasSubtitle: true,
            itemBuilder: (context, i) => HolidayShowTile(
              show: shows[i],
              collectionId: collectionId,
              collectionName: row.title,
              imageApi: _client.imageApi,
              index: i,
              width: layout.showTileWidth,
              serverId: widget.serverId,
              focusNode: first && i == 0 ? _firstCardFocus : null,
              onFocus: () => _showBackdropForShow(shows[i]),
            ),
          ),
        };
      },
    );
  }
}
