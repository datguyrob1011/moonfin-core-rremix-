import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/services/pinned_collection_rows.dart';
import 'package:moonfin/preference/home_section_config.dart';
import 'package:moonfin/preference/preference_constants.dart';

HomeSectionConfig _builtin(HomeSectionType type) =>
    HomeSectionConfig(type: type);

HomeSectionConfig _pinned(String id) => HomeSectionConfig.pluginDynamic(
  serverId: 'http://server',
  pluginSection: 'collection',
  pluginAdditionalData: id,
  pluginDisplayText: id,
);

void main() {
  group('pick', () {
    final collections = [
      {'Id': 'h', 'Name': 'Holiday'},
      {'Id': 's', 'Name': 'Star Wars'},
      {'Id': 'a', 'Name': 'Avengers'},
    ];

    test('pins made in the app keep their order', () {
      final picked = PinnedCollectionRows.pick(collections, ['s', 'h'], []);
      expect(picked.map((c) => c['Id']), ['s', 'h']);
    });

    test('a pin whose collection is gone is skipped', () {
      final picked = PinnedCollectionRows.pick(collections, ['x', 'a'], []);
      expect(picked.map((c) => c['Id']), ['a']);
    });

    test('before any pin, names pick without regard to case', () {
      final picked = PinnedCollectionRows.pick(collections, null, [
        'holiday',
        'Nope',
      ]);
      expect(picked.map((c) => c['Id']), ['h']);
    });
  });

  group('insert', () {
    test('pinned rows go under Continue Watching and Next Up', () {
      final configs = PinnedCollectionRows.insert([
        _builtin(HomeSectionType.libraryTilesSmall),
        _builtin(HomeSectionType.resume),
        _builtin(HomeSectionType.nextUp),
        _builtin(HomeSectionType.latestMedia),
      ], [_pinned('h'), _pinned('s')]);
      expect(configs.map((c) => c.pluginAdditionalData ?? c.type.name), [
        'libraryTilesSmall',
        'resume',
        'nextUp',
        'h',
        's',
        'latestMedia',
      ]);
    });

    test('with nothing being watched they follow the library tiles', () {
      final configs = PinnedCollectionRows.insert([
        _builtin(HomeSectionType.mediaBar),
        _builtin(HomeSectionType.libraryTilesSmall),
        _builtin(HomeSectionType.latestMedia),
      ], [_pinned('h')]);
      expect(configs.map((c) => c.pluginAdditionalData ?? c.type.name), [
        'mediaBar',
        'libraryTilesSmall',
        'h',
        'latestMedia',
      ]);
    });

    test('otherwise they open Home', () {
      final configs = PinnedCollectionRows.insert([
        _builtin(HomeSectionType.latestMedia),
      ], [_pinned('h')]);
      expect(configs.first.pluginAdditionalData, 'h');
    });

    test('a collection already on Home keeps its place', () {
      final configs = PinnedCollectionRows.insert([
        _builtin(HomeSectionType.resume),
        _builtin(HomeSectionType.latestMedia),
        _pinned('h'),
      ], [_pinned('h')]);
      expect(configs, hasLength(3));
      expect(configs.last.pluginAdditionalData, 'h');
    });
  });
}
