import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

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
  static final Guid _cfgCmdGuid = Guid(BlueRetroUuids.cfgCmdCharUuid);

  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _portCtrlChar;
  BluetoothCharacteristic? _cfgCmdChar;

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
      _connectedDevice != null &&
      _connectedDevice!.isConnected &&
      _portCtrlChar != null;
  bool get supportsPortControl => _portCtrlChar != null;
  bool get supportsCfgCommands => _cfgCmdChar != null;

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

  /// Conecta al adaptador [device], descubre el servicio GATT de BlueRetro,
  /// habilita notificaciones (`CCCD 0x2902`) y prepara las características.
  Future<void> connect(BluetoothDevice device) async {
    await stopScan();
    await disconnect(clearDevice: false);

    _connectedDevice = device;

    _connStateSub = device.connectionState.listen((state) {
      _connectionController.add(state);
      if (state == BluetoothConnectionState.disconnected) {
        _clearCharacteristics();
      }
    });

    await device.connect(
      timeout: const Duration(seconds: 15),
      autoConnect: false,
    );

    if (Platform.isAndroid) {
      try {
        await device.requestMtu(247);
      } catch (_) {
        // BlueRetro negocia MTU automáticamente; continuar aunque falle.
      }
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

    for (final c in brService.characteristics) {
      if (c.characteristicUuid == _portCtrlGuid) {
        _portCtrlChar = c;
      } else if (c.characteristicUuid == _cfgCmdGuid) {
        _cfgCmdChar = c;
      }
    }

    if (_portCtrlChar == null) {
      await disconnect();
      throw StateError(
        'El adaptador no expone la característica de Control de Puertos (${BlueRetroUuids.portControlCharUuid}). '
        'Verifica que tenga flasheado el firmware BlueRetro modificado.',
      );
    }

    // Suscribirse a notificaciones (escribe 0x0001 en el CCCD 0x2902 del ESP32).
    if (_portCtrlChar!.properties.notify) {
      _notifySub = _portCtrlChar!.onValueReceived.listen((raw) {
        final frame = BlueRetroFrame.tryDecode(raw);
        if (frame != null) {
          _frameController.add(frame);
        }
      });
      await _portCtrlChar!.setNotifyValue(true);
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
    _cfgCmdChar = null;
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

  BluetoothCharacteristic _requirePortCtrlChar() {
    final char = _portCtrlChar;
    if (char == null || !isConnected) {
      throw StateError('No hay ningún adaptador BlueRetro conectado.');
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
