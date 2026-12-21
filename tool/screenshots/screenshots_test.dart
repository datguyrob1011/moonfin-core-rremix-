// Renders the README and pull request screenshots from the app's real
// widgets, fed a made-up library (sample_library.json) and placeholder art
// drawn by make_art.py. No server, account or real artwork is involved.
//
//   python3 tool/screenshots/make_art.py build/screenshot_art
//   flutter test tool/screenshots/screenshots_test.dart
//
// The pictures land in docs/screenshots/. They show the TV layout at
// 1920x1080, rendered by Flutter's test engine rather than captured on a
// device, so small details such as text antialiasing can differ.

// Not under test/, so the analyzer doesn't know it's a test.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/auth/repositories/user_repository.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/data/repositories/item_mutation_repository.dart';
import 'package:moonfin/data/repositories/mdblist_repository.dart';
import 'package:moonfin/data/repositories/tmdb_repository.dart';
import 'package:moonfin/data/services/background_service.dart';
import 'package:moonfin/data/services/media_server_client_factory.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/browse/library_browse_screen.dart';
import 'package:moonfin/ui/screens/holiday/holiday_hub_screen.dart';
import 'package:moonfin/ui/screens/holiday/holiday_show_screen.dart';
import 'package:moonfin/ui/screens/landing/movies_home_data.dart';
import 'package:moonfin/ui/screens/landing/movies_home_screen.dart';
import 'package:moonfin/ui/theme/app_theme.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _art = Directory('build/screenshot_art').absolute.path;
final _out = Directory('docs/screenshots');
late Map<String, dynamic> _lib;

List<Map<String, dynamic>> _group(String key) =>
    (_lib[key] as List).cast<Map<String, dynamic>>();

Map<String, dynamic> _page(List<Map<String, dynamic>> items) => {
  'Items': items,
  'TotalRecordCount': items.length,
};

Map<String, dynamic> _movie(Map<String, dynamic> m, {double? percent}) => {
  'Id': m['id'],
  'Type': 'Movie',
  'Name': m['name'],
  'ProductionYear': m['year'],
  'OfficialRating': m['rating'],
  if (m['minutes'] != null) 'RunTimeTicks': (m['minutes'] as int) * 600000000,
  'Overview': m['overview'] ?? '',
  'Genres': m['genres'] ?? const [],
  'ImageTags': {
    'Primary': 'p',
    'Thumb': 't',
    if (m['logo'] == true) 'Logo': 'l',
  },
  'BackdropImageTags': ['b'],
  'UserData': {'Played': false, 'PlayedPercentage': ?percent},
};

Map<String, dynamic> _byId(String id) =>
    _movie(_group('movies').firstWhere((m) => m['id'] == id));

List<Map<String, dynamic>> _episodes() => [
  for (final show in _group('christmas_shows'))
    for (final ep in (show['episodes'] as List).cast<Map<String, dynamic>>())
      {
        'Id': ep['id'],
        'Type': 'Episode',
        'Name': ep['name'],
        'Overview': ep['overview'],
        'ProductionYear': ep['year'],
        'ParentIndexNumber': ep['season'],
        'IndexNumber': ep['number'],
        'SeriesId': show['id'],
        'SeriesName': show['name'],
        'SeriesPrimaryImageTag': 'p',
        'ParentLogoItemId': show['id'],
        'ParentLogoImageTag': 'l',
        'ParentBackdropItemId': show['id'],
        'ParentBackdropImageTags': ['b'],
        'ImageTags': {'Primary': 't'},
      },
];

Map<String, dynamic> _show(Map<String, dynamic> m) => {
  'Id': m['id'],
  'Type': 'Series',
  'Name': m['name'],
  'ProductionYear': m['year'],
  'OfficialRating': m['rating'],
  'Overview': m['overview'] ?? '',
  'Genres': m['genres'] ?? const [],
  'Studios': [
    for (final n in (m['networks'] as List).cast<String>()) {'Name': n},
  ],
  'ImageTags': {'Primary': 'p', if (m['logo'] == true) 'Logo': 'l'},
  'BackdropImageTags': ['b'],
  'UserData': {'Played': false},
};

Map<String, dynamic> _tvEpisode(String id, {double? percent}) {
  for (final show in _group('tv_shows')) {
    for (final ep in (show['episodes'] as List).cast<Map<String, dynamic>>()) {
      if (ep['id'] != id) continue;
      return {
        'Id': ep['id'],
        'Type': 'Episode',
        'Name': ep['name'],
        'ParentIndexNumber': ep['season'],
        'IndexNumber': ep['number'],
        'SeriesId': show['id'],
        'SeriesName': show['name'],
        'ImageTags': {'Primary': 't'},
        'UserData': {'Played': false, 'PlayedPercentage': ?percent},
      };
    }
  }
  throw StateError('no episode $id');
}

Map<String, dynamic> _showById(String id) =>
    _show(_group('tv_shows').firstWhere((m) => m['id'] == id));

class _Images extends Fake implements ImageApi {
  // Episode stills are only drawn as 16:9 "thumb" art, so an episode's
  // primary image falls back to it.
  String _file(String id, String kind) {
    final path = '$_art/${id}_$kind.${kind == 'logo' ? 'png' : 'jpg'}';
    if (kind == 'primary' && !File(path).existsSync()) {
      return '$_art/${id}_thumb.jpg';
    }
    return path;
  }

  @override
  String getPrimaryImageUrl(
    String itemId, {
    int? maxWidth,
    int? maxHeight,
    String? tag,
  }) => _file(itemId, 'primary');
  @override
  String getBackdropImageUrl(
    String itemId, {
    int? maxWidth,
    int? index,
    String? tag,
  }) => _file(itemId, 'backdrop');
  @override
  String getLogoImageUrl(String itemId, {int? maxWidth, String? tag}) =>
      _file(itemId, 'logo');
  @override
  String getThumbImageUrl(String itemId, {int? maxWidth, String? tag}) =>
      _file(itemId, 'thumb');
}

class _Items extends Fake implements ItemsApi {
  static const _names = {
    'holiday': 'Holiday',
    'movies': 'Movies',
    'cmov': 'Christmas Movies',
    'cep': 'Christmas Episodes',
    'collections': 'Collections',
    'shows': 'Shows',
  };

  @override
  Future<Map<String, dynamic>> getItem(
    String itemId, {
    String? mediaSourceId,
    String? fields,
  }) async => {
    'Id': itemId,
    'Name': _names[itemId] ?? itemId,
    if (itemId == 'collections') 'CollectionType': 'boxsets',
  };

  static Map<String, dynamic> _boxSet(Map<String, dynamic> c) => {
    'Id': c['id'],
    'Type': 'BoxSet',
    'Name': c['name'],
    'IsFolder': true,
    'ImageTags': {'Primary': 'p'},
    'BackdropImageTags': ['b'],
  };

  @override
  Future<Map<String, dynamic>> getItems({
    bool? serverWide,
    String? parentId,
    List<String>? ids,
    List<String>? includeItemTypes,
    List<String>? excludeItemTypes,
    String? sortBy,
    String? sortOrder,
    int? startIndex,
    int? limit,
    bool? recursive,
    String? searchTerm,
    String? fields,
    List<String>? personIds,
    List<String>? artistIds,
    List<String>? filters,
    List<String>? seriesStatus,
    String? nameStartsWith,
    String? nameLessThan,
    List<String>? genreIds,
    List<String>? genres,
    bool? isFavorite,
    bool? collapseBoxSetItems,
    bool? enableTotalRecordCount,
    String? enableImageTypes,
    int? imageTypeLimit,
    List<String>? tags,
    List<String>? studios,
    DateTime? minPremiereDate,
    String? maxOfficialRating,
    bool? hasParentalRating,
    String? anyProviderIdEquals,
    List<String>? officialRatings,
    List<int>? years,
    List<String>? videoTypes,
    List<String>? audioLanguages,
    List<String>? subtitleLanguages,
    bool? hasSubtitles,
    bool? hasTrailer,
    bool? hasSpecialFeature,
    bool? hasThemeSong,
    bool? hasThemeVideo,
    bool? isHd,
    bool? is4K,
    bool? is3D,
    bool? enableUserData,
    String? mediaTypes,
    bool? isPlayed,
  }) async {
    // The Collections library: every collection, nested ones included, as
    // the server lists them, and each collection's own sub-collections.
    final collections = _group('collections');
    if (parentId == 'collections') {
      final sorted = [...collections]
        ..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
      final start = startIndex ?? 0;
      return {
        'Items': sorted
            .skip(start)
            .take(limit ?? sorted.length)
            .map(_boxSet)
            .toList(),
        'TotalRecordCount': sorted.length,
      };
    }
    final parent = collections.where((c) => c['id'] == parentId).firstOrNull;
    if (parent != null) {
      final children = (parent['children'] as List).cast<String>();
      return _page([
        for (final c in collections)
          if (children.contains(c['id'])) _boxSet(c),
      ]);
    }
    if (includeItemTypes?.contains('BoxSet') ?? false) {
      return _page([
        {'Id': 'cmov', 'Type': 'BoxSet', 'Name': 'Christmas Movies'},
        {'Id': 'cep', 'Type': 'BoxSet', 'Name': 'Christmas Episodes'},
      ]);
    }
    if (parentId == 'cmov') {
      return _page([for (final m in _group('christmas_movies')) _movie(m)]);
    }
    if (parentId == 'cep') return _page(_episodes());
    if (parentId == 'holiday' && recursive != true) {
      return _page([
        {'Id': 'fx', 'Type': 'Folder', 'Name': 'Christmas', 'IsFolder': true},
        {'Id': 'fh', 'Type': 'Folder', 'Name': 'Horror', 'IsFolder': true},
      ]);
    }
    if (parentId == 'fh') {
      return _page([for (final m in _group('horror')) _movie(m)]);
    }
    if (parentId == 'fx') {
      return _page([for (final m in _group('christmas_movies')) _movie(m)]);
    }
    if (includeItemTypes?.contains('Episode') ?? false) {
      final source = _lib['tv_because_you_watched']['source'] as String;
      final show = _group('tv_shows').firstWhere((m) => m['id'] == source);
      return _page([
        _tvEpisode((show['episodes'] as List).first['id'] as String),
      ]);
    }
    if (includeItemTypes?.contains('Series') ?? false) {
      final shows = _group('tv_shows');
      if (genres != null) {
        final picked = shows
            .where((m) => (m['genres'] as List).contains(genres.first))
            .map(_show);
        final rest = shows
            .where((m) => !(m['genres'] as List).contains(genres.first))
            .map(_show);
        return {
          'Items': [...picked, ...rest].take(limit ?? 24).toList(),
          'TotalRecordCount': 12,
        };
      }
      // New Episodes reads newest first, the banner takes the first logo.
      final ordered = sortBy == 'DateLastContentAdded'
          ? shows.reversed.toList()
          : shows;
      return _page([for (final m in ordered) _show(m)]);
    }
    final movies = _group('movies');
    if (genres != null) {
      final picked = movies
          .where((m) => (m['genres'] as List).contains(genres.first))
          .map(_movie)
          .toList();
      // Pad each genre so the row reads as a full shelf.
      final rest = movies
          .where((m) => !(m['genres'] as List).contains(genres.first))
          .map(_movie);
      return {
        'Items': [...picked, ...rest].take(limit ?? 24).toList(),
        'TotalRecordCount': 12,
      };
    }
    if (filters?.contains('IsPlayed') ?? false) {
      return _page([_byId(_lib['because_you_watched']['source'] as String)]);
    }
    // The banner picks the first one with a logo, so put Harbor Lights first.
    return _page([for (final m in movies) _movie(m)]);
  }

  @override
  Future<Map<String, dynamic>> getResumeItems({
    String? parentId,
    List<String>? includeItemTypes,
    String? mediaTypes,
    int? startIndex,
    int? limit,
    String? fields,
    String? enableImageTypes,
    int? imageTypeLimit,
  }) async => (includeItemTypes?.contains('Episode') ?? false)
      ? _page([
          for (final r in _group('tv_continue_watching'))
            _tvEpisode(
              r['id'] as String,
              percent: (r['percent'] as num).toDouble(),
            ),
        ])
      : _page([
          for (final r in _group('continue_watching'))
            _movie(
              _group('movies').firstWhere((m) => m['id'] == r['id']),
              percent: (r['percent'] as num).toDouble(),
            ),
        ]);

  @override
  Future<Map<String, dynamic>> getLatestItems({
    String? parentId,
    List<String>? includeItemTypes,
    int? limit,
    String? fields,
    String? enableImageTypes,
    int? imageTypeLimit,
  }) async => _page([
    for (final id in (_lib['recently_added'] as List).cast<String>()) _byId(id),
  ]);

  @override
  Future<Map<String, dynamic>> getNextUp({
    String? seriesId,
    String? parentId,
    int? startIndex,
    int? limit,
    String? fields,
    bool? enableResumable,
    DateTime? nextUpDateCutoff,
    String? enableImageTypes,
    int? imageTypeLimit,
  }) async => _page([
    for (final id in (_lib['tv_next_up'] as List).cast<String>())
      _tvEpisode(id),
  ]);

  @override
  Future<Map<String, dynamic>> getSimilarItems(
    String itemId, {
    int? limit,
    String? bypass,
  }) async => itemId.startsWith('tv')
      ? _page([
          for (final id
              in (_lib['tv_because_you_watched']['similar'] as List)
                  .cast<String>())
            _showById(id),
        ])
      : _page([
          for (final id
              in (_lib['because_you_watched']['similar'] as List)
                  .cast<String>())
            _byId(id),
        ]);

  @override
  Future<Map<String, dynamic>> getGenres({
    String? parentId,
    String? userId,
    String? sortBy,
    String? sortOrder,
    int? startIndex,
    int? limit,
    bool? recursive,
    String? fields,
    List<String>? includeItemTypes,
  }) async => _page([
    for (final g
        in (includeItemTypes?.contains('Series') ?? false)
            ? const ['Comedy', 'Drama', 'Mystery']
            : const ['Comedy', 'Drama', 'Action'])
      {'Id': g, 'Name': g},
  ]);
}

class _Client extends Fake implements MediaServerClient {
  final _items = _Items();
  final _images = _Images();
  @override
  ItemsApi get itemsApi => _items;
  @override
  ImageApi get imageApi => _images;
  @override
  String? get userId => 'sample';
  @override
  String get baseUrl => 'https://example.invalid';
  @override
  ServerType get serverType => ServerType.jellyfin;
}

class _ClientFactory extends Fake implements MediaServerClientFactory {
  _ClientFactory(this.client);
  final MediaServerClient client;
  @override
  MediaServerClient clientForServerOrActive(String? serverId) => client;
  @override
  MediaServerClient? getClientIfExists(String serverId) => client;
  @override
  String serverIdOf(MediaServerClient client) => 'sample';
}

class _Mutations extends Fake implements ItemMutationRepository {}

class _Background extends Fake implements BackgroundService {
  @override
  Stream<String?> get backgroundStream => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> paths) async {
    final loader = FontLoader(name);
    for (final p in paths) {
      final bytes = File(p).readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await family('Roboto', [
    'assets/fonts/Roboto-Regular.ttf',
    'assets/fonts/Roboto-Medium.ttf',
    'assets/fonts/Roboto-Bold.ttf',
  ]);
  final flutterRoot =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  await family('MaterialIcons', [
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    _lib = jsonDecode(
      File('tool/screenshots/sample_library.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    if (!File('$_art/mv1_backdrop.jpg').existsSync()) {
      fail(
        'Run python3 tool/screenshots/make_art.py build/screenshot_art first',
      );
    }
    await _loadFonts();
    _out.createSync(recursive: true);
  });

  setUp(() async {
    PlatformDetection.setTvMode(true);
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final prefs = UserPreferences(store);
    GetIt.instance
      ..registerSingleton<UserPreferences>(prefs)
      ..registerSingleton<UserRepository>(UserRepository())
      ..registerSingleton<MediaServerClient>(_Client());
    final client = GetIt.instance<MediaServerClient>();
    GetIt.instance
      ..registerSingleton<MediaServerClientFactory>(_ClientFactory(client))
      ..registerSingleton<BackgroundService>(_Background())
      ..registerSingleton<ItemMutationRepository>(_Mutations())
      ..registerSingleton<MdbListRepository>(
        MdbListRepository(client, TmdbRepository(client)),
      );
  });

  tearDown(() {
    PlatformDetection.setTvMode(false);
    return GetIt.instance.reset();
  });

  final boundary = GlobalKey();

  // Decoding runs on real time, but each image only finishes on a frame,
  // so alternate a little real waiting with a pumped frame until every
  // image on screen has painted.
  Future<void> settleImages(WidgetTester tester) async {
    for (var round = 0; round < 40; round++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    // Let cross-fades and focus animations finish.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> render(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.buildTheme(ThemeRegistry.active),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: screen,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await settleImages(tester);
  }

  Future<void> save(WidgetTester tester, String name) async {
    await tester.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('${_out.path}/$name.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  testWidgets('holiday hub', (tester) async {
    await render(
      tester,
      const HolidayHubScreen(libraryId: 'holiday', libraryName: 'Holiday'),
    );
    await save(tester, 'holiday-hub');
  });

  testWidgets('holiday show page', (tester) async {
    await render(
      tester,
      const HolidayShowScreen(collectionId: 'cep', seriesId: 'sh1'),
    );
    await save(tester, 'holiday-show');
  });

  testWidgets('movies home', (tester) async {
    await render(
      tester,
      const MoviesHomeScreen(libraryId: 'movies', libraryName: 'Movies'),
    );
    await save(tester, 'movies-home');
    // Walk the remote down from Play into the rows, like on the TV.
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 400));
    }
    await settleImages(tester);
    await save(tester, 'movies-home-rows');
  });

  testWidgets('shows home', (tester) async {
    await render(
      tester,
      const MoviesHomeScreen(
        libraryId: 'shows',
        libraryName: 'Shows',
        kind: LandingKind.shows,
      ),
    );
    await save(tester, 'shows-home');
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 400));
    }
    await settleImages(tester);
    await save(tester, 'shows-home-rows');
  });

  testWidgets('shows genres and networks', (tester) async {
    await render(
      tester,
      const MoviesHomeScreen(
        libraryId: 'shows',
        libraryName: 'Shows',
        kind: LandingKind.shows,
      ),
    );
    await tester.tap(find.text('Genres'));
    await settleImages(tester);
    await save(tester, 'shows-genres');
    await tester.tap(find.text('Networks'));
    await settleImages(tester);
    await save(tester, 'shows-networks');
  });

  testWidgets('collections', (tester) async {
    await render(tester, const LibraryBrowseScreen(libraryId: 'collections'));
    await save(tester, 'collections-top-level');
  });

  testWidgets('collection menu', (tester) async {
    await render(tester, const LibraryBrowseScreen(libraryId: 'collections'));
    await tester.longPress(find.text('Copper Canyon Trilogy').first);
    await tester.pump();
    await settleImages(tester);
    await save(tester, 'collection-menu');
  });
}
