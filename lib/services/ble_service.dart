import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/blueretro_config.dart';
import '../models/blueretro_protocol.dart';

/// Servicio de bajo nivel BLE usando `flutter_blue_plus`.
///
/// Gestiona permisos Android/iOS, escaneo filtrado por el servicio GATT de
/// BlueRetro, conexión, suscripción CCCD (`NOTIFY`), envío secuencial de tramas
/// de 4 bytes, lectura de versión de firmware y reinicio remoto del ESP32.
class BlueRetroBleService {
  static final Guid _serviceGuid = Guid(BlueRetroUuids.serviceUuid);
  static final Guid _legacyAdvGuid = Guid(BlueRetroUuids.legacyAdvServiceUuid);
  static final Guid _portCtrlGuid = Guid(BlueRetroUuids.portControlCharUuid);
  static final Guid _globalCfgGuid = Guid(BlueRetroUuids.globalCfgCharUuid);
  static final Guid _outCfgCtrlGuid = Guid(BlueRetroUuids.outCfgCtrlCharUuid);
  static final Guid _outCfgDataGuid = Guid(BlueRetroUuids.outCfgDataCharUuid);
  static final Guid _inCfgCtrlGuid = Guid(BlueRetroUuids.inCfgCtrlCharUuid);
  static final Guid _inCfgDataGuid = Guid(BlueRetroUuids.inCfgDataCharUuid);
  static final Guid _cfgCmdGuid = Guid(BlueRetroUuids.cfgCmdCharUuid);
  static final Guid _otaDataGuid = Guid(BlueRetroUuids.otaDataCharUuid);

  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _portCtrlChar;
  BluetoothCharacteristic? _globalCfgChar;
  BluetoothCharacteristic? _outCfgCtrlChar;
  BluetoothCharacteristic? _outCfgDataChar;
  BluetoothCharacteristic? _inCfgCtrlChar;
  BluetoothCharacteristic? _inCfgDataChar;
  BluetoothCharacteristic? _cfgCmdChar;
  BluetoothCharacteristic? _otaDataChar;
  bool _isConnecting = false;

  StreamSubscription<List<int>>? _notifySub;
  StreamSubscription<BluetoothConnectionState>? _connStateSub;

  final _frameController = StreamController<BlueRetroFrame>.broadcast();
  final _connectionController =
      StreamController<BluetoothConnectionState>.broadcast();

  /// Cola simple para serializar operaciones GATT y evitar colisiones en Android/iOS.
  Future<void> _gattQueue = Future<void>.value();

  Stream<BlueRetroFrame> get onFrameReceived => _frameController.stream;
  Stream<BluetoothConnectionState> get onConnectionStateChanged =>
      _connectionController.stream;
  Stream<BluetoothAdapterState> get adapterState =>
      FlutterBluePlus.adapterState;
  Stream<List<ScanResult>> get scanResults => FlutterBluePlus.scanResults;
  Stream<bool> get isScanning => FlutterBluePlus.isScanning;

  BluetoothDevice? get connectedDevice => _connectedDevice;
  bool get isConnected =>
      (_connectedDevice?.isConnected ?? false) &&
      (_portCtrlChar != null || _otaDataChar != null);
  bool get supportsPortControl =>
      (_connectedDevice?.isConnected ?? false) && _portCtrlChar != null;
  bool get supportsCfgCommands =>
      (_connectedDevice?.isConnected ?? false) && _cfgCmdChar != null;
  bool get supportsBleOta =>
      (_connectedDevice?.isConnected ?? false) &&
      _cfgCmdChar != null &&
      _otaDataChar != null;
  bool get supportsControllerEditor =>
      (_connectedDevice?.isConnected ?? false) &&
      _outCfgCtrlChar != null &&
      _outCfgDataChar != null &&
      _inCfgCtrlChar != null &&
      _inCfgDataChar != null;

  /// Solicita los permisos BLE necesarios según plataforma (Android 12+, Android <=11, iOS).
  Future<bool> ensurePermissions() async {
    if (Platform.isAndroid) {
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();

      final scanOk = statuses[Permission.bluetoothScan]?.isGranted ?? false;
      final connectOk =
          statuses[Permission.bluetoothConnect]?.isGranted ?? false;
      final locOk = statuses[Permission.locationWhenInUse]?.isGranted ?? false;

      // En Android 12+ bastan bluetoothScan + bluetoothConnect;
      // en Android <=11 es requerido locationWhenInUse.
      return (scanOk && connectOk) || locOk;
    }

    if (Platform.isIOS) {
      final status = await Permission.bluetooth.request();
      return status.isGranted || status.isLimited;
    }

    return true;
  }

  /// Verifica que el adaptador Bluetooth esté encendido (en Android ofrece encenderlo).
  Future<bool> ensureBluetoothOn() async {
    final supported = await FlutterBluePlus.isSupported;
    if (!supported) {
      return false;
    }

    var state = FlutterBluePlus.adapterStateNow;
    if (state == BluetoothAdapterState.unknown) {
      state = await FlutterBluePlus.adapterState
          .firstWhere((s) => s != BluetoothAdapterState.unknown)
          .timeout(
            const Duration(seconds: 3),
            onTimeout: () => BluetoothAdapterState.unknown,
          );
    }

    if (state != BluetoothAdapterState.on && Platform.isAndroid) {
      try {
        await FlutterBluePlus.turnOn();
        state = await FlutterBluePlus.adapterState
            .firstWhere((s) => s == BluetoothAdapterState.on)
            .timeout(
              const Duration(seconds: 5),
              onTimeout: () => FlutterBluePlus.adapterStateNow,
            );
      } catch (_) {
        return false;
      }
    }

    return state == BluetoothAdapterState.on;
  }

  /// Inicia el escaneo BLE filtrando por el servicio GATT específico de BlueRetro.
  ///
  /// Si [strictServiceFilter] es `true` (valor por defecto), solo devuelve
  /// dispositivos que anuncien el servicio BlueRetro (`56830f56-...-9a00` o su
  /// variante heredada `00830f56-...-9a56`).
  Future<void> startScan({
    Duration timeout = const Duration(seconds: 12),
    bool strictServiceFilter = true,
  }) async {
    await stopScan();
    await FlutterBluePlus.startScan(
      withServices: strictServiceFilter
          ? <Guid>[_serviceGuid, _legacyAdvGuid]
          : const <Guid>[],
      timeout: timeout,
      androidUsesFineLocation: false,
    );
  }

  Future<void> stopScan() async {
    if (FlutterBluePlus.isScanningNow) {
      await FlutterBluePlus.stopScan();
    }
  }

  /// Conecta al adaptador [device] con reintentos ante errores transitorios de
  /// Android (GATT 133 / fbp-code 6), descubre el servicio GATT de BlueRetro,
  /// limpia caché GATT obsoleta y habilita notificaciones (`CCCD 0x2902`).
  Future<void> connect(BluetoothDevice device) async {
    _isConnecting = true;
    try {
      final wasScanning = FlutterBluePlus.isScanningNow;
      await stopScan();
      final hadPrevDevice = _connectedDevice != null;
      await disconnect(clearDevice: false);

      // En Android, esperar brevemente tras stopScan/disconnect evita el error GATT 133.
      if (Platform.isAndroid && (wasScanning || hadPrevDevice)) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }

      _connectedDevice = device;

      // Conectar con `mtu: null` para evitar que flutter_blue_plus falle dentro
      // de connect() con `requestMtu | fbp-code: 6 | Device is disconnected`.
      // Reintentar hasta 3 veces ante errores transitorios GATT 133 / desconexión
      // (frecuentes en ESP32 cuando BlueRetro está haciendo inquiry BT Classic).
      const maxAttempts = 3;
      Object? lastError;
      for (var attempt = 1; attempt <= maxAttempts; attempt++) {
        try {
          await device.connect(
            timeout: const Duration(seconds: 15),
            autoConnect: false,
            mtu: null,
          );
          lastError = null;
          break;
        } catch (e) {
          lastError = e;
          try {
            await device.disconnect();
          } catch (_) {}
          if (attempt < maxAttempts) {
            await Future<void>.delayed(
              Duration(milliseconds: 500 * attempt),
            );
          }
        }
      }

      if (lastError != null) {
        _connectedDevice = null;
        throw lastError;
      }

      // Dar tiempo al enlace BLE del ESP32 para estabilizarse antes de descubrir servicios.
      await Future<void>.delayed(const Duration(milliseconds: 350));

      if (!device.isConnected) {
        _connectedDevice = null;
        throw StateError(
          'El adaptador BlueRetro se desconectó inmediatamente tras establecer el enlace. Intenta de nuevo.',
        );
      }

      // En Android, limpiar caché GATT por si el teléfono cacheó el firmware stock sin ...9a0d,
      // y negociar MTU seguro sin abortar la conexión si falla.
      if (Platform.isAndroid) {
        try {
          await device.clearGattCache();
        } catch (_) {}
        if (device.isConnected) {
          try {
            await device.requestMtu(185);
          } catch (_) {
            // Nuestro protocolo solo usa 4 bytes; el MTU por defecto (23) es suficiente.
          }
        }
      }

      if (!device.isConnected) {
        _connectedDevice = null;
        throw StateError(
          'Se perdió la conexión con el adaptador antes de descubrir los servicios GATT.',
        );
      }

      final services = await device.discoverServices();
      BluetoothService? brService;
      for (final s in services) {
        if (s.serviceUuid == _serviceGuid) {
          brService = s;
          break;
        }
      }

      if (brService == null) {
        await disconnect();
        throw StateError(
          'Servicio GATT de BlueRetro (${BlueRetroUuids.serviceUuid}) no encontrado en este dispositivo.',
        );
      }

      BluetoothCharacteristic? portCtrlChar;
      BluetoothCharacteristic? globalCfgChar;
      BluetoothCharacteristic? outCfgCtrlChar;
      BluetoothCharacteristic? outCfgDataChar;
      BluetoothCharacteristic? inCfgCtrlChar;
      BluetoothCharacteristic? inCfgDataChar;
      BluetoothCharacteristic? cfgCmdChar;
      BluetoothCharacteristic? otaDataChar;
      for (final c in brService.characteristics) {
        if (c.characteristicUuid == _portCtrlGuid) {
          portCtrlChar = c;
        } else if (c.characteristicUuid == _globalCfgGuid) {
          globalCfgChar = c;
        } else if (c.characteristicUuid == _outCfgCtrlGuid) {
          outCfgCtrlChar = c;
        } else if (c.characteristicUuid == _outCfgDataGuid) {
          outCfgDataChar = c;
        } else if (c.characteristicUuid == _inCfgCtrlGuid) {
          inCfgCtrlChar = c;
        } else if (c.characteristicUuid == _inCfgDataGuid) {
          inCfgDataChar = c;
        } else if (c.characteristicUuid == _cfgCmdGuid) {
          cfgCmdChar = c;
        } else if (c.characteristicUuid == _otaDataGuid) {
          otaDataChar = c;
        }
      }

      if (portCtrlChar == null && otaDataChar == null) {
        await disconnect();
        throw StateError(
          'El adaptador no expone las características esperadas de BlueRetro.',
        );
      }

      _portCtrlChar = portCtrlChar;
      _globalCfgChar = globalCfgChar;
      _outCfgCtrlChar = outCfgCtrlChar;
      _outCfgDataChar = outCfgDataChar;
      _inCfgCtrlChar = inCfgCtrlChar;
      _inCfgDataChar = inCfgDataChar;
      _cfgCmdChar = cfgCmdChar;
      _otaDataChar = otaDataChar;

      // Suscribirse a notificaciones (CCCD 0x2902) si el adaptador tiene la
      // característica modificada de control de puertos. Si es un BlueRetro stock
      // (sin ...9a0d), igual se permite la conexión para flashearlo vía BLE OTA.
      if (portCtrlChar != null &&
          portCtrlChar.properties.notify &&
          device.isConnected) {
        _notifySub = portCtrlChar.onValueReceived.listen((raw) {
          final frame = BlueRetroFrame.tryDecode(raw);
          if (frame != null) {
            _frameController.add(frame);
          }
        });
        try {
          await portCtrlChar.setNotifyValue(true);
        } catch (_) {
          // Si falla la suscripción CCCD, la app sigue funcionando con WRITE + READ.
        }
      }

      // Escuchar desconexiones reales SOLO después de completar el enlace,
      // ignorando eventos iniciales/transitorios durante _isConnecting.
      var seenConnected = device.isConnected;
      _connStateSub = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.connected) {
          seenConnected = true;
        }
        if (_isConnecting) {
          return;
        }
        if (state == BluetoothConnectionState.disconnected && seenConnected) {
          _clearCharacteristics();
          _connectionController.add(state);
        } else if (state == BluetoothConnectionState.connected) {
          _connectionController.add(state);
        }
      });
    } finally {
      _isConnecting = false;
    }
  }

  /// Reconecta directamente usando un ID MAC/UUID guardado previamente.
  Future<void> reconnectById(String remoteId) async {
    final device = BluetoothDevice.fromId(remoteId);
    await connect(device);
  }

  Future<void> disconnect({bool clearDevice = true}) async {
    await _notifySub?.cancel();
    _notifySub = null;
    await _connStateSub?.cancel();
    _connStateSub = null;

    final dev = _connectedDevice;
    _clearCharacteristics();
    if (clearDevice) {
      _connectedDevice = null;
    }

    if (dev != null) {
      try {
        await dev.disconnect();
      } catch (_) {}
    }
  }

  void _clearCharacteristics() {
    _portCtrlChar = null;
    _globalCfgChar = null;
    _outCfgCtrlChar = null;
    _outCfgDataChar = null;
    _inCfgCtrlChar = null;
    _inCfgDataChar = null;
    _cfgCmdChar = null;
    _otaDataChar = null;
  }

  /// Envía la trama de 4 bytes `[0x02, puerto, estado, preajuste]` al ESP32.
  Future<BlueRetroFrame> sendPortConfig({
    required int portIndex,
    required PortMode mode,
    required MappingPreset preset,
  }) {
    return _enqueue<BlueRetroFrame>(() async {
      final char = _requirePortCtrlChar();
      final payload = BlueRetroFrame.encodeSetPort(
        portIndex: portIndex,
        mode: mode,
        preset: preset,
      );

      final preferWithoutRsp =
          !char.properties.write && char.properties.writeWithoutResponse;

      await char.write(payload, withoutResponse: preferWithoutRsp);

      return BlueRetroFrame(
        command: PortCtrlCmd.setPort,
        portIndex: portIndex,
        mode: mode,
        preset: preset,
      );
    });
  }

  /// Consulta el estado actual de un puerto `[0x01, puerto, 0x00, 0x00]`.
  /// Espera notificación o realiza `read()` automático como respaldo.
  Future<BlueRetroFrame?> queryPortStatus(int portIndex) {
    return _enqueue<BlueRetroFrame?>(() async {
      final char = _requirePortCtrlChar();
      final completer = Completer<BlueRetroFrame?>();
      late final StreamSubscription<BlueRetroFrame> sub;

      sub = onFrameReceived.listen((frame) {
        if (frame.portIndex == portIndex && !completer.isCompleted) {
          completer.complete(frame);
        }
      });

      try {
        final req = BlueRetroFrame.encodeGetStatus(portIndex);
        final preferWithoutRsp =
            !char.properties.write && char.properties.writeWithoutResponse;
        await char.write(req, withoutResponse: preferWithoutRsp);

        final notified = await completer.future.timeout(
          const Duration(milliseconds: 250),
          onTimeout: () => null,
        );
        if (notified != null) {
          return notified;
        }

        // Respaldo vía GATT READ directo si la notificación no llegó a tiempo.
        if (char.properties.read) {
          final raw = await char.read();
          return BlueRetroFrame.tryDecode(raw);
        }
        return null;
      } finally {
        await sub.cancel();
      }
    });
  }

  /// Consulta secuencialmente el estado de los 4 puertos (P1..P4) desde el ESP32.
  Future<List<BlueRetroFrame>> queryAllPorts() async {
    final results = <BlueRetroFrame>[];
    for (var i = 0; i < PortCtrlCmd.maxPorts; i++) {
      final frame = await queryPortStatus(i);
      if (frame != null) {
        results.add(frame);
      }
    }
    return results;
  }

  /// Lee la versión de firmware del adaptador usando `BR_CFG_CMD` (`0x02`).
  Future<String?> readFirmwareVersion() {
    return _enqueue<String?>(() async {
      final char = _cfgCmdChar;
      if (char == null) {
        return null;
      }
      await char.write(<int>[BlueRetroUuids.cfgCmdGetFwVer],
          withoutResponse: false);
      final raw = await char.read();
      return _decodeNullTerminatedAscii(raw);
    });
  }

  /// Lee el nombre del proyecto/firmware usando `BR_CFG_CMD` (`0x07`).
  Future<String?> readFirmwareName() {
    return _enqueue<String?>(() async {
      final char = _cfgCmdChar;
      if (char == null) {
        return null;
      }
      await char.write(<int>[BlueRetroUuids.cfgCmdGetFwName],
          withoutResponse: false);
      final raw = await char.read();
      return _decodeNullTerminatedAscii(raw);
    });
  }

  /// Envía comando de reinicio del ESP32 (`CFG_CMD_SYS_RESET = 0x38`).
  Future<void> resetAdapter() {
    return _enqueue<void>(() async {
      final char = _cfgCmdChar;
      if (char == null) {
        throw StateError('Característica de comandos del sistema no disponible.');
      }
      await char.write(<int>[BlueRetroUuids.cfgCmdSysReset],
          withoutResponse: false);
    });
  }

  /// Restablece el adaptador BlueRetro de fábrica (`CFG_CMD_SYS_FACTORY = 0x39`),
  /// borrando configuraciones guardadas, perfiles y mandos emparejados.
  Future<void> factoryResetAdapter() {
    return _enqueue<void>(() async {
      final char = _cfgCmdChar;
      if (char == null) {
        throw StateError('Característica de comandos del sistema no disponible.');
      }
      await char.write(<int>[BlueRetroUuids.cfgCmdSysFactory],
          withoutResponse: false);
    });
  }

  /// Lee la configuración global (`BR_GLBL_CFG`, 4 bytes).
  Future<BlueRetroGlobalConfig> readGlobalConfig() {
    return _enqueue<BlueRetroGlobalConfig>(() async {
      final char = _globalCfgChar;
      if (char == null) {
        throw StateError('Configuración global BLE no disponible.');
      }
      final raw = await char.read();
      return BlueRetroGlobalConfig.decode(raw);
    });
  }

  /// Guarda la configuración global (`BR_GLBL_CFG`, 4 bytes).
  Future<void> writeGlobalConfig(BlueRetroGlobalConfig cfg) {
    return _enqueue<void>(() async {
      final char = _globalCfgChar;
      if (char == null) {
        throw StateError('Configuración global BLE no disponible.');
      }
      await char.write(cfg.encode(), withoutResponse: false);
    });
  }

  /// Lee `out_cfg[portIndex]` (modo de mando + accesorio Rumble/Memory Pak).
  Future<BlueRetroOutputConfig> readOutputConfig(int portIndex) {
    return _enqueue<BlueRetroOutputConfig>(() async {
      final ctrl = _outCfgCtrlChar;
      final data = _outCfgDataChar;
      if (ctrl == null || data == null) {
        throw StateError('Configuración de salida BLE no disponible.');
      }
      await ctrl.write(
        <int>[portIndex & 0xFF, (portIndex >> 8) & 0xFF],
        withoutResponse: false,
      );
      final raw = await data.read();
      return BlueRetroOutputConfig.decode(raw);
    });
  }

  /// Guarda `out_cfg[portIndex]` (modo de mando + accesorio Rumble/Memory Pak).
  Future<void> writeOutputConfig(int portIndex, BlueRetroOutputConfig cfg) {
    return _enqueue<void>(() async {
      final ctrl = _outCfgCtrlChar;
      final data = _outCfgDataChar;
      if (ctrl == null || data == null) {
        throw StateError('Configuración de salida BLE no disponible.');
      }
      await ctrl.write(
        <int>[portIndex & 0xFF, (portIndex >> 8) & 0xFF],
        withoutResponse: false,
      );
      await data.write(cfg.encode(), withoutResponse: false);
    });
  }

  /// Lee `in_cfg[portIndex]` (mapeo de botones, joysticks y gatillos) por bloques.
  Future<BlueRetroInputConfig> readInputConfig(int portIndex) {
    return _enqueue<BlueRetroInputConfig>(() async {
      final ctrl = _inCfgCtrlChar;
      final data = _inCfgDataChar;
      if (ctrl == null || data == null) {
        throw StateError('Configuración de controles BLE no disponible.');
      }

      final buffer = <int>[];
      var offset = 0;
      int? expectedLen;

      // Seguridad: como máximo ~1027 bytes (3 + 128*8).
      for (var iter = 0; iter < 64; iter++) {
        await ctrl.write(
          <int>[
            portIndex & 0xFF,
            (portIndex >> 8) & 0xFF,
            offset & 0xFF,
            (offset >> 8) & 0xFF,
          ],
          withoutResponse: false,
        );
        final chunk = await data.read();
        if (chunk.isEmpty) {
          break;
        }
        buffer.addAll(chunk);
        offset = buffer.length;

        if (expectedLen == null && buffer.length >= 3) {
          final mapSize = buffer[2].clamp(0, BrPadBtn.maxMappings);
          expectedLen = 3 + mapSize * 8;
        }
        if (expectedLen != null && buffer.length >= expectedLen) {
          break;
        }
      }

      return BlueRetroInputConfig.decode(buffer);
    });
  }

  /// Escribe `in_cfg[portIndex]` en bloques seguros según MTU y guarda en ESP32.
  Future<void> writeInputConfig(int portIndex, BlueRetroInputConfig cfg) {
    return _enqueue<void>(() async {
      final device = _connectedDevice;
      final ctrl = _inCfgCtrlChar;
      final data = _inCfgDataChar;
      if (device == null || !device.isConnected || ctrl == null || data == null) {
        throw StateError('Configuración de controles BLE no disponible.');
      }

      final bytes = cfg.encode();
      final negotiatedMtu = device.mtuNow;
      final chunkSize = (negotiatedMtu > 23)
          ? (negotiatedMtu - 3).clamp(20, 240)
          : 20;

      var offset = 0;
      while (offset < bytes.length) {
        final end =
            (offset + chunkSize > bytes.length) ? bytes.length : offset + chunkSize;
        await ctrl.write(
          <int>[
            portIndex & 0xFF,
            (portIndex >> 8) & 0xFF,
            offset & 0xFF,
            (offset >> 8) & 0xFF,
          ],
          withoutResponse: false,
        );
        await data.write(bytes.sublist(offset, end), withoutResponse: false);
        offset = end;
      }
    });
  }

  /// Actualiza el firmware de BlueRetro de forma inalámbrica mediante el
  /// protocolo BLE OTA nativo de BlueRetro (`0xA5` -> `...9a08` -> `0x5A`).
  Future<void> flashFirmwareOta({
    required List<int> firmwareBytes,
    required void Function(double progress, String status) onProgress,
    bool Function()? isCancelled,
  }) {
    return _enqueue<void>(() async {
      final device = _connectedDevice;
      final cfgChar = _cfgCmdChar;
      final otaChar = _otaDataChar;

      if (device == null || !device.isConnected || cfgChar == null || otaChar == null) {
        throw StateError(
          'Conecta primero un adaptador BlueRetro por BLE para usar la actualización OTA.',
        );
      }

      onProgress(0.0, 'Iniciando sesión OTA en el ESP32...');
      await cfgChar.write(
        <int>[BlueRetroUuids.cfgCmdOtaStart],
        withoutResponse: false,
      );
      await Future<void>.delayed(const Duration(milliseconds: 250));

      final negotiatedMtu = device.mtuNow;
      final chunkSize = (negotiatedMtu > 23)
          ? (negotiatedMtu - 3).clamp(20, 240)
          : 20;

      final total = firmwareBytes.length;
      var offset = 0;
      var abortedSent = false;

      try {
        while (offset < total) {
          if (isCancelled?.call() ?? false) {
            onProgress(offset / total, 'Cancelando OTA...');
            abortedSent = true;
            await cfgChar.write(
              <int>[BlueRetroUuids.cfgCmdOtaAbort],
              withoutResponse: false,
            );
            throw StateError('Actualización OTA cancelada por el usuario.');
          }

          if (!device.isConnected) {
            throw StateError('Se perdió la conexión BLE durante el flasheo OTA.');
          }

          final end = (offset + chunkSize > total) ? total : offset + chunkSize;
          final chunk = firmwareBytes.sublist(offset, end);

          await otaChar.write(chunk, withoutResponse: false);
          offset = end;

          final pct = offset / total;
          final kbSent = (offset / 1024).toStringAsFixed(0);
          final kbTotal = (total / 1024).toStringAsFixed(0);
          onProgress(
            pct,
            'Enviando firmware por BLE: $kbSent / $kbTotal KB (${(pct * 100).toStringAsFixed(0)}%)',
          );
        }

        onProgress(0.99, 'Finalizando OTA y reiniciando ESP32...');
        await cfgChar.write(
          <int>[BlueRetroUuids.cfgCmdOtaEnd],
          withoutResponse: false,
        );
        onProgress(1.0, '¡Firmware actualizado! El ESP32 se está reiniciando.');
      } catch (e) {
        if (!abortedSent && device.isConnected) {
          try {
            await cfgChar.write(
              <int>[BlueRetroUuids.cfgCmdOtaAbort],
              withoutResponse: false,
            );
          } catch (_) {}
        }
        rethrow;
      }
    });
  }

  BluetoothCharacteristic _requirePortCtrlChar() {
    final char = _portCtrlChar;
    if (char == null || !supportsPortControl) {
      throw StateError(
        'El adaptador conectado no tiene el firmware modificado con control de puertos.',
      );
    }
    return char;
  }

  String _decodeNullTerminatedAscii(List<int> raw) {
    final zeroIdx = raw.indexOf(0);
    final slice = zeroIdx >= 0 ? raw.sublist(0, zeroIdx) : raw;
    return utf8.decode(slice, allowMalformed: true).trim();
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _gattQueue = _gattQueue.then((_) async {
      try {
        final result = await action();
        completer.complete(result);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<void> dispose() async {
    await disconnect();
    await _frameController.close();
    await _connectionController.close();
  }
}
