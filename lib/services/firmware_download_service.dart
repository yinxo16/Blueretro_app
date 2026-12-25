import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'esp32_usb_flasher.dart';

/// Metadatos de un archivo de firmware dentro de `manifest.json`.
class FirmwareFileMeta {
  const FirmwareFileMeta({
    required this.size,
    required this.sha256,
  });

  final int size;
  final String sha256;

  factory FirmwareFileMeta.fromJson(Map<String, dynamic> json) {
    return FirmwareFileMeta(
      size: (json['size'] as num?)?.toInt() ?? 0,
      sha256: (json['sha256'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'size': size,
        'sha256': sha256,
      };
}

/// Manifiesto remoto/local de firmwares BlueRetro HW1 (`firmwares/hw1/manifest.json`).
class FirmwareManifest {
  const FirmwareManifest({
    required this.version,
    required this.files,
  });

  final String version;
  final Map<String, FirmwareFileMeta> files;

  factory FirmwareManifest.fromJson(Map<String, dynamic> json) {
    final rawFiles = json['files'] as Map<String, dynamic>? ?? const {};
    final parsed = <String, FirmwareFileMeta>{};
    for (final entry in rawFiles.entries) {
      if (entry.value is Map<String, dynamic>) {
        parsed[entry.key] =
            FirmwareFileMeta.fromJson(entry.value as Map<String, dynamic>);
      }
    }
    return FirmwareManifest(
      version: (json['version'] as String?) ?? '0.0.0',
      files: parsed,
    );
  }

  Map<String, dynamic> toJson() => {
        'version': version,
        'files': files.map((k, v) => MapEntry(k, v.toJson())),
      };

  /// Indica si [remote] contiene una versión más nueva o hashes distintos.
  bool needsFullRefreshFrom(FirmwareManifest remote) {
    if (version != remote.version) return true;
    if (files.length != remote.files.length) return true;
    for (final entry in remote.files.entries) {
      final local = files[entry.key];
      if (local == null ||
          local.sha256 != entry.value.sha256 ||
          local.size != entry.value.size) {
        return true;
      }
    }
    return false;
  }
}

/// Servicio encargado de descargar y mantener actualizados los 22 firmwares HW1
/// (+ bootloader, tabla de particiones y OTA data) dentro de la carpeta `data`
/// de la app (`/data/user/0/<package>/files/firmwares/hw1/`).
///
/// - Al iniciar la app: comprueba `manifest.json` en GitHub.
/// - Si ya están descargados y coinciden con la última versión: no descarga nada.
/// - Si hay una nueva versión de firmware: borra los archivos anteriores y
///   descarga los nuevos automáticamente.
class FirmwareDownloadService extends ChangeNotifier {
  FirmwareDownloadService({
    this.repoOwner = 'yinxo16',
    this.repoName = 'HiZBlue',
    this.branch = 'main',
    Future<Directory> Function()? directoryResolver,
  }) : _directoryResolver = directoryResolver;

  static const MethodChannel _storageChannel = MethodChannel('hizblue/storage');

  final String repoOwner;
  final String repoName;
  final String branch;
  final Future<Directory> Function()? _directoryResolver;

  Directory? _firmwareDir;
  bool _isSyncing = false;
  bool _isUpdatingFirmwares = false;
  int _downloadedCount = 0;
  int _totalCount = BlueRetroFirmwareBundle.allFileNames.length;
  String? _currentFileName;
  String? _localVersion;
  String? _errorMessage;
  bool _hasCompletedInitialCheck = false;

  bool get isSyncing => _isSyncing;
  bool get isUpdatingFirmwares => _isUpdatingFirmwares;
  int get downloadedCount => _downloadedCount;
  int get totalCount => _totalCount;
  String? get currentFileName => _currentFileName;
  String? get localVersion => _localVersion;
  String? get errorMessage => _errorMessage;
  bool get isReady => _downloadedCount >= _totalCount && _totalCount > 0;
  double get progress =>
      _totalCount > 0 ? (_downloadedCount / _totalCount).clamp(0.0, 1.0) : 0.0;

  Uri get manifestUri => Uri.https(
        'raw.githubusercontent.com',
        '/$repoOwner/$repoName/$branch/firmwares/hw1/manifest.json',
      );

  Uri fileUri(String fileName) => Uri.https(
        'raw.githubusercontent.com',
        '/$repoOwner/$repoName/$branch/firmwares/hw1/$fileName',
      );

  /// Devuelve el directorio persistente `data` de la app para guardar firmwares.
  Future<Directory> getFirmwareDirectory() async {
    if (_firmwareDir != null) return _firmwareDir!;

    Directory baseDir;
    final resolver = _directoryResolver;
    if (resolver != null) {
      baseDir = await resolver();
    } else if (Platform.isAndroid) {
      try {
        final path = await _storageChannel.invokeMethod<String>('getFilesDir');
        if (path != null && path.isNotEmpty) {
          baseDir = Directory(path);
        } else {
          baseDir = Directory.systemTemp;
        }
      } catch (_) {
        baseDir = Directory.systemTemp;
      }
    } else {
      baseDir = Directory.systemTemp;
    }

    final dir = Directory('${baseDir.path}/firmwares/hw1');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _firmwareDir = dir;
    return dir;
  }

  /// Sincroniza los firmwares al iniciar la app (o cuando el usuario lo solicita).
  ///
  /// - Si los archivos ya están descargados y actualizados, no descarga nada.
  /// - Si hay una nueva versión en GitHub, borra los firmwares viejos y baja
  ///   los nuevos.
  Future<void> syncFirmwares({bool force = false}) async {
    if (_isSyncing) return;
    if (_hasCompletedInitialCheck && !force && isReady) return;

    _isSyncing = true;
    _isUpdatingFirmwares = false;
    _errorMessage = null;
    notifyListeners();

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);

    try {
      final dir = await getFirmwareDirectory();
      final localManifest = await _readLocalManifest(dir);
      _localVersion = localManifest?.version;

      FirmwareManifest? remoteManifest;
      try {
        remoteManifest = await _fetchRemoteManifest(client);
      } catch (e) {
        // Sin internet: verificar si ya contamos con los binarios locales.
        final cached = await _countLocalBinaries(dir, localManifest);
        _downloadedCount = cached;
        _totalCount = BlueRetroFirmwareBundle.allFileNames.length;
        if (!isReady) {
          _errorMessage = '$e';
        }
        return;
      }

      final expectedFiles = remoteManifest.files.isNotEmpty
          ? remoteManifest.files
          : <String, FirmwareFileMeta>{
              for (final name in BlueRetroFirmwareBundle.allFileNames)
                name: const FirmwareFileMeta(size: 0, sha256: ''),
            };

      _totalCount = expectedFiles.length;

      // ¿Hay una actualización de firmwares en GitHub?
      final hasUpdate = localManifest != null &&
          localManifest.needsFullRefreshFrom(remoteManifest);

      if (hasUpdate) {
        _isUpdatingFirmwares = true;
        _downloadedCount = 0;
        notifyListeners();
        await _wipeLocalFirmwares(dir);
      }

      // Determinar qué archivos faltan (o tienen tamaño distinto al esperado).
      final missing = <String>[];
      var alreadyPresent = 0;
      for (final entry in expectedFiles.entries) {
        final file = File('${dir.path}/${entry.key}');
        final exists = await file.exists();
        final expectedSize = entry.value.size;
        if (exists) {
          final actualSize = await file.length();
          if (actualSize > 0 &&
              (expectedSize == 0 || actualSize == expectedSize)) {
            alreadyPresent++;
            continue;
          }
        }
        missing.add(entry.key);
      }

      _downloadedCount = alreadyPresent;
      notifyListeners();

      if (missing.isEmpty) {
        await _writeLocalManifest(dir, remoteManifest);
        _localVersion = remoteManifest.version;
        _hasCompletedInitialCheck = true;
        return;
      }

      // Descargar únicamente los firmwares faltantes (o todos si hubo actualización).
      for (final fileName in missing) {
        _currentFileName = fileName;
        notifyListeners();
        await _downloadSingleFile(client, dir, fileName);
        _downloadedCount++;
        notifyListeners();
      }

      await _writeLocalManifest(dir, remoteManifest);
      _localVersion = remoteManifest.version;
      _currentFileName = null;
      _hasCompletedInitialCheck = true;
    } catch (e) {
      _errorMessage = '$e';
    } finally {
      client.close(force: true);
      _isSyncing = false;
      _isUpdatingFirmwares = false;
      _currentFileName = null;
      notifyListeners();
    }
  }

  /// Carga un binario desde la carpeta `data` local; si todavía no fue
  /// descargado, lo descarga al momento y lo guarda en `data`.
  Future<Uint8List> loadFirmwareBytes(String fileName) async {
    final dir = await getFirmwareDirectory();
    final file = File('${dir.path}/$fileName');
    if (await file.exists() && await file.length() > 0) {
      return file.readAsBytes();
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      await _downloadSingleFile(client, dir, fileName);
      return await file.readAsBytes();
    } finally {
      client.close(force: true);
    }
  }

  /// Devuelve el tamaño en bytes del archivo descargado en `data`, o `null`.
  Future<int?> getLocalFileSize(String fileName) async {
    final dir = await getFirmwareDirectory();
    final file = File('${dir.path}/$fileName');
    if (await file.exists()) {
      final len = await file.length();
      return len > 0 ? len : null;
    }
    return null;
  }

  Future<FirmwareManifest?> _readLocalManifest(Directory dir) async {
    final file = File('${dir.path}/manifest.json');
    if (!await file.exists()) return null;
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return FirmwareManifest.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }

  Future<void> _writeLocalManifest(
    Directory dir,
    FirmwareManifest manifest,
  ) async {
    final file = File('${dir.path}/manifest.json');
    await file.writeAsString(jsonEncode(manifest.toJson()));
  }

  Future<void> _wipeLocalFirmwares(Directory dir) async {
    if (!await dir.exists()) return;
    await for (final entity in dir.list()) {
      if (entity is File) {
        try {
          await entity.delete();
        } catch (_) {}
      }
    }
  }

  Future<int> _countLocalBinaries(
    Directory dir,
    FirmwareManifest? manifest,
  ) async {
    var count = 0;
    final names = manifest != null && manifest.files.isNotEmpty
        ? manifest.files.keys
        : BlueRetroFirmwareBundle.allFileNames;
    for (final name in names) {
      final file = File('${dir.path}/$name');
      if (await file.exists() && await file.length() > 0) {
        count++;
      }
    }
    return count;
  }

  Future<FirmwareManifest> _fetchRemoteManifest(HttpClient client) async {
    final req = await client.getUrl(manifestUri);
    req.headers.set(HttpHeaders.userAgentHeader, 'HiZBlue-App');
    req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final res = await req.close().timeout(const Duration(seconds: 15));
    if (res.statusCode != HttpStatus.ok) {
      throw HttpException(
        'HTTP ${res.statusCode} al descargar manifest.json',
        uri: manifestUri,
      );
    }
    final body = await res.transform(utf8.decoder).join();
    final json = jsonDecode(body);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('manifest.json inválido');
    }
    return FirmwareManifest.fromJson(json);
  }

  Future<void> _downloadSingleFile(
    HttpClient client,
    Directory dir,
    String fileName,
  ) async {
    final uri = fileUri(fileName);
    final req = await client.getUrl(uri);
    req.headers.set(HttpHeaders.userAgentHeader, 'HiZBlue-App');
    final res = await req.close().timeout(const Duration(seconds: 45));
    if (res.statusCode != HttpStatus.ok) {
      throw HttpException(
        'HTTP ${res.statusCode} al descargar $fileName',
        uri: uri,
      );
    }

    final tmpFile = File('${dir.path}/$fileName.part');
    final finalFile = File('${dir.path}/$fileName');
    final sink = tmpFile.openWrite();
    try {
      await for (final chunk in res) {
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();
      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await tmpFile.rename(finalFile.path);
    } catch (_) {
      await sink.close();
      if (await tmpFile.exists()) {
        await tmpFile.delete();
      }
      rethrow;
    }
  }
}
