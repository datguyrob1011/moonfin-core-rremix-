import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/auth/repositories/user_repository.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/holiday/holiday_hub_screen.dart';
import 'package:moonfin/ui/screens/landing/movies_home_data.dart';
import 'package:moonfin/ui/screens/landing/movies_home_screen.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _page(List<Map<String, dynamic>> items) => {
  'Items': items,
  'TotalRecordCount': items.length,
};

Map<String, dynamic> _movie(String id, {bool backdrop = false}) => {
  'Id': id,
  'Type': 'Movie',
  'Name': 'Movie $id',
  'ProductionYear': 2001,
  'Overview': 'A story about $id.',
  if (backdrop) 'BackdropImageTags': ['bd'],
};

Map<String, dynamic> _episode(String id, String series) => {
  'Id': id,
  'Type': 'Episode',
  'Name': 'Episode $id',
  'SeriesId': series,
  'SeriesName': 'Show $series',
  'ParentIndexNumber': 1,
  'IndexNumber': id.hashCode % 20,
};

class _Images extends Fake implements ImageApi {
  @override
  String getPrimaryImageUrl(
    String itemId, {
    int? maxWidth,
    int? maxHeight,
    String? tag,
  }) => 'http://server/$itemId/primary';
  @override
  String getBackdropImageUrl(
    String itemId, {
    int? maxWidth,
    int? index,
    String? tag,
  }) => 'http://server/$itemId/backdrop';
  @override
  String getLogoImageUrl(String itemId, {int? maxWidth, String? tag}) =>
      'http://server/$itemId/logo';
  @override
  String getThumbImageUrl(String itemId, {int? maxWidth, String? tag}) =>
      'http://server/$itemId/thumb';
}

/// Answers each call by what it asks for, like a small Jellyfin library.
class _Items extends Fake implements ItemsApi {
  @override
  Future<Map<String, dynamic>> getItem(
    String itemId, {
    String? mediaSourceId,
    String? fields,
  }) async => {
    'Id': itemId,
    'Name': itemId == 'xmas' ? 'Christmas Episodes' : 'Holiday',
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
    if (includeItemTypes?.contains('BoxSet') ?? false) {
      return _page([
        {'Id': 'xmovies', 'Type': 'BoxSet', 'Name': 'Christmas Movies'},
        {'Id': 'xmas', 'Type': 'BoxSet', 'Name': 'Christmas Episodes'},
        {'Id': 'marvel', 'Type': 'BoxSet', 'Name': 'Marvel'},
      ]);
    }
    if (parentId == 'xmovies') return _page([_movie('1'), _movie('2')]);
    if (parentId == 'xmas') {
      return _page([
        _episode('a', 'bob'),
        _episode('b', 'bob'),
        _episode('c', 'fam'),
      ]);
    }
    if (parentId == 'holiday' && recursive != true) {
      return _page([
        {'Id': 'f1', 'Type': 'Folder', 'Name': 'Christmas', 'IsFolder': true},
        {'Id': 'f2', 'Type': 'Folder', 'Name': 'Horror', 'IsFolder': true},
      ]);
    }
    if (parentId == 'f2') return _page([_movie('h1')]);
    if (includeItemTypes?.contains('Series') ?? false) {
      return _page([
        for (var i = 0; i < 8; i++)
          {
            'Id': 'sh$i',
            'Type': 'Series',
            'Name': 'Show sh$i',
            if (i == 0) 'BackdropImageTags': ['bd'],
            'Studios': [
              {'Name': 'HBO'},
            ],
          },
      ]);
    }
    if (includeItemTypes?.contains('Episode') ?? false) {
      return _page([_episode('p1', 'arc')]);
    }
    if (genres != null) {
      return _page([for (var i = 0; i < 8; i++) _movie('g$i')]);
    }
    return _page([_movie('m1', backdrop: true), _movie('m2')]);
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
  }) async => _page([_movie('r1')]);

  @override
  Future<Map<String, dynamic>> getLatestItems({
    String? parentId,
    List<String>? includeItemTypes,
    int? limit,
    String? fields,
    String? enableImageTypes,
    int? imageTypeLimit,
  }) async => _page([_movie('l1'), _movie('l2')]);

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
  }) async => _page([_episode('n1', 'arc'), _episode('n2', 'office')]);

  @override
  Future<Map<String, dynamic>> getSimilarItems(
    String itemId, {
    int? limit,
    String? bypass,
  }) async => _page([_movie('s1')]);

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
    {'Id': 'g', 'Name': 'Comedy'},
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
  String? get userId => 'u';
  @override
  String get baseUrl => 'http://server';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    // The pages are laid out for the TV first.
    PlatformDetection.setTvMode(true);
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final prefs = UserPreferences(store);
    // No artwork loads in a test, so leave the backdrops off.
    await prefs.set(UserPreferences.hideBackdropsInLibraries, true);
    GetIt.instance
      ..registerSingleton<UserPreferences>(prefs)
      ..registerSingleton<UserRepository>(UserRepository())
      ..registerSingleton<MediaServerClient>(_Client());
  });

  tearDown(() {
    PlatformDetection.setTvMode(false);
    return GetIt.instance.reset();
  });

  Future<void> pumpSized(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: child));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('the holiday hub lays out its rows', (tester) async {
    await pumpSized(
      tester,
      const HolidayHubScreen(libraryId: 'holiday', libraryName: 'Holiday'),
    );
    expect(find.text('CHRISTMAS MOVIES'), findsOneWidget);
    expect(find.text('CHRISTMAS EPISODES'), findsOneWidget);
    expect(find.text('Show bob'), findsWidgets);
    expect(find.text('2 Christmas episodes'), findsOneWidget);
    expect(find.text('HORROR'), findsOneWidget);
    // A Christmas folder sits beside a Christmas collection, so no row of its own.
    expect(find.text('CHRISTMAS'), findsNothing);
    expect(find.text('MARVEL'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Movies home has a banner and its rows', (tester) async {
    await pumpSized(
      tester,
      const MoviesHomeScreen(libraryId: 'movies', libraryName: 'Movies'),
    );
    expect(find.text('Play'), findsOneWidget);
    expect(find.text('More info'), findsOneWidget);
    expect(find.text('Movie m1'), findsWidgets);
    expect(find.text('CONTINUE WATCHING'), findsOneWidget);
    expect(find.text('RECENTLY ADDED'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('COMEDY'),
      300,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first,
    );
    expect(find.text('COMEDY'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Shows home switches between Home, Genres and Networks', (
    tester,
  ) async {
    await pumpSized(
      tester,
      const MoviesHomeScreen(
        libraryId: 'shows',
        libraryName: 'Shows',
        kind: LandingKind.shows,
      ),
    );
    expect(find.text('Play'), findsOneWidget);
    expect(find.text('NEXT UP'), findsOneWidget);
    expect(find.text('Show arc'), findsWidgets);
    // Genres and networks live in their own views, not on Home.
    expect(find.text('COMEDY'), findsNothing);
    expect(find.text('HBO'), findsNothing);

    await tester.tap(find.text('Genres'));
    await tester.pump();
    expect(find.text('COMEDY'), findsOneWidget);
    expect(find.text('NEXT UP'), findsNothing);
    expect(find.text('Play'), findsNothing);

    await tester.tap(find.text('Networks'));
    await tester.pump();
    expect(find.text('HBO'), findsOneWidget);
    expect(find.text('COMEDY'), findsNothing);

    await tester.tap(find.text('Home'));
    await tester.pump();
    expect(find.text('NEXT UP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
