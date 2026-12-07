import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/ui/screens/detail/collection_episode_art.dart';
import 'package:server_core/server_core.dart';

class _ImageApi extends Mock implements ImageApi {}

AggregatedItem _item({
  String id = 'ep1',
  String type = 'Episode',
  String serverId = 'server',
  String? seriesId = 'show1',
  String? seriesTag = 'showtag',
}) => AggregatedItem(
  id: id,
  serverId: serverId,
  rawData: <String, dynamic>{
    'Type': type,
    'SeriesId': ?seriesId,
    'SeriesPrimaryImageTag': ?seriesTag,
  },
);

void main() {
  late _ImageApi api;

  setUp(() {
    api = _ImageApi();
    when(
      () => api.getPrimaryImageUrl(
        any(),
        maxWidth: any(named: 'maxWidth'),
        maxHeight: any(named: 'maxHeight'),
        tag: any(named: 'tag'),
      ),
    ).thenAnswer(
      (inv) =>
          'img/${inv.positionalArguments.first}?tag=${inv.namedArguments[#tag]}',
    );
  });

  test("an episode borrows its show's poster", () {
    expect(seriesPosterUrlFor(_item(), api), 'img/show1?tag=showtag');
  });

  test('a movie keeps its own picture', () {
    expect(seriesPosterUrlFor(_item(type: 'Movie'), api), isNull);
  });

  test('an episode whose show has no poster keeps its own picture', () {
    expect(seriesPosterUrlFor(_item(seriesTag: null), api), isNull);
    expect(seriesPosterUrlFor(_item(seriesId: null), api), isNull);
  });

  test('a Seerr title is left alone', () {
    expect(seriesPosterUrlFor(_item(serverId: 'seerr'), api), isNull);
  });
}
