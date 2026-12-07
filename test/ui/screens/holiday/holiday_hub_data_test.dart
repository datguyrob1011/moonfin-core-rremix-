import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/ui/screens/holiday/holiday_hub_data.dart';

AggregatedItem _episode(
  String id, {
  required String seriesId,
  required String seriesName,
  int? season,
  int? number,
  String? logoTag,
  List<String> backdropTags = const [],
  String? posterTag,
}) => AggregatedItem(
  id: id,
  serverId: 's',
  rawData: {
    'Id': id,
    'Type': 'Episode',
    'Name': 'Episode $id',
    'SeriesId': seriesId,
    'SeriesName': seriesName,
    'ParentIndexNumber': ?season,
    'IndexNumber': ?number,
    if (logoTag != null) 'ParentLogoItemId': seriesId,
    'ParentLogoImageTag': ?logoTag,
    if (backdropTags.isNotEmpty) 'ParentBackdropItemId': seriesId,
    'ParentBackdropImageTags': backdropTags,
    'SeriesPrimaryImageTag': ?posterTag,
  },
);

AggregatedItem _movie(String id) => AggregatedItem(
  id: id,
  serverId: 's',
  rawData: {'Id': id, 'Type': 'Movie', 'Name': 'Movie $id'},
);

void main() {
  group('library and collection names', () {
    test('seasonal libraries open the hub', () {
      expect(isHolidayLibraryName('Holiday'), isTrue);
      expect(isHolidayLibraryName('Christmas Movies'), isTrue);
      expect(isHolidayLibraryName('Seasonal'), isTrue);
      expect(isHolidayLibraryName('Movies'), isFalse);
      expect(isHolidayLibraryName('TV Shows'), isFalse);
    });

    test('holiday collections are picked out', () {
      expect(isHolidayCollectionName('Christmas Episodes'), isTrue);
      expect(isHolidayCollectionName('Halloween Classics'), isTrue);
      expect(isHolidayCollectionName('Marvel'), isFalse);
    });

    test('Christmas rows rank first', () {
      expect(
        holidayRank('Christmas Movies'),
        lessThan(holidayRank('Halloween')),
      );
    });
  });

  test('an episode collection is mostly episodes', () {
    final eps = [
      _episode('1', seriesId: 'a', seriesName: 'A'),
      _episode('2', seriesId: 'a', seriesName: 'A'),
    ];
    expect(isEpisodeCollection([...eps, _movie('m')]), isTrue);
    expect(isEpisodeCollection([eps.first, _movie('m'), _movie('n')]), isFalse);
    expect(isEpisodeCollection(const []), isFalse);
  });

  test('a folder a collection already covers is skipped', () {
    final names = ['Christmas Movies', 'Christmas Episodes'];
    expect(folderCoveredByCollection('Christmas', names), isTrue);
    expect(folderCoveredByCollection('Horror', names), isFalse);
    expect(folderCoveredByCollection('', names), isFalse);
  });

  group('groupEpisodesBySeries', () {
    final shows = groupEpisodesBySeries([
      _episode(
        'b2',
        seriesId: 'bob',
        seriesName: "Bob's Burgers",
        season: 5,
        number: 4,
      ),
      _episode(
        'b1',
        seriesId: 'bob',
        seriesName: "Bob's Burgers",
        season: 4,
        number: 8,
        logoTag: 'logo',
        backdropTags: ['bd'],
        posterTag: 'p',
      ),
      _episode(
        'f1',
        seriesId: 'fam',
        seriesName: 'The Simpsons',
        season: 1,
        number: 1,
      ),
      _movie('m'),
    ]);

    test('one show per series, sorted by name ignoring "The"', () {
      expect(shows.map((s) => s.seriesName), ["Bob's Burgers", 'The Simpsons']);
    });

    test('episodes run in airing order', () {
      expect(shows.first.episodes.map((e) => e.id), ['b1', 'b2']);
    });

    test('artwork comes from whichever episode carries it', () {
      final bob = shows.first;
      expect(bob.logoItemId, 'bob');
      expect(bob.logoTag, 'logo');
      expect(bob.backdropItemId, 'bob');
      expect(bob.backdropTag, 'bd');
      expect(bob.posterTag, 'p');
    });

    test('a show without artwork has none', () {
      final simpsons = shows.last;
      expect(simpsons.logoItemId, isNull);
      expect(simpsons.backdropItemId, isNull);
      expect(simpsons.posterTag, isNull);
    });
  });

  test('episode numbers read like S4 E8', () {
    expect(
      episodeNumberLabel(
        _episode('1', seriesId: 'a', seriesName: 'A', season: 4, number: 8),
      ),
      'S4 E8',
    );
    expect(
      episodeNumberLabel(
        _episode('1', seriesId: 'a', seriesName: 'A', number: 3),
      ),
      'E3',
    );
    expect(
      episodeNumberLabel(_episode('1', seriesId: 'a', seriesName: 'A')),
      '',
    );
  });

  test('the episode word follows the collection', () {
    expect(holidayWordFor('Christmas Episodes'), 'Christmas');
    expect(holidayWordFor('Halloween Specials'), 'Holiday');
  });
}
