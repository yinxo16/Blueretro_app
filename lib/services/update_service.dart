import 'dart:convert';
import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';

/// Información de una actualización disponible obtenida desde GitHub Releases.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseTitle,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.releasePageUrl,
    required this.isMandatory,
  });

  final String currentVersion;
  final String latestVersion;
  final String releaseTitle;
  final String releaseNotes;
  final String downloadUrl;
  final String releasePageUrl;
  final bool isMandatory;
}

/// Servicio para comprobar nuevas versiones de la app contra GitHub Releases.
///
/// La actualización es opcional por defecto. Solo se marca como obligatoria
/// (`isMandatory = true`) si el título, tag o notas de la versión contienen
/// la frase `"obligatorio actualizar"` (sin distinguir mayúsculas/minúsculas).
class AppUpdateService {
  AppUpdateService({
    this.repoOwner = 'yinxo16',
    this.repoName = 'Blueretro_releases',
  });

  final String repoOwner;
  final String repoName;

  static const String mandatoryPhrase = 'obligatorio actualizar';

  Uri get _latestReleaseUri => Uri.https(
        'api.github.com',
        '/repos/$repoOwner/$repoName/releases/latest',
      );

  /// Devuelve la versión actual instalada (ej. `1.2.1`).
  Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return '1.3.2';
    }
  }

  /// Consulta GitHub Releases y devuelve [AppUpdateInfo] si existe una versión
  /// más reciente que la instalada, o `null` si ya está actualizada.
  Future<AppUpdateInfo?> checkForUpdate({String? currentVersionOverride}) async {
    final currentVersion = currentVersionOverride ?? await getCurrentVersion();

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);

    try {
      final req = await client.getUrl(_latestReleaseUri);
      req.headers.set(HttpHeaders.userAgentHeader, 'BlueRetro-Controller-App');
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');

      final res = await req.close().timeout(const Duration(seconds: 12));
      if (res.statusCode == HttpStatus.notFound) {
        throw HttpException(
          'No hay versiones publicadas accesibles en $repoOwner/$repoName (HTTP 404).',
          uri: _latestReleaseUri,
        );
      }
      if (res.statusCode == HttpStatus.forbidden) {
        throw HttpException(
          'Límite de consultas de GitHub alcanzado (HTTP 403). Intenta de nuevo en unos minutos.',
          uri: _latestReleaseUri,
        );
      }
      if (res.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Error al consultar actualizaciones en GitHub (HTTP ${res.statusCode}).',
          uri: _latestReleaseUri,
        );
      }

      final bodyText = await res.transform(utf8.decoder).join();
      final json = jsonDecode(bodyText);
      if (json is! Map<String, dynamic>) {
        throw const FormatException('Respuesta inválida del servidor de releases.');
      }

      return parseReleaseJson(
        json: json,
        currentVersion: currentVersion,
        isAndroid: Platform.isAndroid,
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Parsea el JSON de un GitHub Release y determina si requiere actualización
  /// y si es obligatoria. Expuesto para pruebas unitarias.
  static AppUpdateInfo? parseReleaseJson({
    required Map<String, dynamic> json,
    required String currentVersion,
    required bool isAndroid,
  }) {
    final tagName = (json['tag_name'] as String? ?? '').trim();
    final releaseName = (json['name'] as String? ?? tagName).trim();
    final releaseNotes = (json['body'] as String? ?? '').trim();
    final htmlUrl = (json['html_url'] as String? ?? '').trim();

    if (tagName.isEmpty || htmlUrl.isEmpty) {
      return null;
    }

    final latestVersion = normalizeVersion(tagName);
    if (!isNewerVersion(latestVersion, currentVersion)) {
      return null;
    }

    String downloadUrl = htmlUrl;
    if (isAndroid) {
      final assets = json['assets'];
      if (assets is List) {
        for (final item in assets) {
          if (item is Map<String, dynamic>) {
            final name = (item['name'] as String? ?? '').toLowerCase();
            final url = (item['browser_download_url'] as String? ?? '').trim();
            if (name.endsWith('.apk') && url.isNotEmpty) {
              downloadUrl = url;
              break;
            }
          }
        }
      }
    }

    final mandatory = containsMandatoryMarker(
      tagName: tagName,
      releaseTitle: releaseName,
      releaseNotes: releaseNotes,
    );

    return AppUpdateInfo(
      currentVersion: normalizeVersion(currentVersion),
      latestVersion: latestVersion,
      releaseTitle: releaseName.isNotEmpty ? releaseName : 'v$latestVersion',
      releaseNotes: releaseNotes,
      downloadUrl: downloadUrl,
      releasePageUrl: htmlUrl,
      isMandatory: mandatory,
    );
  }

  /// Quita prefijo `v`/`V` y sufijos `+build` o `-prerelease`.
  static String normalizeVersion(String raw) {
    var v = raw.trim();
    if (v.startsWith('v') || v.startsWith('V')) {
      v = v.substring(1);
    }
    final plusIdx = v.indexOf('+');
    if (plusIdx >= 0) {
      v = v.substring(0, plusIdx);
    }
    final dashIdx = v.indexOf('-');
    if (dashIdx >= 0) {
      v = v.substring(0, dashIdx);
    }
    return v.trim();
  }

  /// Retorna `true` si [remote] es estrictamente mayor que [current] (SemVer).
  static bool isNewerVersion(String remote, String current) {
    final remoteParts = _parseVersionParts(remote);
    final currentParts = _parseVersionParts(current);
    if (remoteParts == null || currentParts == null) {
      return false;
    }

    final maxLen = remoteParts.length > currentParts.length
        ? remoteParts.length
        : currentParts.length;
    for (var i = 0; i < maxLen; i++) {
      final r = i < remoteParts.length ? remoteParts[i] : 0;
      final c = i < currentParts.length ? currentParts[i] : 0;
      if (r > c) return true;
      if (r < c) return false;
    }
    return false;
  }

  /// Determina si la versión indica explícitamente `"obligatorio actualizar"`.
  static bool containsMandatoryMarker({
    required String tagName,
    required String releaseTitle,
    required String releaseNotes,
  }) {
    final combined = '$tagName $releaseTitle $releaseNotes'
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    return combined.contains(mandatoryPhrase);
  }

  static List<int>? _parseVersionParts(String raw) {
    final clean = normalizeVersion(raw);
    if (clean.isEmpty) return null;
    final segments = clean.split('.');
    final parsed = <int>[];
    for (final s in segments) {
      final n = int.tryParse(s);
      if (n == null) return null;
      parsed.add(n);
    }
    return parsed;
  }
}
