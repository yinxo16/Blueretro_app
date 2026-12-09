import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../models/blueretro_config.dart';
import '../models/blueretro_protocol.dart';
import '../services/ble_service.dart';
import '../services/profile_storage.dart';

enum BleUiConnectionStatus {
  disconnected,
  scanning,
  connecting,
  syncing,
  connected,
}

/// Estado global de la aplicación BlueRetro Controller.
///
/// Sincroniza el estado de conexión BLE, los 4 puertos (P1–P4), notificaciones
/// en vivo desde el ESP32, información del firmware y perfiles favoritos.
class BlueRetroProvider extends ChangeNotifier {
  BlueRetroProvider({
    BlueRetroBleService? bleService,
    ProfileStorage? storage,
  })  : _ble = bleService ?? BlueRetroBleService(),
        _storage = storage ?? ProfileStorage() {
    _init();
  }

  final BlueRetroBleService _ble;
  final ProfileStorage _storage;

  final List<PortConfig> _ports = List<PortConfig>.generate(
    PortCtrlCmd.maxPorts,
    (i) => PortConfig(portIndex: i),
  );

  List<ScanResult> _scanResults = const [];
  List<SavedPortProfile> _savedProfiles = const [];

  BleUiConnectionStatus _connectionStatus = BleUiConnectionStatus.disconnected;
  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;
  bool _isScanning = false;
  bool _strictServiceFilter = true;
  bool _autoReconnect = true;
  bool _manualDisconnect = false;

  String? _connectedDeviceName;
  String? _connectedDeviceId;
  String? _lastDeviceId;
  String? _lastDeviceName;
  String? _firmwareVersion;
  String? _firmwareName;
  String? _lastFrameLog;
  String? _errorMessage;

  final Set<int> _busyPorts = <int>{};

  StreamSubscription<BluetoothAdapterState>? _adapterSub;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<bool>? _isScanningSub;
  StreamSubscription<BlueRetroFrame>? _frameSub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  Timer? _reconnectTimer;

  List<PortConfig> get ports => List.unmodifiable(_ports);
  List<ScanResult> get scanResults => _scanResults;
  List<SavedPortProfile> get savedProfiles => List.unmodifiable(_savedProfiles);

  BleUiConnectionStatus get connectionStatus => _connectionStatus;
  BluetoothAdapterState get adapterState => _adapterState;
  bool get isScanning => _isScanning;
  bool get isConnected => _connectionStatus == BleUiConnectionStatus.connected;
  bool get isBusyConnecting =>
      _connectionStatus == BleUiConnectionStatus.connecting ||
      _connectionStatus == BleUiConnectionStatus.syncing;
  bool get strictServiceFilter => _strictServiceFilter;
  bool get autoReconnect => _autoReconnect;
  bool get canResetAdapter => isConnected && _ble.supportsCfgCommands;
  bool get supportsPortControl => isConnected && _ble.supportsPortControl;
  bool get supportsBleOta => isConnected && _ble.supportsBleOta;
  bool get supportsControllerEditor =>
      isConnected && _ble.supportsControllerEditor;

  String? get connectedDeviceName => _connectedDeviceName;
  String? get connectedDeviceId => _connectedDeviceId;
  String? get lastDeviceId => _lastDeviceId;
  String? get lastDeviceName => _lastDeviceName;
  String? get firmwareVersion => _firmwareVersion;
  String? get firmwareName => _firmwareName;
  String? get lastFrameLog => _lastFrameLog;
  String? get errorMessage => _errorMessage;

  bool isPortBusy(int portIndex) => _busyPorts.contains(portIndex);

  Future<void> _init() async {
    _savedProfiles = await _storage.loadProfiles();
    _autoReconnect = await _storage.loadAutoReconnect();
    final last = await _storage.loadLastDevice();
    _lastDeviceId = last.id;
    _lastDeviceName = last.name;
    notifyListeners();

    _adapterSub = _ble.adapterState.listen((state) {
      _adapterState = state;
      if (state != BluetoothAdapterState.on && isConnected) {
        _handleDisconnected();
      }
      notifyListeners();
    });

    _scanSub = _ble.scanResults.listen((results) {
      // Ordenar por intensidad de señal (RSSI más fuerte primero).
      final sorted = List<ScanResult>.from(results)
        ..sort((a, b) => b.rssi.compareTo(a.rssi));
      _scanResults = sorted;
      notifyListeners();
    });

    _isScanningSub = _ble.isScanning.listen((scanning) {
      _isScanning = scanning;
      if (!scanning && _connectionStatus == BleUiConnectionStatus.scanning) {
        _connectionStatus = _ble.isConnected
            ? BleUiConnectionStatus.connected
            : BleUiConnectionStatus.disconnected;
      }
      notifyListeners();
    });

    _frameSub = _ble.onFrameReceived.listen((frame) {
      _applyFrameToState(frame);
      _lastFrameLog = 'RX [${frame.toHexString()}]';
      notifyListeners();
    });

    _connSub = _ble.onConnectionStateChanged.listen((state) {
      if (state == BluetoothConnectionState.disconnected) {
        _handleDisconnected();
      }
    });
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  void setStrictServiceFilter(bool value) {
    _strictServiceFilter = value;
    notifyListeners();
  }

  Future<void> setAutoReconnect(bool value) async {
    _autoReconnect = value;
    await _storage.saveAutoReconnect(value);
    if (!value) {
      _reconnectTimer?.cancel();
    }
    notifyListeners();
  }

  Future<void> startScan() async {
    _errorMessage = null;
    final hasPerms = await _ble.ensurePermissions();
    if (!hasPerms) {
      _errorMessage =
          'Se requieren permisos de Bluetooth (y Ubicación en Android <=11) para escanear adaptadores BlueRetro.';
      notifyListeners();
      return;
    }

    final btOn = await _ble.ensureBluetoothOn();
    if (!btOn) {
      _errorMessage = 'Activa el Bluetooth en tu dispositivo para continuar.';
      notifyListeners();
      return;
    }

    _scanResults = const [];
    if (!isConnected) {
      _connectionStatus = BleUiConnectionStatus.scanning;
    }
    notifyListeners();

    try {
      await _ble.startScan(strictServiceFilter: _strictServiceFilter);
    } catch (e) {
      _errorMessage = 'Error al iniciar escaneo BLE: $e';
      if (!isConnected) {
        _connectionStatus = BleUiConnectionStatus.disconnected;
      }
      notifyListeners();
    }
  }

  Future<void> stopScan() async {
    await _ble.stopScan();
  }

  Future<void> connectToDevice(BluetoothDevice device, {String? name}) async {
    if (isBusyConnecting) {
      return;
    }

    _reconnectTimer?.cancel();
    _manualDisconnect = false;
    _errorMessage = null;

    final resolvedName = (name != null && name.isNotEmpty)
        ? name
        : (device.platformName.isNotEmpty ? device.platformName : 'BlueRetro');
    final deviceId = device.remoteId.str;

    _connectionStatus = BleUiConnectionStatus.connecting;
    _connectedDeviceId = deviceId;
    _connectedDeviceName = resolvedName;
    notifyListeners();

    try {
      await _ble.connect(device);
      _connectionStatus = BleUiConnectionStatus.syncing;
      _connectedDeviceId = deviceId;
      _connectedDeviceName = resolvedName;
      notifyListeners();

      await _storage.saveLastDevice(
        id: deviceId,
        name: resolvedName,
      );
      _lastDeviceId = deviceId;
      _lastDeviceName = resolvedName;

      // Sincronizar estado de los 4 puertos e información de firmware.
      await _syncFromAdapter();

      if (!_ble.isConnected) {
        throw StateError('Se perdió la conexión durante la sincronización.');
      }

      _connectionStatus = BleUiConnectionStatus.connected;
      notifyListeners();
    } catch (e) {
      _errorMessage = 'No se pudo conectar: $e';
      _connectionStatus = BleUiConnectionStatus.disconnected;
      _connectedDeviceName = null;
      _connectedDeviceId = null;
      _firmwareVersion = null;
      _firmwareName = null;
      notifyListeners();
    }
  }

  Future<void> reconnectLastDevice() async {
    final id = _lastDeviceId;
    if (id == null || id.isEmpty) {
      return;
    }

    final hasPerms = await _ble.ensurePermissions();
    if (!hasPerms) {
      _errorMessage = 'Faltan permisos de Bluetooth para reconectar.';
      notifyListeners();
      return;
    }

    final btOn = await _ble.ensureBluetoothOn();
    if (!btOn) {
      _errorMessage = 'Bluetooth desactivado.';
      notifyListeners();
      return;
    }

    final device = BluetoothDevice.fromId(id);
    await connectToDevice(device, name: _lastDeviceName ?? 'BlueRetro');
  }

  Future<void> disconnect() async {
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    await _ble.disconnect();
    _handleDisconnected();
  }

  Future<void> refreshAllPorts() async {
    if (!isConnected) return;
    _errorMessage = null;
    try {
      await _syncFromAdapter();
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Error al sincronizar puertos: $e';
      notifyListeners();
    }
  }

  /// Alterna el interruptor de un puerto entre Control Cableado (Hi-Z) y Bluetooth Activo,
  /// enviando inmediatamente la trama de 4 bytes `[0x02, puerto, estado, preset]`.
  Future<void> togglePortMode(int portIndex, bool bluetoothActive) async {
    final current = _ports[portIndex];
    final nextMode = bluetoothActive ? PortMode.bluetooth : PortMode.wiredHiZ;
    await updatePort(
      portIndex: portIndex,
      mode: nextMode,
      preset: current.preset,
    );
  }

  /// Cambia el preajuste de mapeo (Xbox / Switch / PS4) de un puerto y envía
  /// inmediatamente la trama de 4 bytes al ESP32.
  Future<void> changePortPreset(int portIndex, MappingPreset preset) async {
    final current = _ports[portIndex];
    await updatePort(
      portIndex: portIndex,
      mode: current.mode,
      preset: preset,
    );
  }

  Future<void> updatePort({
    required int portIndex,
    required PortMode mode,
    required MappingPreset preset,
  }) async {
    if (!isConnected) {
      _errorMessage = 'Conecta un adaptador BlueRetro primero.';
      notifyListeners();
      return;
    }
    if (!supportsPortControl) {
      _errorMessage =
          'Este adaptador tiene BlueRetro original. Ve a "Flashear ESP32" > "BLE (OTA)" para instalar el firmware modificado.';
      notifyListeners();
      return;
    }

    final previous = _ports[portIndex];
    _errorMessage = null;
    _busyPorts.add(portIndex);
    _ports[portIndex] = previous.copyWith(mode: mode, preset: preset);
    notifyListeners();

    try {
      final frame = await _ble.sendPortConfig(
        portIndex: portIndex,
        mode: mode,
        preset: preset,
      );
      _ports[portIndex] = _ports[portIndex].copyWith(synced: true);
      _lastFrameLog = 'TX [${frame.toHexString()}]';
    } catch (e) {
      // Revertir en caso de error de escritura BLE.
      _ports[portIndex] = previous;
      _errorMessage = 'Error al actualizar P${portIndex + 1}: $e';
    } finally {
      _busyPorts.remove(portIndex);
      notifyListeners();
    }
  }

  /// Aplica un perfil favorito completo (envía las 4 tramas al ESP32).
  Future<void> applyProfile(SavedPortProfile profile) async {
    if (!isConnected) {
      _errorMessage = 'Conecta un adaptador BlueRetro para aplicar el perfil.';
      notifyListeners();
      return;
    }

    _errorMessage = null;
    for (final cfg in profile.ports) {
      await updatePort(
        portIndex: cfg.portIndex,
        mode: cfg.mode,
        preset: cfg.preset,
      );
      if (_errorMessage != null) {
        break;
      }
    }
  }

  /// Guarda la configuración actual de los 4 puertos como un perfil favorito.
  Future<void> saveCurrentAsProfile(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;

    final profile = SavedPortProfile(
      id: 'user_${DateTime.now().millisecondsSinceEpoch}',
      name: trimmed,
      ports: _ports
          .map((p) => PortConfig(
                portIndex: p.portIndex,
                mode: p.mode,
                preset: p.preset,
              ))
          .toList(),
    );

    _savedProfiles = [..._savedProfiles, profile];
    await _storage.saveProfiles(_savedProfiles);
    notifyListeners();
  }

  Future<void> deleteProfile(String profileId) async {
    _savedProfiles = _savedProfiles.where((p) => p.id != profileId).toList();
    await _storage.saveProfiles(_savedProfiles);
    notifyListeners();
  }

  /// Reinicia el adaptador BlueRetro vía `CFG_CMD_SYS_RESET (0x38)`.
  Future<void> resetAdapter() async {
    if (!isConnected) return;
    _errorMessage = null;
    try {
      await _ble.resetAdapter();
      _lastFrameLog = 'TX [0x38] Reinicio ESP32';
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Error al reiniciar el adaptador: $e';
      notifyListeners();
    }
  }

  /// Restablece de fábrica el adaptador BlueRetro vía `CFG_CMD_SYS_FACTORY (0x39)`.
  Future<void> factoryResetAdapter() async {
    if (!isConnected) {
      throw StateError('Conecta un adaptador BlueRetro por BLE primero.');
    }
    _reconnectTimer?.cancel();
    _errorMessage = null;
    await _ble.factoryResetAdapter();
    _lastFrameLog = 'TX [0x39] Restablecimiento de fábrica';
    notifyListeners();
  }

  /// Flashea `BlueRetro_hw1_universal.bin` inalámbricamente mediante BLE OTA.
  Future<void> flashFirmwareBleOta({
    required List<int> firmwareBytes,
    required void Function(double progress, String status) onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!supportsBleOta) {
      throw StateError(
        'Conecta primero un adaptador BlueRetro por BLE para usar la actualización inalámbrica.',
      );
    }
    _reconnectTimer?.cancel();
    await _ble.flashFirmwareOta(
      firmwareBytes: firmwareBytes,
      onProgress: onProgress,
      isCancelled: isCancelled,
    );
  }

  /// Carga la configuración nativa de BlueRetro (global, salida e input mapping)
  /// de un puerto para editar botones, joysticks y funciones especiales.
  Future<
      ({
        BlueRetroGlobalConfig global,
        BlueRetroOutputConfig output,
        BlueRetroInputConfig input,
      })> loadPortEditorConfig(int portIndex) async {
    if (!supportsControllerEditor) {
      throw StateError('Conecta un adaptador BlueRetro por BLE primero.');
    }
    final global = await _ble.readGlobalConfig();
    final output = await _ble.readOutputConfig(portIndex);
    final input = await _ble.readInputConfig(portIndex);
    return (global: global, output: output, input: input);
  }

  /// Guarda la configuración editada de un puerto en el ESP32 (SPIFFS `/fs/default`).
  Future<void> savePortEditorConfig({
    required int portIndex,
    required BlueRetroGlobalConfig global,
    required BlueRetroOutputConfig output,
    required BlueRetroInputConfig input,
  }) async {
    if (!supportsControllerEditor) {
      throw StateError('Conecta un adaptador BlueRetro por BLE primero.');
    }
    await _ble.writeGlobalConfig(global);
    await _ble.writeOutputConfig(portIndex, output);
    await _ble.writeInputConfig(portIndex, input);
    _lastFrameLog = 'CFG P${portIndex + 1} guardada (${input.mappings.length} reglas)';
    notifyListeners();
  }

  Future<void> _syncFromAdapter() async {
    if (_ble.supportsPortControl) {
      for (var i = 0; i < PortCtrlCmd.maxPorts; i++) {
        if (!_ble.isConnected) break;
        try {
          final frame = await _ble.queryPortStatus(i);
          if (frame != null) {
            _applyFrameToState(frame);
          }
        } catch (_) {
          // Continuar sincronizando los demás puertos si uno falla.
        }
      }
    }

    if (!_ble.isConnected) return;

    try {
      _firmwareVersion = await _ble.readFirmwareVersion();
      _firmwareName = await _ble.readFirmwareName();
    } catch (_) {
      // No crítico si el adaptador no responde versión.
    }
  }

  void _applyFrameToState(BlueRetroFrame frame) {
    _ports[frame.portIndex] = PortConfig(
      portIndex: frame.portIndex,
      mode: frame.mode,
      preset: frame.preset,
      synced: true,
    );
  }

  void _handleDisconnected() {
    if (_connectionStatus == BleUiConnectionStatus.connecting) {
      return;
    }

    final wasConnected = _connectionStatus == BleUiConnectionStatus.connected ||
        _connectionStatus == BleUiConnectionStatus.syncing;

    _connectionStatus = BleUiConnectionStatus.disconnected;
    _connectedDeviceName = null;
    _connectedDeviceId = null;
    _firmwareVersion = null;
    _firmwareName = null;
    _busyPorts.clear();

    for (var i = 0; i < _ports.length; i++) {
      _ports[i] = _ports[i].copyWith(synced: false);
    }
    notifyListeners();

    if (wasConnected &&
        !_manualDisconnect &&
        _autoReconnect &&
        _lastDeviceId != null &&
        _adapterState == BluetoothAdapterState.on) {
      _reconnectTimer?.cancel();
      _reconnectTimer = Timer(const Duration(seconds: 3), () {
        if (_connectionStatus == BleUiConnectionStatus.disconnected &&
            !_manualDisconnect) {
          reconnectLastDevice();
        }
      });
    }
  }

  @override
  void dispose() {
    _reconnectTimer?.cancel();
    _adapterSub?.cancel();
    _scanSub?.cancel();
    _isScanningSub?.cancel();
    _frameSub?.cancel();
    _connSub?.cancel();
    _ble.dispose();
    super.dispose();
  }
}
