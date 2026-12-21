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
import '../../widgets/focus/focusable_button.dart';
import '../../widgets/focus/focusable_toolbar_button.dart';
import '../../widgets/focus/request_initial_focus.dart';
import 'landing_rows.dart';
import 'movies_home_data.dart';

const _fields =
    'Type,UserData,Overview,ProductionYear,OfficialRating,RunTimeTicks,'
    'Genres,ImageTags,BackdropImageTags,PrimaryImageAspectRatio';

sealed class _Row {
  final String title;
  final List<AggregatedItem> items;
  const _Row(this.title, this.items);
}

class _WideRow extends _Row {
  const _WideRow(super.title, super.items);
}

class _PosterRow extends _Row {
  const _PosterRow(super.title, super.items);
}

/// Fork: a movie or TV library's front page, in the style of a streaming
/// app. A banner for one unwatched title with Play and More info, then rows,
/// with the full grid under Browse all.
///
/// Movies: Continue Watching, Recently Added, a "Because you watched" row for
/// each of the last couple of movies watched, and the biggest genres.
///
/// Shows ([LandingKind.shows]): three views picked at the top. Home has a
/// shorter banner, then Continue Watching, Next Up, New Episodes and
/// "Because you watched" for the last couple of shows. Genres has a row for
/// each of the biggest genres and Networks one for each network with the
/// most shows.
class MoviesHomeScreen extends StatefulWidget {
  final String libraryId;
  final String libraryName;
  final String? serverId;
  final LandingKind kind;

  const MoviesHomeScreen({
    super.key,
    required this.libraryId,
    required this.libraryName,
    this.serverId,
    this.kind = LandingKind.movies,
  });

  @override
  State<MoviesHomeScreen> createState() => _MoviesHomeScreenState();
}

/// The views a Shows home switches between.
enum _ShowsView { home, genres, networks }

class _MoviesHomeScreenState extends State<MoviesHomeScreen> {
  final _client = GetIt.instance<MediaServerClient>();
  final _prefs = GetIt.instance<UserPreferences>();
  final _playFocus = FocusNode(debugLabel: 'movies-home-play');
  final _firstCardFocus = FocusNode(debugLabel: 'movies-home-first');

  AggregatedItem? _hero;
  List<_Row> _rows = const [];
  List<_Row> _genreView = const [];
  List<_Row> _networkView = const [];
  _ShowsView _view = _ShowsView.home;

  /// What the list shows now: the Home rows, or a Shows view's rows.
  List<_Row> get _visibleRows => switch (_view) {
    _ShowsView.home => _rows,
    _ShowsView.genres => _genreView,
    _ShowsView.networks => _networkView,
  };
  bool _loading = true;
  String? _error;

  bool get _shows => widget.kind == LandingKind.shows;
  String get _itemType => widget.kind.itemType;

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
    _playFocus.dispose();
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

  Future<List<AggregatedItem>> _movies({
    List<String>? filters,
    List<String>? genres,
    String sortBy = 'Random',
    String sortOrder = 'Ascending',
    int limit = 30,
  }) async => _wrap(
    await _client.itemsApi.getItems(
      parentId: widget.libraryId,
      recursive: true,
      includeItemTypes: [_itemType],
      filters: filters,
      genres: genres,
      sortBy: sortBy,
      sortOrder: sortOrder,
      limit: limit,
      fields: _fields,
      enableUserData: true,
    ),
  );

  /// One failing row shouldn't take the page down with it.
  Future<T> _orEmpty<T>(Future<T> future, T empty) =>
      future.catchError((Object _) => empty);

  Future<List<_Row>> _becauseYouWatched() async {
    if (_shows) return _becauseYouWatchedShows();
    final recent = await _movies(
      filters: const ['IsPlayed'],
      sortBy: 'DatePlayed',
      sortOrder: 'Descending',
      limit: 2,
    );
    final rows = await Future.wait(
      recent.map((watched) async {
        final similar = _wrap(
          await _client.itemsApi.getSimilarItems(watched.id, limit: 24),
        );
        final items = becauseYouWatchedRow(watched, similar);
        return items.isEmpty
            ? null
            : _PosterRow('Because you watched ${watched.name}', items);
      }),
    );
    return rows.whereType<_Row>().toList();
  }

  /// Shows have no played date of their own, so the last episodes watched
  /// say which shows to build on.
  Future<List<_Row>> _becauseYouWatchedShows() async {
    final played = _wrap(
      await _client.itemsApi.getItems(
        parentId: widget.libraryId,
        recursive: true,
        includeItemTypes: const ['Episode'],
        filters: const ['IsPlayed'],
        sortBy: 'DatePlayed',
        sortOrder: 'Descending',
        limit: 30,
        fields: 'SeriesId,SeriesName',
        enableUserData: true,
      ),
    );
    final rows = await Future.wait(
      recentlyWatchedSeries(played).map((series) async {
        final watched = AggregatedItem(
          id: series.id,
          serverId: _serverId,
          rawData: {'Id': series.id, 'Name': series.name, 'Type': 'Series'},
        );
        final similar = _wrap(
          await _client.itemsApi.getSimilarItems(series.id, limit: 24),
        );
        final items = becauseYouWatchedRow(watched, similar, type: 'Series');
        return items.isEmpty
            ? null
            : _PosterRow('Because you watched ${series.name}', items);
      }),
    );
    return rows.whereType<_Row>().toList();
  }

  /// One fetch of every show with its networks, counted here, rather than a
  /// query per network.
  Future<List<_Row>> _networkRows() async {
    final shows = _wrap(
      await _client.itemsApi.getItems(
        parentId: widget.libraryId,
        recursive: true,
        includeItemTypes: const ['Series'],
        sortBy: 'Random',
        limit: 2000,
        fields: '$_fields,Studios',
        enableUserData: true,
      ),
    );
    return [
      for (final network in topNetworks(shows, max: 12, minCount: 4))
        _PosterRow(network.name, network.items),
    ];
  }

  Future<List<_Row>> _genreRows() async {
    final response = await _client.itemsApi.getGenres(
      parentId: widget.libraryId,
      userId: _client.userId,
      includeItemTypes: [_itemType],
      recursive: true,
      sortBy: 'SortName',
      sortOrder: 'Ascending',
    );
    final names = ((response['Items'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((g) => g['Name'] as String? ?? '')
        .where((n) => n.isNotEmpty)
        .take(_shows ? 40 : 16)
        .toList();
    final samples = await Future.wait(
      names.map((name) async {
        final result = await _client.itemsApi.getItems(
          parentId: widget.libraryId,
          recursive: true,
          includeItemTypes: [_itemType],
          genres: [name],
          sortBy: 'Random',
          limit: 24,
          fields: _fields,
          enableUserData: true,
          enableTotalRecordCount: true,
        );
        return (
          name: name,
          count: (result['TotalRecordCount'] as num?)?.toInt() ?? 0,
          items: _wrap(result),
        );
      }),
    );
    final byName = {for (final s in samples) s.name: s};
    return [
      for (final name in topGenres({
        for (final s in samples) s.name: s.count,
      }, max: _shows ? 12 : 5))
        _PosterRow(name, byName[name]!.items),
    ];
  }

  Future<void> _load() async {
    if (_shows) return _loadShows();
    try {
      final heroFuture = _orEmpty(
        _movies(filters: const ['IsUnplayed'], limit: 12),
        const <AggregatedItem>[],
      );
      final resumeFuture = _orEmpty(
        _client.itemsApi
            .getResumeItems(
              parentId: widget.libraryId,
              includeItemTypes: const ['Movie'],
              limit: 20,
              fields: _fields,
            )
            .then(_wrap),
        const <AggregatedItem>[],
      );
      final latestFuture = _orEmpty(
        _client.itemsApi
            .getLatestItems(
              parentId: widget.libraryId,
              includeItemTypes: const ['Movie'],
              limit: 24,
              fields: _fields,
            )
            .then(_wrap),
        const <AggregatedItem>[],
      );
      final becauseFuture = _orEmpty(_becauseYouWatched(), const <_Row>[]);
      final genresFuture = _orEmpty(_genreRows(), const <_Row>[]);

      final hero = pickHero(await heroFuture);
      final resume = await resumeFuture;
      final latest = await latestFuture;
      final rows = <_Row>[
        if (resume.isNotEmpty) _WideRow('Continue Watching', resume),
        if (latest.isNotEmpty) _PosterRow('Recently Added', latest),
        ...await becauseFuture,
        ...await genresFuture,
      ];
      if (!mounted) return;
      setState(() {
        _hero = hero;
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

  Future<void> _loadShows() async {
    try {
      final heroFuture = _orEmpty(
        _movies(filters: const ['IsUnplayed'], limit: 12),
        const <AggregatedItem>[],
      );
      final resumeFuture = _orEmpty(
        _client.itemsApi
            .getResumeItems(
              parentId: widget.libraryId,
              includeItemTypes: const ['Episode'],
              limit: 20,
              fields: _fields,
            )
            .then(_wrap),
        const <AggregatedItem>[],
      );
      final nextUpFuture = _orEmpty(
        _client.itemsApi
            .getNextUp(
              parentId: widget.libraryId,
              limit: 24,
              fields: _fields,
              enableResumable: false,
            )
            .then(_wrap),
        const <AggregatedItem>[],
      );
      final newEpisodesFuture = _orEmpty(
        _movies(
          sortBy: 'DateLastContentAdded',
          sortOrder: 'Descending',
          limit: 24,
        ),
        const <AggregatedItem>[],
      );
      final becauseFuture = _orEmpty(_becauseYouWatched(), const <_Row>[]);
      final genresFuture = _orEmpty(_genreRows(), const <_Row>[]);
      final networksFuture = _orEmpty(_networkRows(), const <_Row>[]);

      final hero = pickHero(await heroFuture);
      final resume = await resumeFuture;
      final nextUp = withoutRepeats(await nextUpFuture, resume);
      final newEpisodes = await newEpisodesFuture;
      final genres = await genresFuture;
      final networks = await networksFuture;
      final rows = <_Row>[
        if (resume.isNotEmpty) _WideRow('Continue Watching', resume),
        if (nextUp.isNotEmpty) _WideRow('Next Up', nextUp),
        if (newEpisodes.isNotEmpty) _PosterRow('New Episodes', newEpisodes),
        ...await becauseFuture,
      ];
      if (!mounted) return;
      setState(() {
        _hero = hero;
        _rows = rows;
        _genreView = genres;
        _networkView = networks;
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

  void _openGrid() => context.push(
    Destinations.library(
      widget.libraryId,
      serverId: widget.serverId,
      gridView: true,
    ),
  );

  void _goBack() => PlatformDetection.isTV
      ? context.go(Destinations.home)
      : (PlatformDetection.isWeb ? context.popOrHome() : context.pop());

  @override
  Widget build(BuildContext context) {
    final layout = LandingLayout.of(context);
    // Name the landing spot while loading too, or the generic first-focus
    // grab parks the remote on the home button before the page arrives.
    final focusTarget = _loading || _hero != null
        ? _playFocus
        : (_rows.isNotEmpty ? _firstCardFocus : null);
    return RequestInitialFocus(
      targetNode: focusTarget,
      child: Scaffold(
        backgroundColor: AppColorScheme.background,
        body: _loading
            ? Column(
                children: [
                  SafeArea(bottom: false, child: _header(layout)),
                  const Expanded(
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
              )
            : _content(layout),
      ),
    );
  }

  Widget _header(LandingLayout layout) => Padding(
    padding: EdgeInsets.fromLTRB(layout.sidePadding, 12, layout.sidePadding, 0),
    child: Row(
      children: [
        FocusableToolbarButton(
          icon: PlatformDetection.isTV ? Icons.home : Icons.arrow_back,
          tooltip: PlatformDetection.isTV ? 'Home' : 'Back',
          onTap: _goBack,
        ),
        const SizedBox(width: 16),
        Flexible(
          flex: 0,
          child: Text(
            widget.libraryName,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColorScheme.onSurface,
              fontSize: layout.compact ? 22 : 30,
              fontWeight: FontWeight.w800,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 8)],
            ),
          ),
        ),
        if (_shows) ...[
          SizedBox(width: layout.compact ? 12 : 32),
          for (final view in _ShowsView.values) ...[
            _viewButton(view, layout),
            const SizedBox(width: 8),
          ],
        ],
        const Spacer(),
        FocusableToolbarButton(
          icon: Icons.grid_view_rounded,
          tooltip: 'Browse all',
          onTap: _openGrid,
        ),
        if (!layout.compact) ...[
          const SizedBox(width: 8),
          Text(
            'Browse all',
            style: TextStyle(
              color: AppColorScheme.onSurface.withValues(alpha: 0.8),
              fontSize: 16,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 8)],
            ),
          ),
        ],
      ],
    ),
  );

  static String _viewLabel(_ShowsView view) => switch (view) {
    _ShowsView.home => 'Home',
    _ShowsView.genres => 'Genres',
    _ShowsView.networks => 'Networks',
  };

  /// A pill that switches the Shows home to [view]. The picked one is solid.
  Widget _viewButton(_ShowsView view, LandingLayout layout) {
    final picked = _view == view;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: picked ? 0.28 : 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: FocusableButton(
        onPressed: () {
          if (_view != view) setState(() => _view = view);
        },
        borderRadius: 20,
        padding: EdgeInsets.symmetric(
          horizontal: layout.compact ? 12 : 18,
          vertical: layout.compact ? 6 : 8,
        ),
        semanticLabel: _viewLabel(view),
        child: Text(
          _viewLabel(view),
          style: TextStyle(
            color: Colors.white.withValues(alpha: picked ? 1 : 0.75),
            fontSize: layout.compact ? 14 : 18,
            fontWeight: picked ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _content(LandingLayout layout) {
    if (_view != _ShowsView.home) return _viewContent(layout);
    if (_hero == null && _rows.isEmpty) {
      return Column(
        children: [
          SafeArea(bottom: false, child: _header(layout)),
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _error == null
                        ? (_shows
                              ? 'No shows to show here yet.'
                              : 'No movies to show here yet.')
                        : "Couldn't load this page.",
                    style: TextStyle(
                      color: AppColorScheme.onSurface.withValues(alpha: 0.8),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _openGrid,
                    child: const Text('Browse all'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 48),
      itemCount: _rows.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _heroSection(layout);
        return _rowWidget(
          _rows[index - 1],
          layout,
          first: index == 1 && _hero == null,
        );
      },
    );
  }

  Widget _rowWidget(_Row row, LandingLayout layout, {required bool first}) {
    return switch (row) {
      _WideRow(:final items) => LandingRow(
        title: row.title,
        itemCount: items.length,
        cardWidth: layout.episodeWidth,
        cardAspectRatio: 16 / 9,
        hasSubtitle: true,
        itemBuilder: (context, i) => LandingWideCard(
          item: items[i],
          imageApi: _client.imageApi,
          width: layout.episodeWidth,
          focusNode: first && i == 0 ? _firstCardFocus : null,
        ),
      ),
      _PosterRow(:final items) => LandingRow(
        title: row.title,
        itemCount: items.length,
        cardWidth: layout.posterWidth,
        cardAspectRatio: 2 / 3,
        itemBuilder: (context, i) => LandingPosterCard(
          item: items[i],
          imageApi: _client.imageApi,
          width: layout.posterWidth,
          focusNode: first && i == 0 ? _firstCardFocus : null,
        ),
      ),
    };
  }

  /// The Genres or Networks view: the bar and a row per genre or network,
  /// with no banner, so the rows start at the top.
  Widget _viewContent(LandingLayout layout) {
    final rows = _visibleRows;
    final header = SafeArea(bottom: false, child: _header(layout));
    if (rows.isEmpty) {
      return Column(
        children: [
          header,
          Expanded(
            child: Center(
              child: Text(
                _view == _ShowsView.genres
                    ? 'No genres with enough shows yet.'
                    : 'No networks with enough shows yet.',
                style: TextStyle(
                  color: AppColorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return ListView.builder(
      key: PageStorageKey(_view),
      padding: const EdgeInsets.only(bottom: 48),
      itemCount: rows.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: header,
          );
        }
        return _rowWidget(rows[index - 1], layout, first: false);
      },
    );
  }

  Widget _heroSection(LandingLayout layout) {
    final hero = _hero;
    final header = SafeArea(bottom: false, child: _header(layout));
    if (hero == null) return header;
    final size = MediaQuery.sizeOf(context);
    // Shows get a shorter banner so the first rows sit higher on the TV.
    final height = layout.compact
        ? size.width * (_shows ? 0.62 : 0.75)
        : size.height * (_shows ? 0.48 : 0.62);
    final hideBackdrops = _prefs.get(UserPreferences.hideBackdropsInLibraries);
    final backdropUrl = hideBackdrops
        ? null
        : _client.imageApi.getBackdropImageUrl(
            hero.id,
            maxWidth: 1920,
            tag: hero.backdropImageTags.first,
          );
    final logoTag = hero.logoImageTag;
    final logoUrl = logoTag == null
        ? null
        : _client.imageApi.getLogoImageUrl(
            hero.id,
            maxWidth: 800,
            tag: logoTag,
          );
    final titleText = Text(
      hero.name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: Colors.white,
        fontSize: layout.compact ? 26 : 44,
        fontWeight: FontWeight.w800,
        shadows: const [Shadow(color: Colors.black87, blurRadius: 12)],
      ),
    );
    final meta = heroMetaLine(hero);
    final overview = hero.overview ?? '';
    final bg = AppColorScheme.background;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (backdropUrl != null)
            BoundedNetworkImage(
              imageUrl: backdropUrl,
              alignment: Alignment.topCenter,
              maxWidth: 1920,
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  bg.withAlpha(235),
                  bg.withAlpha(90),
                  Colors.transparent,
                ],
                stops: const [0, 0.5, 0.8],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [bg, bg.withAlpha(0)],
                stops: const [0, 0.4],
              ),
            ),
          ),
          Positioned(top: 0, left: 0, right: 0, child: header),
          Positioned(
            left: layout.sidePadding,
            bottom: layout.compact ? 16 : 36,
            width: layout.compact ? size.width - 32 : size.width * 0.42,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (logoUrl != null)
                  SizedBox(
                    height: layout.compact ? 70 : (_shows ? 100 : 130),
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: BoundedNetworkImage(
                        imageUrl: logoUrl,
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomLeft,
                        maxWidth: 800,
                        errorBuilder: (_, _, _) => titleText,
                      ),
                    ),
                  )
                else
                  titleText,
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    meta,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: layout.compact ? 13 : 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (overview.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    overview,
                    maxLines: _shows ? 2 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: layout.compact ? 13 : 16,
                      height: 1.35,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    _heroButton(
                      icon: Icons.play_arrow_rounded,
                      label: 'Play',
                      focusNode: _playFocus,
                      onPressed: () => context.push(
                        Destinations.item(
                          hero.id,
                          serverId: hero.serverId,
                          autoPlay: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _heroButton(
                      icon: Icons.info_outline_rounded,
                      label: 'More info',
                      onPressed: () => context.push(
                        Destinations.item(hero.id, serverId: hero.serverId),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // FocusableButton paints its own solid focus fill and recolors whatever it
  // holds, so the resting background sits outside it. Painting it inside
  // turned a focused Play into a blank box: the fill and the label came out
  // the same color.
  Widget _heroButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    FocusNode? focusNode,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(8),
      ),
      child: FocusableButton(
        focusNode: focusNode,
        onPressed: onPressed,
        borderRadius: 8,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 26),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
