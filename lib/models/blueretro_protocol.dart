/// Protocolo BLE y modelos de datos para BlueRetro Port Control (HW1/HW2).
///
/// Servicio primario GATT de BlueRetro:
///   56830f56-5180-fab0-314b-2fa176799a00
/// Característica de Control de Puertos (READ | WRITE | WRITE_WITHOUT_RESP | NOTIFY):
///   56830f56-5180-fab0-314b-2fa176799a0d  (CCCD: 0x2902)
/// Característica de Comandos de Configuración existentes:
///   56830f56-5180-fab0-314b-2fa176799a07
library;

class BlueRetroUuids {
  BlueRetroUuids._();

  /// UUID del servicio GATT primario de BlueRetro.
  static const String serviceUuid = '56830f56-5180-fab0-314b-2fa176799a00';

  /// UUID heredado del Scan Response en firmwares BlueRetro stock (bytes 0 y 15 invertidos).
  /// Se incluye también en el filtro de escaneo por máxima compatibilidad.
  static const String legacyAdvServiceUuid =
      '00830f56-5180-fab0-314b-2fa176799a56';

  /// Nueva característica GATT para control de puertos (payload de 4 bytes).
  static const String portControlCharUuid =
      '56830f56-5180-fab0-314b-2fa176799a0d';

  /// Características nativas de configuración de BlueRetro (compatibles con blueretro.io).
  static const String globalCfgCharUuid =
      '56830f56-5180-fab0-314b-2fa176799a01';
  static const String outCfgCtrlCharUuid =
      '56830f56-5180-fab0-314b-2fa176799a02';
  static const String outCfgDataCharUuid =
      '56830f56-5180-fab0-314b-2fa176799a03';
  static const String inCfgCtrlCharUuid =
      '56830f56-5180-fab0-314b-2fa176799a04';
  static const String inCfgDataCharUuid =
      '56830f56-5180-fab0-314b-2fa176799a05';

  /// Característica existente BR_CFG_CMD (versión de FW, nombre, reinicio ESP32, OTA).
  static const String cfgCmdCharUuid = '56830f56-5180-fab0-314b-2fa176799a07';

  /// Característica existente BR_OTA_FW_DATA para subir firmware vía BLE OTA.
  static const String otaDataCharUuid = '56830f56-5180-fab0-314b-2fa176799a08';

  /// Comandos de BR_CFG_CMD (main/bluetooth/att_cfg.c).
  static const int cfgCmdGetFwVer = 0x02;
  static const int cfgCmdGetFwName = 0x07;
  static const int cfgCmdSysReset = 0x38;
  static const int cfgCmdSysFactory = 0x39;
  static const int cfgCmdOtaEnd = 0x5A;
  static const int cfgCmdOtaStart = 0xA5;
  static const int cfgCmdOtaAbort = 0xDE;
}

/// Comandos del protocolo de 4 bytes (Byte 0).
class PortCtrlCmd {
  PortCtrlCmd._();

  static const int getStatus = 0x01;
  static const int setPort = 0x02;
  static const int maxPorts = 4;
  static const int frameLength = 4;
}

/// Estado operativo de un puerto físico de la consola (Byte 2).
enum PortMode {
  wiredHiZ(0, 'Control Cableado', 'Hi-Z (Bus libre)'),
  bluetooth(1, 'Bluetooth Activo', 'Control inalámbrico');

  const PortMode(this.byteValue, this.label, this.subtitle);

  final int byteValue;
  final String label;
  final String subtitle;

  bool get isBluetooth => this == PortMode.bluetooth;

  static PortMode fromByte(int value) {
    return value == 0 ? PortMode.wiredHiZ : PortMode.bluetooth;
  }
}

/// Preajuste de mapeo de botones para un puerto (Byte 3).
enum MappingPreset {
  xbox(0, 'Xbox', 'Mapeo posicional estándar (A/B/X/Y)'),
  nintendoSwitch(1, 'Switch', 'Botones frontales invertidos (A↔B, X↔Y)'),
  ps4(2, 'PS4', 'DualShock 4 (Touchpad→Select, gatillos adaptados)');

  const MappingPreset(this.byteValue, this.label, this.description);

  final int byteValue;
  final String label;
  final String description;

  static MappingPreset fromByte(int value) {
    for (final preset in MappingPreset.values) {
      if (preset.byteValue == value) {
        return preset;
      }
    }
    return MappingPreset.xbox;
  }
}

/// Configuración de uno de los 4 puertos (índices 0..3).
class PortConfig {
  const PortConfig({
    required this.portIndex,
    this.mode = PortMode.bluetooth,
    this.preset = MappingPreset.xbox,
    this.synced = false,
  }) : assert(portIndex >= 0 && portIndex < PortCtrlCmd.maxPorts);

  final int portIndex;
  final PortMode mode;
  final MappingPreset preset;
  final bool synced;

  /// Etiqueta visible del puerto (P1..P4).
  String get portName => 'Puerto ${portIndex + 1}';

  /// Etiqueta corta (P1..P4).
  String get shortLabel => 'P${portIndex + 1}';

  bool get isBluetoothActive => mode.isBluetooth;

  PortConfig copyWith({
    PortMode? mode,
    MappingPreset? preset,
    bool? synced,
  }) {
    return PortConfig(
      portIndex: portIndex,
      mode: mode ?? this.mode,
      preset: preset ?? this.preset,
      synced: synced ?? this.synced,
    );
  }

  /// Codifica la trama de 4 bytes para enviar al ESP32 (Comando 0x02).
  List<int> toSetCommandBytes() => BlueRetroFrame.encodeSetPort(
        portIndex: portIndex,
        mode: mode,
        preset: preset,
      );

  Map<String, dynamic> toJson() => {
        'portIndex': portIndex,
        'mode': mode.byteValue,
        'preset': preset.byteValue,
      };

  factory PortConfig.fromJson(Map<String, dynamic> json) {
    final idx = (json['portIndex'] as int?) ?? 0;
    return PortConfig(
      portIndex: idx.clamp(0, PortCtrlCmd.maxPorts - 1),
      mode: PortMode.fromByte((json['mode'] as int?) ?? 1),
      preset: MappingPreset.fromByte((json['preset'] as int?) ?? 0),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PortConfig &&
          runtimeType == other.runtimeType &&
          portIndex == other.portIndex &&
          mode == other.mode &&
          preset == other.preset &&
          synced == other.synced;

  @override
  int get hashCode => Object.hash(portIndex, mode, preset, synced);
}

/// Trama binaria de 4 bytes del protocolo BlueRetro Port Control.
class BlueRetroFrame {
  const BlueRetroFrame({
    required this.command,
    required this.portIndex,
    required this.mode,
    required this.preset,
  });

  final int command;
  final int portIndex;
  final PortMode mode;
  final MappingPreset preset;

  /// Genera trama `0x01` (Solicitud de Estado) para [portIndex] (0..3).
  static List<int> encodeGetStatus(int portIndex) {
    _validatePort(portIndex);
    return <int>[PortCtrlCmd.getStatus, portIndex, 0x00, 0x00];
  }

  /// Genera trama `0x02` (Configurar Puerto) de 4 bytes.
  static List<int> encodeSetPort({
    required int portIndex,
    required PortMode mode,
    required MappingPreset preset,
  }) {
    _validatePort(portIndex);
    return <int>[
      PortCtrlCmd.setPort,
      portIndex,
      mode.byteValue,
      preset.byteValue,
    ];
  }

  /// Decodifica una respuesta/notificación de 4 bytes recibida del ESP32.
  static BlueRetroFrame? tryDecode(List<int> bytes) {
    if (bytes.length != PortCtrlCmd.frameLength) {
      return null;
    }
    final cmd = bytes[0];
    final portIdx = bytes[1];
    final stateByte = bytes[2];
    final presetByte = bytes[3];

    if (cmd != PortCtrlCmd.getStatus && cmd != PortCtrlCmd.setPort) {
      return null;
    }
    if (portIdx < 0 || portIdx >= PortCtrlCmd.maxPorts) {
      return null;
    }
    if (stateByte != 0 && stateByte != 1) {
      return null;
    }
    if (presetByte < 0 || presetByte >= MappingPreset.values.length) {
      return null;
    }

    return BlueRetroFrame(
      command: cmd,
      portIndex: portIdx,
      mode: PortMode.fromByte(stateByte),
      preset: MappingPreset.fromByte(presetByte),
    );
  }

  List<int> toBytes() => <int>[
        command,
        portIndex,
        mode.byteValue,
        preset.byteValue,
      ];

  String toHexString() => toBytes()
      .map((b) => '0x${b.toRadixString(16).padLeft(2, '0').toUpperCase()}')
      .join(' ');

  static void _validatePort(int portIndex) {
    if (portIndex < 0 || portIndex >= PortCtrlCmd.maxPorts) {
      throw RangeError.range(
        portIndex,
        0,
        PortCtrlCmd.maxPorts - 1,
        'portIndex',
      );
    }
  }
}

/// Perfil favorito local con la configuración completa de los 4 puertos.
class SavedPortProfile {
  const SavedPortProfile({
    required this.id,
    required this.name,
    required this.ports,
  });

  final String id;
  final String name;
  final List<PortConfig> ports;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'ports': ports.map((p) => p.toJson()).toList(),
      };

  factory SavedPortProfile.fromJson(Map<String, dynamic> json) {
    final rawPorts = (json['ports'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PortConfig.fromJson)
        .toList();

    final normalized = List<PortConfig>.generate(
      PortCtrlCmd.maxPorts,
      (i) => i < rawPorts.length
          ? rawPorts[i]
          : PortConfig(portIndex: i),
    );

    return SavedPortProfile(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Perfil',
      ports: normalized,
    );
  }
}
