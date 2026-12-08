import 'package:flutter_test/flutter_test.dart';
import 'package:blueretro_controller/services/update_service.dart';

void main() {
  group('AppUpdateService defaults', () {
    test('uses public releases repository by default', () {
      final service = AppUpdateService();
      expect(service.repoOwner, 'yinxo16');
      expect(service.repoName, 'Blueretro_releases');
    });
  });

  group('AppUpdateService version comparison', () {
    test('detects newer semver versions accurately', () {
      expect(AppUpdateService.isNewerVersion('1.2.0', '1.1.0'), isTrue);
      expect(AppUpdateService.isNewerVersion('v1.1.1', '1.1.0+2'), isTrue);
      expect(AppUpdateService.isNewerVersion('1.10.0', '1.2.0'), isTrue);
      expect(AppUpdateService.isNewerVersion('2.0.0', '1.9.9'), isTrue);

      expect(AppUpdateService.isNewerVersion('1.1.0', '1.1.0'), isFalse);
      expect(AppUpdateService.isNewerVersion('1.0.9', '1.1.0'), isFalse);
      expect(AppUpdateService.isNewerVersion('v1.1.0', '1.1.0+2'), isFalse);
    });
  });

  group('AppUpdateService release parsing & mandatory marker', () {
    test('marks update as optional by default and picks APK asset on Android',
        () {
      final info = AppUpdateService.parseReleaseJson(
        currentVersion: '1.1.0',
        isAndroid: true,
        json: {
          'tag_name': 'v1.2.0',
          'name': 'v1.2.0 - Mejoras menores',
          'body': 'Correcciones de estabilidad BLE.',
          'html_url': 'https://github.com/yinxo16/Blueretro_app/releases/tag/v1.2.0',
          'assets': [
            {
              'name': 'BlueRetro_Controller_v1.2.0.apk',
              'browser_download_url':
                  'https://github.com/yinxo16/Blueretro_app/releases/download/v1.2.0/BlueRetro_Controller_v1.2.0.apk',
            },
          ],
        },
      );

      expect(info, isNotNull);
      expect(info!.isMandatory, isFalse);
      expect(info.latestVersion, '1.2.0');
      expect(info.downloadUrl, endsWith('.apk'));
    });

    test('marks update as mandatory when version contains "obligatorio actualizar"',
        () {
      final fromTitle = AppUpdateService.parseReleaseJson(
        currentVersion: '1.1.0',
        isAndroid: true,
        json: {
          'tag_name': 'v1.3.0',
          'name': 'v1.3.0 - Obligatorio Actualizar',
          'body': 'Cambio de protocolo BLE.',
          'html_url': 'https://github.com/yinxo16/Blueretro_app/releases/tag/v1.3.0',
          'assets': const [],
        },
      );
      expect(fromTitle, isNotNull);
      expect(fromTitle!.isMandatory, isTrue);

      final fromBody = AppUpdateService.parseReleaseJson(
        currentVersion: '1.1.0',
        isAndroid: false,
        json: {
          'tag_name': 'v1.3.1',
          'name': 'v1.3.1',
          'body': 'Nota importante: obligatorio   actualizar para evitar fallos.',
          'html_url': 'https://github.com/yinxo16/Blueretro_app/releases/tag/v1.3.1',
          'assets': const [],
        },
      );
      expect(fromBody, isNotNull);
      expect(fromBody!.isMandatory, isTrue);
      expect(fromBody.downloadUrl, fromBody.releasePageUrl);
    });
  });
}
