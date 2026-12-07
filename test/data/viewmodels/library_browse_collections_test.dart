import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/data/repositories/mdblist_repository.dart';
import 'package:moonfin/data/services/collection_nesting.dart';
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

class _FakeClient implements MediaServerClient {
  _FakeClient(this.itemsApi);

  @override
  final ItemsApi itemsApi;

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

Future<LibraryBrowseViewModel> _viewModel(_CollectionsApi api) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final store = PreferenceStore();
  await store.init();
  return LibraryBrowseViewModel(
    libraryId: 'collections',
    client: _FakeClient(api),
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
  setUp(CollectionNesting.clearCache);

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
}
