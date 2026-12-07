import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/data/repositories/mdblist_repository.dart';
import 'package:moonfin/data/services/collection_nesting.dart';
import 'package:moonfin/data/services/collection_visibility.dart';
import 'package:moonfin/data/viewmodels/library_browse_view_model.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A Collections library the way Jellyfin 12.1 lists it: every collection at
/// the top, nested ones included, each one's children by parent id.
class _CollectionsApi implements ItemsApi {
  _CollectionsApi(this.names, this.children);

  /// Collection names, which double as ids.
  final List<String> names;
  final Map<String, List<String>> children;
  int libraryReads = 0;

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
  }) async {
    if (parentId == 'collections') {
      libraryReads++;
      final sorted = [...names]..sort();
      final start = startIndex ?? 0;
      final end = limit == null
          ? sorted.length
          : (start + limit).clamp(0, sorted.length);
      return <String, dynamic>{
        'TotalRecordCount': sorted.length,
        'Items': [
          for (final name in sorted.sublist(start.clamp(0, sorted.length), end))
            <String, dynamic>{'Id': name, 'Name': name, 'Type': 'BoxSet'},
        ],
      };
    }
    final inner = children[parentId] ?? const <String>[];
    return <String, dynamic>{
      'Items': [
        for (final name in inner)
          <String, dynamic>{'Id': name, 'Name': name, 'Type': 'BoxSet'},
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> getItem(
    String itemId, {
    String? mediaSourceId,
    String? fields,
  }) async => <String, dynamic>{'Name': 'Collections', 'CollectionType': 'boxsets'};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The user's display preferences on the server, one entry per id.
class _DisplayPrefs implements DisplayPreferencesApi {
  final saved = <String, DisplayPreferences>{};

  @override
  Future<DisplayPreferences> getDisplayPreferences(
    String id, {
    String? client,
  }) async => saved[id] ?? DisplayPreferences(id: id);

  @override
  Future<void> saveDisplayPreferences(
    String id,
    DisplayPreferences prefs, {
    String? client,
  }) async => saved[id] = prefs;
}

class _FakeClient implements MediaServerClient {
  _FakeClient(this.itemsApi, [DisplayPreferencesApi? displayPrefs])
    : displayPreferencesApi = displayPrefs ?? _DisplayPrefs();

  @override
  final ItemsApi itemsApi;

  @override
  final DisplayPreferencesApi displayPreferencesApi;

  @override
  ServerType get serverType => ServerType.jellyfin;

  @override
  String get baseUrl => 'http://server';

  @override
  String? get userId => 'user';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMdbListRepository implements MdbListRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<LibraryBrowseViewModel> _viewModel(
  _CollectionsApi api, [
  _DisplayPrefs? displayPrefs,
]) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final store = PreferenceStore();
  await store.init();
  return LibraryBrowseViewModel(
    libraryId: 'collections',
    client: _FakeClient(api, displayPrefs),
    prefs: UserPreferences(store),
    mdbListRepository: _FakeMdbListRepository(),
  );
}

const _holidayTree = <String, List<String>>{
  'Holiday': ['Christmas', 'Easter Episodes'],
  'Christmas': ['Christmas Movies', 'Christmas Shows'],
  'Christmas Shows': ['Bluey Christmas', 'The Office Christmas'],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    CollectionNesting.clearCache();
    CollectionVisibilityStore.instance.clearCache();
  });

  test('only top-level collections show, with Holiday first', () async {
    final api = _CollectionsApi([
      'Avengers',
      'Bluey Christmas',
      'Christmas',
      'Christmas Movies',
      'Christmas Shows',
      'Easter Episodes',
      'Holiday',
      'Iron Man',
      'Star Wars',
      'The Office Christmas',
    ], _holidayTree);
    final vm = await _viewModel(api);
    addTearDown(vm.dispose);

    await vm.load();

    expect(
      vm.items.map((i) => i.id),
      ['Holiday', 'Avengers', 'Iron Man', 'Star Wars'],
    );
    expect(vm.totalCount, 4);
    expect(vm.hasMore, isFalse);
  });

  test('across pages Holiday stays first and appears once', () async {
    final fillers = [for (var i = 0; i < 120; i++) 'A${i.toString().padLeft(3, '0')}'];
    final api = _CollectionsApi([
      ...fillers,
      'Christmas',
      'Christmas Movies',
      'Christmas Shows',
      'Bluey Christmas',
      'The Office Christmas',
      'Easter Episodes',
      'Holiday',
      'Zorro',
    ], _holidayTree);
    final vm = await _viewModel(api);
    addTearDown(vm.dispose);

    await vm.load();
    while (vm.hasMore) {
      await vm.loadMore();
    }

    final ids = vm.items.map((i) => i.id).toList();
    expect(ids.first, 'Holiday');
    expect(ids.where((id) => id == 'Holiday'), hasLength(1));
    expect(ids, hasLength(122));
    expect(vm.totalCount, 122);
    expect(ids.last, 'Zorro');
  });

  test('a collection that nests nothing leaves the library as listed', () {
    final layout = CollectionNesting.buildLayout(
      collections: [
        {'Id': 'a', 'Name': 'Alien'},
        {'Id': 'b', 'Name': 'Batman'},
      ],
      childIds: [const [], const []],
      pinnedNames: const ['Holiday'],
    );
    expect(layout.nestedIds, isEmpty);
    expect(layout.pinned, isEmpty);
  });

  test('a pinned name matches without regard to case, never a nested one', () {
    final layout = CollectionNesting.buildLayout(
      collections: [
        {'Id': 'h', 'Name': 'holiday'},
        {'Id': 'x', 'Name': 'Holiday Extras'},
        {'Id': 'n', 'Name': 'Nested Holiday'},
      ],
      childIds: [
        const ['n'],
        const [],
        const [],
      ],
      pinnedNames: const ['Holiday', 'Nested Holiday'],
    );
    expect(layout.nestedIds, {'n'});
    expect(layout.pinned.map((p) => p['Id']), ['h']);
  });

  group('pins and hides made in the app', () {
    _CollectionsApi library() => _CollectionsApi([
      'Avengers',
      'Bluey Christmas',
      'Christmas',
      'Christmas Movies',
      'Christmas Shows',
      'Easter Episodes',
      'Holiday',
      'Iron Man',
      'Star Wars',
      'The Office Christmas',
    ], _holidayTree);

    Future<void> settle() => Future<void>.delayed(Duration.zero);

    Map<String, String> saved(_DisplayPrefs prefs) =>
        prefs.saved[CollectionVisibilityStore.prefsId]!.customPrefs;

    test('a pin goes after Holiday and is saved to the server', () async {
      final prefs = _DisplayPrefs();
      final vm = await _viewModel(library(), prefs);
      addTearDown(vm.dispose);
      await vm.load();

      await vm.setCollectionPinned('Star Wars', true);
      await settle();
      await vm.load();

      expect(saved(prefs)['pinnedCollections'], 'Holiday,Star Wars');
      expect(vm.items.map((i) => i.id), [
        'Holiday',
        'Star Wars',
        'Avengers',
        'Iron Man',
      ]);
      expect(vm.isCollectionPinned('Star Wars'), isTrue);
    });

    test('unpinning Holiday leaves the alphabet alone', () async {
      final prefs = _DisplayPrefs();
      final vm = await _viewModel(library(), prefs);
      addTearDown(vm.dispose);
      await vm.load();

      await vm.setCollectionPinned('Holiday', false);
      await settle();
      await vm.load();

      expect(saved(prefs)['pinnedCollections'], '');
      expect(vm.items.map((i) => i.id), [
        'Avengers',
        'Holiday',
        'Iron Man',
        'Star Wars',
      ]);
    });

    test('a hidden collection drops out until hidden ones are shown', () async {
      final prefs = _DisplayPrefs();
      final vm = await _viewModel(library(), prefs);
      addTearDown(vm.dispose);
      await vm.load();

      await vm.setCollectionHidden('Iron Man', true);
      await settle();
      await vm.load();
      expect(vm.items.map((i) => i.id), ['Holiday', 'Avengers', 'Star Wars']);
      expect(vm.totalCount, 3);

      await vm.setShowHiddenCollections(true);
      expect(vm.items.map((i) => i.id), [
        'Holiday',
        'Avengers',
        'Iron Man',
        'Star Wars',
      ]);
      expect(vm.isCollectionHidden('Iron Man'), isTrue);
    });

    test('hiding a pinned collection unpins it', () async {
      final prefs = _DisplayPrefs();
      final vm = await _viewModel(library(), prefs);
      addTearDown(vm.dispose);
      await vm.load();

      await vm.setCollectionPinned('Avengers', true);
      await vm.setCollectionHidden('Avengers', true);
      await settle();
      await vm.load();

      expect(saved(prefs)['pinnedCollections'], 'Holiday');
      expect(saved(prefs)['hiddenCollections'], 'Avengers');
      expect(vm.items.map((i) => i.id), ['Holiday', 'Iron Man', 'Star Wars']);
    });

    test('a pinned nested collection leads without opening its parent', () async {
      final prefs = _DisplayPrefs();
      final vm = await _viewModel(library(), prefs);
      addTearDown(vm.dispose);
      await vm.load();

      await vm.setCollectionPinned('Christmas Movies', true);
      await settle();
      await vm.load();

      final ids = vm.items.map((i) => i.id).toList();
      expect(ids.take(2), ['Holiday', 'Christmas Movies']);
      expect(ids.where((id) => id == 'Christmas Movies'), hasLength(1));
      expect(ids, isNot(contains('Christmas')));
    });

    test('choices saved by another device are read back', () async {
      final prefs = _DisplayPrefs()
        ..saved[CollectionVisibilityStore.prefsId] = const DisplayPreferences(
          id: CollectionVisibilityStore.prefsId,
          customPrefs: {
            'pinnedCollections': 'Star Wars',
            'hiddenCollections': 'Avengers',
            'imageType': 'poster',
          },
        );
      final vm = await _viewModel(library(), prefs);
      addTearDown(vm.dispose);
      await vm.load();

      expect(vm.items.map((i) => i.id), ['Star Wars', 'Holiday', 'Iron Man']);

      await vm.setCollectionPinned('Iron Man', true);
      expect(saved(prefs)['imageType'], 'poster');
      expect(saved(prefs)['pinnedCollections'], 'Star Wars,Iron Man');
    });
  });
}
