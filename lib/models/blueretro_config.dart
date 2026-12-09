import 'dart:typed_data';

/// IDs estándar de botones y ejes genéricos de BlueRetro (`main/adapter/adapter.h`).
class BrPadBtn {
  BrPadBtn._();

  static const int lxLeft = 0;
  static const int lxRight = 1;
  static const int lyDown = 2;
  static const int lyUp = 3;
  static const int rxLeft = 4;
  static const int rxRight = 5;
  static const int ryDown = 6;
  static const int ryUp = 7;

  static const int ldLeft = 8;
  static const int ldRight = 9;
  static const int ldDown = 10;
  static const int ldUp = 11;

  static const int rdLeft = 12;
  static const int rdRight = 13;
  static const int rdDown = 14;
  static const int rdUp = 15;

  static const int rbLeft = 16; // X / Cuadrado / Y(Switch)
  static const int rbRight = 17; // B / Círculo / A(Switch)
  static const int rbDown = 18; // A / Cruz / B(Switch)
  static const int rbUp = 19; // Y / Triángulo / X(Switch)

  static const int mm = 20; // Start / Menú
  static const int ms = 21; // Select / View / Minus
  static const int mt = 22; // Home / Xbox / PS (en N64 alterna Rumble/MemPak)
  static const int mq = 23; // Share / Touchpad (en N64 cambia banco MemPak)

  static const int lm = 24; // L2 / LT (en GC: L Analógico suave; en N64: Z)
  static const int ls = 25; // L1 / LB (en GC: Z; en N64: L)
  static const int lt = 26; // L4 / Click L (en GC: L Click digital; en N64: C-Arriba)
  static const int lj = 27; // L3 (click stick izquierdo)

  static const int rm = 28; // R2 / RT (en GC: R Analógico suave; en N64: Z)
  static const int rs = 29; // R1 / RB (en GC: Z; en N64: R)
  static const int rt = 30; // R4 / Click R (en GC: R Click digital; en N64: C-Der)
  static const int rj = 31; // R3 (click stick derecho)

  static const int maxGamepadButtons = 32;
  static const int maxMappings = 128;

  static bool isStickAxis(int id) => id >= lxLeft && id <= ryUp;
  static bool isLeftStick(int id) => id >= lxLeft && id <= lyUp;
  static bool isRightStick(int id) => id >= rxLeft && id <= ryUp;
  static bool isTriggerAxis(int id) => id == lm || id == rm;
}

/// Modo de consola para mostrar nombres claros en el editor de controles.
enum EditorConsoleType {
  n64(15, 'Nintendo 64', 'N64'),
  gamecube(18, 'GameCube', 'GC'),
  playstation(11, 'PlayStation 1 / 2', 'PS1/PS2'),
  generic(0, 'Universal / Genérico', 'Universal');

  const EditorConsoleType(this.systemId, this.label, this.shortLabel);

  final int systemId;
  final String label;
  final String shortLabel;

  static EditorConsoleType detect({
    String? firmwareName,
    String? firmwareVersion,
    int? globalSystemCfg,
  }) {
    final text = '${firmwareName ?? ''} ${firmwareVersion ?? ''}'.toLowerCase();
    if (text.contains('n64') || globalSystemCfg == 15) {
      return EditorConsoleType.n64;
    }
    if (text.contains('gamecube') ||
        text.contains('_gc') ||
        globalSystemCfg == 18) {
      return EditorConsoleType.gamecube;
    }
    if (text.contains('playstation') ||
        text.contains('psx') ||
        text.contains('ps2') ||
        globalSystemCfg == 11 ||
        globalSystemCfg == 17) {
      return EditorConsoleType.playstation;
    }
    return EditorConsoleType.generic;
  }
}

/// Modo de accesorio por puerto (`out_cfg.acc_mode` en BlueRetro).
enum BrAccessoryMode {
  none(0, 'Ninguno', 'Sin accesorio virtual conectado'),
  memory(1, 'Controller Pak (Memoria)', 'Memoria virtual en N64 (4 bancos)'),
  rumble(2, 'Rumble Pak (Vibración)', 'Vibración activa en N64, GameCube y PS1/PS2'),
  both(3, 'Memoria + Vibración', 'Ambos accesorios activos cuando la consola lo soporta');

  const BrAccessoryMode(this.byteValue, this.label, this.description);

  final int byteValue;
  final String label;
  final String description;

  static BrAccessoryMode fromByte(int b) {
    return BrAccessoryMode.values.firstWhere(
      (m) => m.byteValue == b,
      orElse: () => BrAccessoryMode.none,
    );
  }
}

/// Modo de dispositivo de salida (`out_cfg.dev_mode` en BlueRetro).
enum BrDeviceMode {
  gamePad(0, 'Control estándar (GamePad)'),
  gamePadAlt(1, 'Control alternativo (GamePad Alt)'),
  keyboard(2, 'Teclado'),
  mouse(3, 'Mouse');

  const BrDeviceMode(this.byteValue, this.label);

  final int byteValue;
  final String label;

  static BrDeviceMode fromByte(int b) {
    return BrDeviceMode.values.firstWhere(
      (m) => m.byteValue == b,
      orElse: () => BrDeviceMode.gamePad,
    );
  }
}

/// Curva de escalado analógico (`map_cfg.algo & 0x0F`).
enum BrScalingMode {
  linear(0, 'Lineal (Recomendado)'),
  passthrough(5, 'Directo (Sin reescalar)');

  const BrScalingMode(this.value, this.label);

  final int value;
  final String label;

  static BrScalingMode fromAlgo(int algo) {
    return (algo & 0x0F) == 0 ? BrScalingMode.linear : BrScalingMode.passthrough;
  }
}

/// Configuración global de BlueRetro (`BR_GLBL_CFG`, 4 bytes).
class BlueRetroGlobalConfig {
  const BlueRetroGlobalConfig({
    this.systemCfg = 0,
    this.multitapCfg = 0,
    this.inquiryMode = 0,
    this.bankSel = 0,
  });

  final int systemCfg;
  final int multitapCfg;
  final int inquiryMode;
  final int bankSel; // 0..3 -> Banco 1..4 de Controller Pak N64

  factory BlueRetroGlobalConfig.decode(List<int> raw) {
    if (raw.length < 4) {
      return const BlueRetroGlobalConfig();
    }
    return BlueRetroGlobalConfig(
      systemCfg: raw[0] & 0xFF,
      multitapCfg: raw[1] & 0xFF,
      inquiryMode: raw[2] & 0xFF,
      bankSel: (raw[3] & 0xFF).clamp(0, 3),
    );
  }

  Uint8List encode() => Uint8List.fromList([
        systemCfg & 0xFF,
        multitapCfg & 0xFF,
        inquiryMode & 0xFF,
        bankSel.clamp(0, 3),
      ]);

  BlueRetroGlobalConfig copyWith({
    int? systemCfg,
    int? multitapCfg,
    int? inquiryMode,
    int? bankSel,
  }) {
    return BlueRetroGlobalConfig(
      systemCfg: systemCfg ?? this.systemCfg,
      multitapCfg: multitapCfg ?? this.multitapCfg,
      inquiryMode: inquiryMode ?? this.inquiryMode,
      bankSel: bankSel ?? this.bankSel,
    );
  }
}

/// Configuración de salida por puerto (`BR_OUT_CFG_DATA`, 2 bytes).
class BlueRetroOutputConfig {
  const BlueRetroOutputConfig({
    this.devMode = BrDeviceMode.gamePad,
    this.accMode = BrAccessoryMode.none,
  });

  final BrDeviceMode devMode;
  final BrAccessoryMode accMode;

  factory BlueRetroOutputConfig.decode(List<int> raw) {
    if (raw.length < 2) {
      return const BlueRetroOutputConfig();
    }
    return BlueRetroOutputConfig(
      devMode: BrDeviceMode.fromByte(raw[0] & 0xFF),
      accMode: BrAccessoryMode.fromByte(raw[1] & 0xFF),
    );
  }

  Uint8List encode() => Uint8List.fromList([
        devMode.byteValue,
        accMode.byteValue,
      ]);

  BlueRetroOutputConfig copyWith({
    BrDeviceMode? devMode,
    BrAccessoryMode? accMode,
  }) {
    return BlueRetroOutputConfig(
      devMode: devMode ?? this.devMode,
      accMode: accMode ?? this.accMode,
    );
  }
}

/// Entrada individual de mapeo de 8 bytes (`struct map_cfg` en BlueRetro).
class BlueRetroMapEntry {
  const BlueRetroMapEntry({
    required this.srcBtn,
    required this.dstBtn,
    required this.dstId,
    this.percMax = 100,
    this.percThreshold = 50,
    this.percDeadzone = 135,
    this.turbo = 0,
    this.algo = 0,
  });

  final int srcBtn;
  final int dstBtn;
  final int dstId;
  final int percMax; // 0..200 (%)
  final int percThreshold; // 0..100 (%)
  final int percDeadzone; // 0..255 (en pasos de 0.1% -> 0.0%..25.5%, default 135 = 13.5%)
  final int turbo; // 0 = desactivado, 1..15 = velocidad turbo
  final int algo; // 0 = Lineal, 5 = Directo

  double get deadzonePercent => percDeadzone / 10.0;

  factory BlueRetroMapEntry.decode(List<int> raw, int offset) {
    return BlueRetroMapEntry(
      srcBtn: raw[offset] & 0xFF,
      dstBtn: raw[offset + 1] & 0xFF,
      dstId: raw[offset + 2] & 0xFF,
      percMax: raw[offset + 3] & 0xFF,
      percThreshold: raw[offset + 4] & 0xFF,
      percDeadzone: raw[offset + 5] & 0xFF,
      turbo: raw[offset + 6] & 0xFF,
      algo: raw[offset + 7] & 0xFF,
    );
  }

  List<int> encode() => <int>[
        srcBtn & 0xFF,
        dstBtn & 0xFF,
        dstId & 0xFF,
        percMax.clamp(0, 200),
        percThreshold.clamp(0, 100),
        percDeadzone.clamp(0, 255),
        turbo.clamp(0, 15),
        algo & 0xFF,
      ];

  BlueRetroMapEntry copyWith({
    int? srcBtn,
    int? dstBtn,
    int? dstId,
    int? percMax,
    int? percThreshold,
    int? percDeadzone,
    int? turbo,
    int? algo,
  }) {
    return BlueRetroMapEntry(
      srcBtn: srcBtn ?? this.srcBtn,
      dstBtn: dstBtn ?? this.dstBtn,
      dstId: dstId ?? this.dstId,
      percMax: percMax ?? this.percMax,
      percThreshold: percThreshold ?? this.percThreshold,
      percDeadzone: percDeadzone ?? this.percDeadzone,
      turbo: turbo ?? this.turbo,
      algo: algo ?? this.algo,
    );
  }
}

/// Resumen de ajustes de un joystick (Izquierdo o Derecho).
class StickSettings {
  const StickSettings({
    required this.deadzoneRaw,
    required this.maxPct,
    required this.scalingMode,
    required this.invertX,
    required this.invertY,
  });

  final int deadzoneRaw; // 0..255 -> 0.0%..25.5%
  final int maxPct; // 50..135
  final BrScalingMode scalingMode;
  final bool invertX;
  final bool invertY;

  double get deadzonePercent => deadzoneRaw / 10.0;
}

/// Modos de gatillo de 2 etapas en GameCube (L y R, ej. Super Mario Sunshine).
enum GcTriggerMode {
  dualStageOnTrigger(
    '2 etapas en el mismo gatillo (Xbox / PS4)',
    'Presión suave = Analógico (correr y echar agua). Presión al fondo = Click digital (plantarse fijo).',
  ),
  splitBumperSoftTriggerClick(
    'Separado: Bumper suave + Gatillo Click (Switch)',
    'R1/L1 hace presión media analógica (correr y echar agua) y R2/L2 hace el Click completo (plantarse).',
  ),
  splitTriggerSoftBumperClick(
    'Separado: Gatillo suave + Bumper Click',
    'R2/L2 hace presión media analógica y R1/L1 hace el Click completo.',
  ),
  custom(
    'Personalizado (reglas manuales)',
    'Usa las reglas configuradas manualmente en la lista de botones.',
  );

  const GcTriggerMode(this.label, this.description);

  final String label;
  final String description;
}

class GcTriggerSettings {
  const GcTriggerSettings({
    required this.mode,
    required this.softMaxPct,
    required this.clickThresholdPct,
  });

  final GcTriggerMode mode;
  final int softMaxPct; // 30..100 (%)
  final int clickThresholdPct; // 50..98 (%)
}

/// Configuración completa de entrada/mapeos de un puerto (`struct in_cfg`).
class BlueRetroInputConfig {
  const BlueRetroInputConfig({
    this.btDevId = 0,
    this.btSubdevId = 0,
    required this.mappings,
  });

  final int btDevId;
  final int btSubdevId;
  final List<BlueRetroMapEntry> mappings;

  /// Decodifica `struct in_cfg` (`3 + map_size * 8` bytes).
  factory BlueRetroInputConfig.decode(List<int> raw) {
    if (raw.length < 3) {
      return const BlueRetroInputConfig(mappings: []);
    }
    final btDevId = raw[0] & 0xFF;
    final btSubdevId = raw[1] & 0xFF;
    final declared = raw[2] & 0xFF;
    final available = (raw.length - 3) ~/ 8;
    final count = declared < available ? declared : available;
    final list = <BlueRetroMapEntry>[];
    for (var i = 0; i < count; i++) {
      list.add(BlueRetroMapEntry.decode(raw, 3 + i * 8));
    }
    return BlueRetroInputConfig(
      btDevId: btDevId,
      btSubdevId: btSubdevId,
      mappings: list,
    );
  }

  /// Codifica `struct in_cfg` listo para enviarse por `BR_IN_CFG_DATA`.
  Uint8List encode() {
    final capped = mappings.length > BrPadBtn.maxMappings
        ? mappings.sublist(0, BrPadBtn.maxMappings)
        : mappings;
    final out = BytesBuilder(copy: false);
    out.addByte(btDevId & 0xFF);
    out.addByte(btSubdevId & 0xFF);
    out.addByte(capped.length & 0xFF);
    for (final m in capped) {
      out.add(m.encode());
    }
    return out.toBytes();
  }

  /// Crea un mapeo 1:1 estándar de mando (0..31) preservando los combos de sistema.
  factory BlueRetroInputConfig.defaultForPort(int portIndex) {
    final list = <BlueRetroMapEntry>[
      for (var i = 0; i < BrPadBtn.maxGamepadButtons; i++)
        BlueRetroMapEntry(
          srcBtn: i,
          dstBtn: i,
          dstId: portIndex,
          percMax: 100,
          percThreshold: 50,
          percDeadzone: 135,
        ),
    ];
    // Preservar combos estándar de BlueRetro (118..127).
    const comboSrcs = [24, 28, 20, 19, 16, 17, 18, 11, 10, 21];
    for (var k = 0; k < comboSrcs.length; k++) {
      list.add(
        BlueRetroMapEntry(
          srcBtn: comboSrcs[k],
          dstBtn: 118 + k,
          dstId: portIndex,
          percMax: 100,
          percThreshold: 50,
          percDeadzone: 135,
        ),
      );
    }
    return BlueRetroInputConfig(mappings: list);
  }

  BlueRetroInputConfig copyWith({
    int? btDevId,
    int? btSubdevId,
    List<BlueRetroMapEntry>? mappings,
  }) {
    return BlueRetroInputConfig(
      btDevId: btDevId ?? this.btDevId,
      btSubdevId: btSubdevId ?? this.btSubdevId,
      mappings: mappings ?? this.mappings,
    );
  }

  /// Solo las reglas de mando estándar (`srcBtn < 32` y `dstBtn < 32`),
  /// ocultando las ~90 reglas de teclado/ratón/combos que no son del control.
  List<int> get gamepadMappingIndices {
    final indices = <int>[];
    for (var i = 0; i < mappings.length; i++) {
      final m = mappings[i];
      if (m.srcBtn < BrPadBtn.maxGamepadButtons &&
          m.dstBtn < BrPadBtn.maxGamepadButtons) {
        indices.add(i);
      }
    }
    return indices;
  }

  /// Lee los ajustes actuales del Joystick Izquierdo o Derecho.
  StickSettings getStickSettings({required bool isLeft}) {
    final xLeft = isLeft ? BrPadBtn.lxLeft : BrPadBtn.rxLeft;
    final xRight = isLeft ? BrPadBtn.lxRight : BrPadBtn.rxRight;
    final yDown = isLeft ? BrPadBtn.lyDown : BrPadBtn.ryDown;
    final yUp = isLeft ? BrPadBtn.lyUp : BrPadBtn.ryUp;

    BlueRetroMapEntry? findSrc(int src) {
      for (final m in mappings) {
        if (m.srcBtn == src && m.dstBtn < BrPadBtn.maxGamepadButtons) {
          return m;
        }
      }
      return null;
    }

    final eXL = findSrc(xLeft);
    final eXR = findSrc(xRight);
    final eYD = findSrc(yDown);
    final eYU = findSrc(yUp);
    final ref = eXL ?? eYD ?? eXR ?? eYU;

    return StickSettings(
      deadzoneRaw: ref?.percDeadzone ?? 135,
      maxPct: (ref?.percMax ?? 100).clamp(50, 135),
      scalingMode: BrScalingMode.fromAlgo(ref?.algo ?? 0),
      invertX: eXL?.dstBtn == xRight && eXR?.dstBtn == xLeft,
      invertY: eYD?.dstBtn == yUp && eYU?.dstBtn == yDown,
    );
  }

  /// Devuelve una nueva copia aplicando Deadzone, Sensibilidad, Curva e Inversión al stick.
  BlueRetroInputConfig applyStickSettings({
    required int portIndex,
    required bool isLeft,
    required int deadzoneRaw,
    required int maxPct,
    required BrScalingMode scalingMode,
    required bool invertX,
    required bool invertY,
  }) {
    final xLeft = isLeft ? BrPadBtn.lxLeft : BrPadBtn.rxLeft;
    final xRight = isLeft ? BrPadBtn.lxRight : BrPadBtn.rxRight;
    final yDown = isLeft ? BrPadBtn.lyDown : BrPadBtn.ryDown;
    final yUp = isLeft ? BrPadBtn.lyUp : BrPadBtn.ryUp;

    final targets = <int, int>{
      xLeft: invertX ? xRight : xLeft,
      xRight: invertX ? xLeft : xRight,
      yDown: invertY ? yUp : yDown,
      yUp: invertY ? yDown : yUp,
    };

    final updated = List<BlueRetroMapEntry>.from(mappings);
    final seen = <int>{};

    for (var i = 0; i < updated.length; i++) {
      final m = updated[i];
      if (targets.containsKey(m.srcBtn) &&
          m.dstBtn < BrPadBtn.maxGamepadButtons) {
        seen.add(m.srcBtn);
        // Preservar si el usuario remapeó este eje a otro botón diferente (ej. Stick Der -> C-botones),
        // solo invertir si apunta a su mismo par de eje.
        final isSameAxisPair = (m.srcBtn == xLeft || m.srcBtn == xRight)
            ? (m.dstBtn == xLeft || m.dstBtn == xRight)
            : (m.dstBtn == yDown || m.dstBtn == yUp);
        updated[i] = m.copyWith(
          dstBtn: isSameAxisPair ? targets[m.srcBtn]! : m.dstBtn,
          percDeadzone: deadzoneRaw.clamp(0, 255),
          percMax: maxPct.clamp(50, 135),
          algo: scalingMode.value,
        );
      }
    }

    for (final entry in targets.entries) {
      if (!seen.contains(entry.key) && updated.length < BrPadBtn.maxMappings) {
        updated.add(
          BlueRetroMapEntry(
            srcBtn: entry.key,
            dstBtn: entry.value,
            dstId: portIndex,
            percMax: maxPct.clamp(50, 135),
            percDeadzone: deadzoneRaw.clamp(0, 255),
            algo: scalingMode.value,
          ),
        );
      }
    }

    return copyWith(mappings: updated);
  }

  /// Detecta la configuración de 2 etapas para el gatillo GameCube R (`isRight=true`) o L (`isRight=false`).
  GcTriggerSettings getGcTriggerSettings({required bool isRight}) {
    final trigSrc = isRight ? BrPadBtn.rm : BrPadBtn.lm; // R2 / L2
    final bumpSrc = isRight ? BrPadBtn.rs : BrPadBtn.ls; // R1 / L1
    final analogDst = trigSrc; // GC R/L Analógico (suave)
    final clickDst = isRight ? BrPadBtn.rt : BrPadBtn.lt; // GC R/L Click digital (fondo)

    BlueRetroMapEntry? findRule(int src, int dst) {
      for (final m in mappings) {
        if (m.srcBtn == src && m.dstBtn == dst) return m;
      }
      return null;
    }

    final trigToAnalog = findRule(trigSrc, analogDst);
    final trigToClick = findRule(trigSrc, clickDst);
    final bumpToAnalog = findRule(bumpSrc, analogDst);
    final bumpToClick = findRule(bumpSrc, clickDst);

    if (trigToAnalog != null && trigToClick != null) {
      return GcTriggerSettings(
        mode: GcTriggerMode.dualStageOnTrigger,
        softMaxPct: trigToAnalog.percMax.clamp(30, 100),
        clickThresholdPct: trigToClick.percThreshold.clamp(50, 98),
      );
    }
    if (bumpToAnalog != null && trigToClick != null) {
      return GcTriggerSettings(
        mode: GcTriggerMode.splitBumperSoftTriggerClick,
        softMaxPct: bumpToAnalog.percMax.clamp(30, 100),
        clickThresholdPct: trigToClick.percThreshold.clamp(50, 98),
      );
    }
    if (trigToAnalog != null && bumpToClick != null) {
      return GcTriggerSettings(
        mode: GcTriggerMode.splitTriggerSoftBumperClick,
        softMaxPct: trigToAnalog.percMax.clamp(30, 100),
        clickThresholdPct: 90,
      );
    }
    return GcTriggerSettings(
      mode: GcTriggerMode.custom,
      softMaxPct: trigToAnalog?.percMax.clamp(30, 100) ?? 75,
      clickThresholdPct: trigToClick?.percThreshold.clamp(50, 98) ?? 90,
    );
  }

  /// Aplica un modo de gatillo de 2 etapas para GameCube (R o L).
  BlueRetroInputConfig applyGcTriggerSettings({
    required int portIndex,
    required bool isRight,
    required GcTriggerMode mode,
    required int softMaxPct,
    required int clickThresholdPct,
  }) {
    if (mode == GcTriggerMode.custom) {
      return this;
    }

    final trigSrc = isRight ? BrPadBtn.rm : BrPadBtn.lm; // R2 / L2
    final bumpSrc = isRight ? BrPadBtn.rs : BrPadBtn.ls; // R1 / L1
    final analogDst = trigSrc; // GC R/L Analógico
    final clickDst = isRight ? BrPadBtn.rt : BrPadBtn.lt; // GC R/L Click digital

    // Eliminar reglas previas de ese gatillo/bumper hacia analogDst / clickDst
    // (preservando combos >= 118 y demás botones como Z).
    final updated = mappings.where((m) {
      final isManagedSrc = m.srcBtn == trigSrc || m.srcBtn == bumpSrc;
      final isManagedDst = m.dstBtn == analogDst || m.dstBtn == clickDst;
      return !(isManagedSrc && isManagedDst);
    }).toList();

    final soft = softMaxPct.clamp(30, 100);
    final thresh = clickThresholdPct.clamp(50, 98);

    void addRule(BlueRetroMapEntry entry) {
      if (updated.length < BrPadBtn.maxMappings) {
        updated.add(entry);
      }
    }

    switch (mode) {
      case GcTriggerMode.dualStageOnTrigger:
        // Presión suave en R2/L2 -> analógico (correr y echar agua).
        addRule(BlueRetroMapEntry(
          srcBtn: trigSrc,
          dstBtn: analogDst,
          dstId: portIndex,
          percMax: soft,
          percThreshold: 50,
          percDeadzone: 80, // 8.0% suave para respuesta rápida
        ));
        // Presión al fondo en R2/L2 -> click digital (plantarse fijo).
        addRule(BlueRetroMapEntry(
          srcBtn: trigSrc,
          dstBtn: clickDst,
          dstId: portIndex,
          percMax: 100,
          percThreshold: thresh,
          percDeadzone: 80,
        ));
        break;
      case GcTriggerMode.splitBumperSoftTriggerClick:
        // R1/L1 -> medio toque analógico (correr y echar agua).
        addRule(BlueRetroMapEntry(
          srcBtn: bumpSrc,
          dstBtn: analogDst,
          dstId: portIndex,
          percMax: soft,
          percThreshold: 50,
          percDeadzone: 80,
        ));
        // R2/L2 -> click digital completo (plantarse fijo).
        addRule(BlueRetroMapEntry(
          srcBtn: trigSrc,
          dstBtn: clickDst,
          dstId: portIndex,
          percMax: 100,
          percThreshold: thresh,
          percDeadzone: 80,
        ));
        break;
      case GcTriggerMode.splitTriggerSoftBumperClick:
        // R2/L2 -> analógico suave.
        addRule(BlueRetroMapEntry(
          srcBtn: trigSrc,
          dstBtn: analogDst,
          dstId: portIndex,
          percMax: soft,
          percThreshold: 50,
          percDeadzone: 80,
        ));
        // R1/L1 -> click digital completo.
        addRule(BlueRetroMapEntry(
          srcBtn: bumpSrc,
          dstBtn: clickDst,
          dstId: portIndex,
          percMax: 100,
          percThreshold: 50,
          percDeadzone: 80,
        ));
        break;
      case GcTriggerMode.custom:
        break;
    }

    return copyWith(mappings: updated);
  }
}

/// Etiquetas amigables en español para entradas del mando Bluetooth y salidas de cada consola.
class BrButtonLabels {
  BrButtonLabels._();

  static const Map<int, String> sourceLabels = {
    BrPadBtn.lxLeft: 'Stick Izq ←',
    BrPadBtn.lxRight: 'Stick Izq →',
    BrPadBtn.lyDown: 'Stick Izq ↓',
    BrPadBtn.lyUp: 'Stick Izq ↑',
    BrPadBtn.rxLeft: 'Stick Der ←',
    BrPadBtn.rxRight: 'Stick Der →',
    BrPadBtn.ryDown: 'Stick Der ↓',
    BrPadBtn.ryUp: 'Stick Der ↑',
    BrPadBtn.ldLeft: 'Cruceta ←',
    BrPadBtn.ldRight: 'Cruceta →',
    BrPadBtn.ldDown: 'Cruceta ↓',
    BrPadBtn.ldUp: 'Cruceta ↑',
    BrPadBtn.rdLeft: 'Cruceta Der ←',
    BrPadBtn.rdRight: 'Cruceta Der →',
    BrPadBtn.rdDown: 'Cruceta Der ↓',
    BrPadBtn.rdUp: 'Cruceta Der ↑',
    BrPadBtn.rbLeft: 'X / Cuadrado (Izq)',
    BrPadBtn.rbRight: 'B / Círculo (Der)',
    BrPadBtn.rbDown: 'A / Cruz (Abajo)',
    BrPadBtn.rbUp: 'Y / Triángulo (Arriba)',
    BrPadBtn.mm: 'Start / Menú',
    BrPadBtn.ms: 'Select / View / -',
    BrPadBtn.mt: 'Home / Xbox / PS',
    BrPadBtn.mq: 'Share / Touchpad',
    BrPadBtn.lm: 'Gatillo L2 / LT',
    BrPadBtn.ls: 'Botón L1 / LB',
    BrPadBtn.lt: 'Botón Extra L4',
    BrPadBtn.lj: 'Click Stick Izq (L3)',
    BrPadBtn.rm: 'Gatillo R2 / RT',
    BrPadBtn.rs: 'Botón R1 / RB',
    BrPadBtn.rt: 'Botón Extra R4',
    BrPadBtn.rj: 'Click Stick Der (R3)',
  };

  static String sourceLabel(int id) => sourceLabels[id] ?? 'Botón #$id';

  static String destinationLabel(int id, EditorConsoleType console) {
    switch (console) {
      case EditorConsoleType.n64:
        return _n64Labels[id] ?? sourceLabel(id);
      case EditorConsoleType.gamecube:
        return _gcLabels[id] ?? sourceLabel(id);
      case EditorConsoleType.playstation:
        return _psLabels[id] ?? sourceLabel(id);
      case EditorConsoleType.generic:
        return sourceLabel(id);
    }
  }

  /// Lista de destinos relevantes para mostrar en el desplegable según la consola.
  static List<int> destinationChoices(EditorConsoleType console) {
    switch (console) {
      case EditorConsoleType.n64:
        return const [
          BrPadBtn.lxLeft,
          BrPadBtn.lxRight,
          BrPadBtn.lyDown,
          BrPadBtn.lyUp,
          BrPadBtn.rxLeft, // C-Izq
          BrPadBtn.rxRight, // C-Der
          BrPadBtn.ryDown, // C-Abajo
          BrPadBtn.ryUp, // C-Arriba
          BrPadBtn.ldLeft,
          BrPadBtn.ldRight,
          BrPadBtn.ldDown,
          BrPadBtn.ldUp,
          BrPadBtn.rbDown, // A
          BrPadBtn.rbLeft, // B
          BrPadBtn.mm, // Start
          BrPadBtn.lm, // Z
          BrPadBtn.ls, // L
          BrPadBtn.rs, // R
          BrPadBtn.mt, // Alternar Rumble/MemPak
          BrPadBtn.mq, // Cambiar banco MemPak
        ];
      case EditorConsoleType.gamecube:
        return const [
          BrPadBtn.lxLeft,
          BrPadBtn.lxRight,
          BrPadBtn.lyDown,
          BrPadBtn.lyUp,
          BrPadBtn.rxLeft, // C-Stick
          BrPadBtn.rxRight,
          BrPadBtn.ryDown,
          BrPadBtn.ryUp,
          BrPadBtn.ldLeft,
          BrPadBtn.ldRight,
          BrPadBtn.ldDown,
          BrPadBtn.ldUp,
          BrPadBtn.rbDown, // A
          BrPadBtn.rbLeft, // B
          BrPadBtn.rbRight, // X
          BrPadBtn.rbUp, // Y
          BrPadBtn.mm, // Start
          BrPadBtn.rs, // Z
          BrPadBtn.lm, // L Analógico (suave)
          BrPadBtn.lt, // L Click digital (fondo)
          BrPadBtn.rm, // R Analógico (suave)
          BrPadBtn.rt, // R Click digital (fondo)
          BrPadBtn.ms, // Alternar posición/nombre
        ];
      case EditorConsoleType.playstation:
        return const [
          BrPadBtn.lxLeft,
          BrPadBtn.lxRight,
          BrPadBtn.lyDown,
          BrPadBtn.lyUp,
          BrPadBtn.rxLeft,
          BrPadBtn.rxRight,
          BrPadBtn.ryDown,
          BrPadBtn.ryUp,
          BrPadBtn.ldLeft,
          BrPadBtn.ldRight,
          BrPadBtn.ldDown,
          BrPadBtn.ldUp,
          BrPadBtn.rbDown, // Cruz
          BrPadBtn.rbRight, // Círculo
          BrPadBtn.rbLeft, // Cuadrado
          BrPadBtn.rbUp, // Triángulo
          BrPadBtn.mm, // Start
          BrPadBtn.ms, // Select
          BrPadBtn.ls, // L1
          BrPadBtn.lm, // L2
          BrPadBtn.lj, // L3
          BrPadBtn.rs, // R1
          BrPadBtn.rm, // R2
          BrPadBtn.rj, // R3
        ];
      case EditorConsoleType.generic:
        return List<int>.generate(BrPadBtn.maxGamepadButtons, (i) => i);
    }
  }

  static const Map<int, String> _n64Labels = {
    BrPadBtn.lxLeft: 'N64 Stick ←',
    BrPadBtn.lxRight: 'N64 Stick →',
    BrPadBtn.lyDown: 'N64 Stick ↓',
    BrPadBtn.lyUp: 'N64 Stick ↑',
    BrPadBtn.rxLeft: 'N64 C-Izquierda',
    BrPadBtn.rxRight: 'N64 C-Derecha',
    BrPadBtn.ryDown: 'N64 C-Abajo',
    BrPadBtn.ryUp: 'N64 C-Arriba',
    BrPadBtn.ldLeft: 'N64 Cruceta ←',
    BrPadBtn.ldRight: 'N64 Cruceta →',
    BrPadBtn.ldDown: 'N64 Cruceta ↓',
    BrPadBtn.ldUp: 'N64 Cruceta ↑',
    BrPadBtn.rbDown: 'N64 Botón A',
    BrPadBtn.rbLeft: 'N64 Botón B',
    BrPadBtn.rbRight: 'N64 C-Abajo',
    BrPadBtn.rbUp: 'N64 C-Izquierda',
    BrPadBtn.mm: 'N64 Start',
    BrPadBtn.mt: 'Alternar Rumble / MemPak',
    BrPadBtn.mq: 'Cambiar Banco MemPak',
    BrPadBtn.lm: 'N64 Gatillo Z',
    BrPadBtn.ls: 'N64 Botón L',
    BrPadBtn.lt: 'N64 C-Arriba',
    BrPadBtn.rm: 'N64 Gatillo Z',
    BrPadBtn.rs: 'N64 Botón R',
    BrPadBtn.rt: 'N64 C-Derecha',
  };

  static const Map<int, String> _gcLabels = {
    BrPadBtn.lxLeft: 'GC Stick ←',
    BrPadBtn.lxRight: 'GC Stick →',
    BrPadBtn.lyDown: 'GC Stick ↓',
    BrPadBtn.lyUp: 'GC Stick ↑',
    BrPadBtn.rxLeft: 'GC C-Stick ←',
    BrPadBtn.rxRight: 'GC C-Stick →',
    BrPadBtn.ryDown: 'GC C-Stick ↓',
    BrPadBtn.ryUp: 'GC C-Stick ↑',
    BrPadBtn.ldLeft: 'GC Cruceta ←',
    BrPadBtn.ldRight: 'GC Cruceta →',
    BrPadBtn.ldDown: 'GC Cruceta ↓',
    BrPadBtn.ldUp: 'GC Cruceta ↑',
    BrPadBtn.rbDown: 'GC Botón A',
    BrPadBtn.rbLeft: 'GC Botón B',
    BrPadBtn.rbRight: 'GC Botón X',
    BrPadBtn.rbUp: 'GC Botón Y',
    BrPadBtn.mm: 'GC Start / Pausa',
    BrPadBtn.ms: 'Alternar A/B/X/Y (pos/nombre)',
    BrPadBtn.lm: 'GC L Analógico (Presión suave)',
    BrPadBtn.ls: 'GC Botón Z',
    BrPadBtn.lt: 'GC L Click Digital (Fondo)',
    BrPadBtn.rm: 'GC R Analógico (Presión suave)',
    BrPadBtn.rs: 'GC Botón Z',
    BrPadBtn.rt: 'GC R Click Digital (Fondo)',
  };

  static const Map<int, String> _psLabels = {
    BrPadBtn.lxLeft: 'PS Stick Izq ←',
    BrPadBtn.lxRight: 'PS Stick Izq →',
    BrPadBtn.lyDown: 'PS Stick Izq ↓',
    BrPadBtn.lyUp: 'PS Stick Izq ↑',
    BrPadBtn.rxLeft: 'PS Stick Der ←',
    BrPadBtn.rxRight: 'PS Stick Der →',
    BrPadBtn.ryDown: 'PS Stick Der ↓',
    BrPadBtn.ryUp: 'PS Stick Der ↑',
    BrPadBtn.ldLeft: 'PS Cruceta ←',
    BrPadBtn.ldRight: 'PS Cruceta →',
    BrPadBtn.ldDown: 'PS Cruceta ↓',
    BrPadBtn.ldUp: 'PS Cruceta ↑',
    BrPadBtn.rbDown: 'PS Cruz (✕)',
    BrPadBtn.rbRight: 'PS Círculo (○)',
    BrPadBtn.rbLeft: 'PS Cuadrado (□)',
    BrPadBtn.rbUp: 'PS Triángulo (△)',
    BrPadBtn.mm: 'PS Start',
    BrPadBtn.ms: 'PS Select',
    BrPadBtn.lm: 'PS L2',
    BrPadBtn.ls: 'PS L1',
    BrPadBtn.lj: 'PS L3',
    BrPadBtn.rm: 'PS R2',
    BrPadBtn.rs: 'PS R1',
    BrPadBtn.rj: 'PS R3',
  };
}
