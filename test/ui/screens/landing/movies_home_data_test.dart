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
        landingFor(name: 'TV Shows', collectionType: 'tvshows'),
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
}
