import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/ui/screens/landing/library_landing_gate.dart';
import 'package:moonfin/ui/screens/landing/movies_home_data.dart';

AggregatedItem _movie(
  String id, {
  List<String> backdrops = const [],
  String? logo,
  bool played = false,
  String type = 'Movie',
  Map<String, dynamic> extra = const {},
}) => AggregatedItem(
  id: id,
  serverId: 's',
  rawData: {
    'Id': id,
    'Type': type,
    'Name': 'Movie $id',
    'BackdropImageTags': backdrops,
    'ImageTags': {'Logo': ?logo},
    'UserData': {'Played': played},
    ...extra,
  },
);

void main() {
  group('landingFor', () {
    test('seasonal libraries open the holiday hub, even movie ones', () {
      expect(
        landingFor(name: 'Holiday', collectionType: 'movies'),
        LibraryLanding.holidayHub,
      );
    });

    test('movie libraries open the Movies home', () {
      expect(
        landingFor(name: 'Movies', collectionType: 'movies'),
        LibraryLanding.moviesHome,
      );
    });

    test('everything else opens the grid', () {
      expect(
        landingFor(name: 'Music', collectionType: 'music'),
        LibraryLanding.grid,
      );
      expect(landingFor(name: 'Mixed'), LibraryLanding.grid);
    });
  });

  test('top genres are the biggest, skipping tiny ones', () {
    expect(
      topGenres({
        'Action': 40,
        'Western': 3,
        'Comedy': 55,
        'Drama': 40,
      }, max: 2),
      ['Comedy', 'Action'],
    );
    expect(topGenres({'Western': 3}), isEmpty);
  });

  group('pickHero', () {
    test('prefers a backdrop with a logo', () {
      final hero = pickHero([
        _movie('a'),
        _movie('b', backdrops: ['bd']),
        _movie('c', backdrops: ['bd'], logo: 'lg'),
      ]);
      expect(hero?.id, 'c');
    });

    test('takes a backdrop alone when no logo', () {
      expect(
        pickHero([
          _movie('a'),
          _movie('b', backdrops: ['bd']),
        ])?.id,
        'b',
      );
    });

    test('nothing without a backdrop', () {
      expect(pickHero([_movie('a')]), isNull);
    });
  });

  test('because you watched drops the source, repeats and non-movies, unwatched first', () {
    final watched = _movie('w');
    final row = becauseYouWatchedRow(watched, [
      _movie('w'),
      _movie('x', played: true),
      _movie('y'),
      _movie('y'),
      _movie('s', type: 'Series'),
    ]);
    expect(row.map((m) => m.id), ['y', 'x']);
  });

  test('the banner line reads year, rating and runtime', () {
    final movie = _movie(
      'm',
      extra: {
        'ProductionYear': 2019,
        'OfficialRating': 'PG-13',
        'RunTimeTicks': 67200000000,
      },
    );
    expect(heroMetaLine(movie), '2019 · PG-13 · 1h 52m');
    expect(heroMetaLine(_movie('n')), '');
  });

  test('a TV library opens the Shows home', () {
    expect(
      landingFor(name: 'Shows', collectionType: 'tvshows'),
      LibraryLanding.showsHome,
    );
    expect(
      landingFor(name: 'Christmas Shows', collectionType: 'tvshows'),
      LibraryLanding.holidayHub,
    );
  });

  test('because you watched keeps shows when asked for shows', () {
    final row = becauseYouWatchedRow(_movie('w', type: 'Series'), [
      _movie('m'),
      _movie('a', type: 'Series'),
      _movie('w', type: 'Series'),
    ], type: 'Series');
    expect(row.map((m) => m.id), ['a']);
  });

  test('recently watched shows: newest first, one per show', () {
    AggregatedItem ep(String id, String series, String name) => _movie(
      id,
      type: 'Episode',
      extra: {'SeriesId': series, 'SeriesName': name},
    );
    final out = recentlyWatchedSeries([
      ep('1', 'bb', 'Bob\'s Burgers'),
      ep('2', 'bb', 'Bob\'s Burgers'),
      ep('3', 'office', 'The Office'),
      ep('4', 'arc', 'Arcane'),
    ]);
    expect(out.map((s) => s.name), ['Bob\'s Burgers', 'The Office']);
  });

  test('networks: biggest first, small ones skipped', () {
    AggregatedItem show(String id, List<String> studios) => _movie(
      id,
      type: 'Series',
      extra: {
        'Studios': [
          for (final s in studios) {'Name': s},
        ],
      },
    );
    final shows = [
      for (var i = 0; i < 8; i++) show('h$i', ['HBO']),
      for (var i = 0; i < 6; i++) show('n$i', ['NBC', 'HBO']),
      for (var i = 0; i < 2; i++) show('a$i', ['AMC']),
    ];
    final top = topNetworks(shows);
    expect(top.map((n) => n.name), ['HBO', 'NBC']);
    expect(top.first.items.length, 14);
  });

  test('next up leaves out what continue watching shows', () {
    final resume = [_movie('a')];
    expect(
      withoutRepeats([_movie('a'), _movie('b')], resume).map((m) => m.id),
      ['b'],
    );
  });

  test('an episode card names its show, then season, episode and title', () {
    final ep = _movie(
      'e',
      type: 'Episode',
      extra: {
        'Name': 'Pilot',
        'SeriesName': 'Archer',
        'ParentIndexNumber': 1,
        'IndexNumber': 3,
      },
    );
    expect(wideCardText(ep), (title: 'Archer', subtitle: 'S1:E3 · Pilot'));
    expect(wideCardText(_movie('m', extra: {'ProductionYear': 2001})), (
      title: 'Movie m',
      subtitle: '2001',
    ));
  });
}
