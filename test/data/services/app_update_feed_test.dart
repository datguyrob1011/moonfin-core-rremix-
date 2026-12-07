import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/services/app_update_service.dart';

void main() {
  final feed = Uri.parse('http://home.example/moonfin/version.json');

  group('AppUpdateService.parseUpdateFeed', () {
    test('reads version, build and an APK address relative to the feed', () {
      final release = AppUpdateService.parseUpdateFeed(
        '{"version": "3.1.1-rr.2", "build": 30000167, "apk": "moonfin.apk"}',
        feed,
      );
      expect(release, isNotNull);
      expect(release!.version, '3.1.1-rr.2');
      expect(release.build, 30000167);
      expect(
        release.apkUri.toString(),
        'http://home.example/moonfin/moonfin.apk',
      );
    });

    test('keeps an absolute APK address and accepts a build written as text',
        () {
      final release = AppUpdateService.parseUpdateFeed(
        '{"version": "3.1.2", "build": " 30000170 ", '
        '"apk": "https://files.example/m.apk"}',
        feed,
      );
      expect(release!.build, 30000170);
      expect(release.apkUri.toString(), 'https://files.example/m.apk');
    });

    test('rejects a feed missing a field, with a bad build, or a non-web APK',
        () {
      expect(
        AppUpdateService.parseUpdateFeed('{"version": "1", "build": 2}', feed),
        isNull,
      );
      expect(
        AppUpdateService.parseUpdateFeed(
          '{"version": "1", "build": "two", "apk": "a.apk"}',
          feed,
        ),
        isNull,
      );
      expect(
        AppUpdateService.parseUpdateFeed(
          '{"version": "1", "build": 2, "apk": "file:///sdcard/a.apk"}',
          feed,
        ),
        isNull,
      );
      expect(AppUpdateService.parseUpdateFeed('not json', feed), isNull);
      expect(AppUpdateService.parseUpdateFeed('[1, 2]', feed), isNull);
    });
  });
}
