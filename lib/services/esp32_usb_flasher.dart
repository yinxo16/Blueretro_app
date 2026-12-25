import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:usb_serial/usb_serial.dart';

/// Segmento binario a grabar en una dirección específica de la flash del ESP32.
class Esp32FlashSegment {
  const Esp32FlashSegment({
    required this.name,
    required this.fileName,
    required this.assetPath,
    required this.offset,
  });

  final String name;
  final String fileName;
  final String assetPath;
  final int offset;

  String get offsetHex => '0x${offset.toRadixString(16)}';
}

/// Variantes de firmware BlueRetro HW1 embebidas en la app (las 22 consolas HW1).
///
/// Todas incluyen el protocolo de control de puertos BLE (`...9a0d`), modo
/// Hi-Z por software, corrección de zona muerta Xbox, corrección de 4 mandos
/// BLE simultáneos y persistencia en NVS.
enum BlueRetroFirmwareTarget {
  universal(
    label: 'Universal (Todas las consolas)',
    shortLabel: 'Universal',
    subtitle: 'Autodetección HW1 (N64, GameCube, PS1, PS2 y más)',
    fileName: 'BlueRetro_hw1_universal.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_universal.bin',
    isFeatured: true,
  ),
  n64(
    label: 'Nintendo 64 (N64)',
    shortLabel: 'N64',
    subtitle: 'Firmware dedicado HW1 para Nintendo 64',
    fileName: 'BlueRetro_hw1_n64.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_n64.bin',
    isFeatured: true,
  ),
  gamecube(
    label: 'GameCube (GC)',
    shortLabel: 'GameCube',
    subtitle: 'Firmware dedicado HW1 para Nintendo GameCube',
    fileName: 'BlueRetro_hw1_gamecube.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_gamecube.bin',
    isFeatured: true,
  ),
  playstation(
    label: 'PlayStation 1 / PlayStation 2',
    shortLabel: 'PS1 / PS2',
    subtitle: 'Firmware dedicado HW1 para PS1 y PS2',
    fileName: 'BlueRetro_hw1_playstation.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_playstation.bin',
    isFeatured: true,
  ),
  nes(
    label: 'NES / Famicom',
    shortLabel: 'NES',
    subtitle: 'Firmware dedicado HW1 para Nintendo Entertainment System',
    fileName: 'BlueRetro_hw1_nes.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_nes.bin',
  ),
  snes(
    label: 'Super Nintendo (SNES)',
    shortLabel: 'SNES',
    subtitle: 'Firmware dedicado HW1 para SNES / Super Famicom',
    fileName: 'BlueRetro_hw1_snes.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_snes.bin',
  ),
  genesis(
    label: 'Sega Genesis / Mega Drive',
    shortLabel: 'Genesis / MD',
    subtitle: 'Firmware dedicado HW1 para Sega Mega Drive / Genesis',
    fileName: 'BlueRetro_hw1_genesis.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_genesis.bin',
  ),
  saturn(
    label: 'Sega Saturn',
    shortLabel: 'Saturn',
    subtitle: 'Firmware dedicado HW1 para Sega Saturn',
    fileName: 'BlueRetro_hw1_saturn.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_saturn.bin',
  ),
  dreamcast(
    label: 'Sega Dreamcast',
    shortLabel: 'Dreamcast',
    subtitle: 'Firmware dedicado HW1 para Sega Dreamcast (Maple)',
    fileName: 'BlueRetro_hw1_dreamcast.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_dreamcast.bin',
  ),
  pcEngine(
    label: 'PC Engine / TurboGrafx-16',
    shortLabel: 'PC Engine',
    subtitle: 'Firmware dedicado HW1 para PC Engine / TG-16',
    fileName: 'BlueRetro_hw1_pc_engine.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_pc_engine.bin',
  ),
  real3do(
    label: '3DO Interactive Multiplayer',
    shortLabel: '3DO',
    subtitle: 'Firmware dedicado HW1 para 3DO',
    fileName: 'BlueRetro_hw1_3do.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_3do.bin',
  ),
  jaguar(
    label: 'Atari Jaguar',
    shortLabel: 'Jaguar',
    subtitle: 'Firmware dedicado HW1 para Atari Jaguar',
    fileName: 'BlueRetro_hw1_jaguar.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_jaguar.bin',
  ),
  cdi(
    label: 'Philips CD-i',
    shortLabel: 'CD-i',
    subtitle: 'Firmware dedicado HW1 para Philips CD-i',
    fileName: 'BlueRetro_hw1_cdi.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_cdi.bin',
  ),
  pcfx(
    label: 'NEC PC-FX',
    shortLabel: 'PC-FX',
    subtitle: 'Firmware dedicado HW1 para NEC PC-FX',
    fileName: 'BlueRetro_hw1_pcfx.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_pcfx.bin',
  ),
  virtualboy(
    label: 'Nintendo Virtual Boy',
    shortLabel: 'Virtual Boy',
    subtitle: 'Firmware dedicado HW1 para Virtual Boy',
    fileName: 'BlueRetro_hw1_virtualboy.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_virtualboy.bin',
  ),
  wiiExtension(
    label: 'Wii Extension (NES/SNES Classic)',
    shortLabel: 'Wii Ext',
    subtitle: 'Firmware dedicado HW1 para puertos Wii Extension / Classic Mini',
    fileName: 'BlueRetro_hw1_wii_extension.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_wii_extension.bin',
  ),
  gbahd(
    label: 'GBA Consolizer / GBAHD',
    shortLabel: 'GBAHD',
    subtitle: 'Firmware dedicado HW1 para Game Boy Advance HD',
    fileName: 'BlueRetro_hw1_gbahd.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_gbahd.bin',
  ),
  jvsArcade(
    label: 'JVS Arcade',
    shortLabel: 'JVS Arcade',
    subtitle: 'Firmware dedicado HW1 para cabinas Arcade JVS',
    fileName: 'BlueRetro_hw1_jvs_arcade.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_jvs_arcade.bin',
  ),
  parallel1p(
    label: 'Parallel 1P (5V Push-Pull)',
    shortLabel: 'Parallel 1P',
    subtitle: 'Atari, Master System, Neo Geo, C64, Amiga (1 jugador)',
    fileName: 'BlueRetro_hw1_parallel_1p.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_parallel_1p.bin',
  ),
  parallel1p3v3(
    label: 'Parallel 1P (3.3V Open-Drain)',
    shortLabel: 'Parallel 1P 3.3V',
    subtitle: 'Consolas paralelas 3.3V (1 jugador)',
    fileName: 'BlueRetro_hw1_parallel_1p_3v3.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_parallel_1p_3v3.bin',
  ),
  parallel2p(
    label: 'Parallel 2P (5V Push-Pull)',
    shortLabel: 'Parallel 2P',
    subtitle: 'Atari, Master System, Neo Geo, C64, Amiga (2 jugadores)',
    fileName: 'BlueRetro_hw1_parallel_2p.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_parallel_2p.bin',
  ),
  parallel2p3v3(
    label: 'Parallel 2P (3.3V Open-Drain)',
    shortLabel: 'Parallel 2P 3.3V',
    subtitle: 'Consolas paralelas 3.3V (2 jugadores)',
    fileName: 'BlueRetro_hw1_parallel_2p_3v3.bin',
    assetPath: 'assets/firmware/BlueRetro_hw1_parallel_2p_3v3.bin',
  );

  const BlueRetroFirmwareTarget({
    required this.label,
    required this.shortLabel,
    required this.subtitle,
    required this.fileName,
    required this.assetPath,
    this.isFeatured = false,
  });

  final String label;
  final String shortLabel;
  final String subtitle;
  final String fileName;
  final String assetPath;
  final bool isFeatured;

  static List<BlueRetroFirmwareTarget> get featured =>
      values.where((t) => t.isFeatured).toList(growable: false);
}

/// Conjunto completo de archivos BlueRetro HW1 embebidos en el APK
/// (mismas direcciones de `build/flash_args` de ESP-IDF).
class BlueRetroFirmwareBundle {
  BlueRetroFirmwareBundle._();

  static const String appAssetPath =
      'assets/firmware/BlueRetro_hw1_universal.bin';

  static const List<Esp32FlashSegment> commonSegments = [
    Esp32FlashSegment(
      name: 'Bootloader',
      fileName: 'bootloader.bin',
      assetPath: 'assets/firmware/bootloader.bin',
      offset: 0x1000,
    ),
    Esp32FlashSegment(
      name: 'Tabla de particiones',
      fileName: 'partition-table.bin',
      assetPath: 'assets/firmware/partition-table.bin',
      offset: 0x8000,
    ),
    Esp32FlashSegment(
      name: 'OTA Data inicial',
      fileName: 'ota_data_initial.bin',
      assetPath: 'assets/firmware/ota_data_initial.bin',
      offset: 0xD000,
    ),
  ];

  static List<Esp32FlashSegment> fullFlashSegmentsFor(
    BlueRetroFirmwareTarget target,
  ) {
    return [
      ...commonSegments,
      Esp32FlashSegment(
        name: 'BlueRetro HW1 · ${target.shortLabel}',
        fileName: target.fileName,
        assetPath: target.assetPath,
        offset: 0x10000,
      ),
    ];
  }

  static List<Esp32FlashSegment> get fullFlashSegments =>
      fullFlashSegmentsFor(BlueRetroFirmwareTarget.universal);

  static List<String> get allAssetPaths => [
        for (final s in commonSegments) s.assetPath,
        for (final t in BlueRetroFirmwareTarget.values) t.assetPath,
      ];

  static List<String> get allFileNames => [
        for (final s in commonSegments) s.fileName,
        for (final t in BlueRetroFirmwareTarget.values) t.fileName,
      ];

  static Future<Uint8List> loadAsset(String path) async {
    final bd = await rootBundle.load(path);
    return bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes);
  }
}

/// Códigos y utilidades puras del protocolo SLIP del ROM Bootloader de ESP32
/// (compatibles byte a byte con `esptool.py`).
class Esp32RomProtocol {
  Esp32RomProtocol._();

  static const int slipEnd = 0xC0;
  static const int slipEsc = 0xDB;
  static const int slipEscEnd = 0xDC;
  static const int slipEscEsc = 0xDD;

  static const int checksumMagic = 0xEF;
  static const int flashWriteSize = 0x400; // 1024 bytes por bloque en ROM ESP32

  static const int cmdFlashBegin = 0x02;
  static const int cmdFlashData = 0x03;
  static const int cmdFlashEnd = 0x04;
  static const int cmdSync = 0x08;
  static const int cmdSpiSetParams = 0x0B;
  static const int cmdSpiAttach = 0x0D;
  static const int cmdChangeBaud = 0x0F;

  /// Calcula el checksum XOR estilo ROM (`0xEF ^ b0 ^ b1 ^ ...`).
  static int computeChecksum(List<int> data) {
    var state = checksumMagic;
    for (final b in data) {
      state ^= (b & 0xFF);
    }
    return state & 0xFF;
  }

  /// Empaqueta una trama SLIP con delimitadores `0xC0` y escapes `0xDB`.
  static Uint8List slipEncode(Uint8List packet) {
    final out = BytesBuilder(copy: false);
    out.addByte(slipEnd);
    for (final b in packet) {
      if (b == slipEnd) {
        out.addByte(slipEsc);
        out.addByte(slipEscEnd);
      } else if (b == slipEsc) {
        out.addByte(slipEsc);
        out.addByte(slipEscEsc);
      } else {
        out.addByte(b);
      }
    }
    out.addByte(slipEnd);
    return out.toBytes();
  }

  /// Construye un paquete de comando ESP32 ROM (cabecera 8 bytes LE + datos).
  static Uint8List buildCommandPacket({
    required int opcode,
    required Uint8List data,
    int checksum = 0,
  }) {
    final buf = Uint8List(8 + data.length);
    final bd = ByteData.sublistView(buf);
    bd.setUint8(0, 0x00); // direction: request
    bd.setUint8(1, opcode & 0xFF);
    bd.setUint16(2, data.length, Endian.little);
    bd.setUint32(4, checksum, Endian.little);
    buf.setRange(8, 8 + data.length, data);
    return buf;
  }

  /// Payload de 36 bytes del comando SYNC (`0x08`).
  static Uint8List syncPayload() {
    final payload = Uint8List(36);
    payload[0] = 0x07;
    payload[1] = 0x07;
    payload[2] = 0x12;
    payload[3] = 0x20;
    for (var i = 4; i < 36; i++) {
      payload[i] = 0x55;
    }
    return payload;
  }

  /// Payload de 8 bytes para `SPI_ATTACH (0x0D)` en ROM ESP32 (pines por defecto).
  static Uint8List spiAttachPayload() => Uint8List(8);

  /// Payload de 24 bytes para `SPI_SET_PARAMS (0x0B)` (flash 4 MB estándar).
  static Uint8List spiSetParamsPayload({int flashSizeBytes = 4 * 1024 * 1024}) {
    final buf = Uint8List(24);
    final bd = ByteData.sublistView(buf);
    bd.setUint32(0, 0, Endian.little); // fl_id
    bd.setUint32(4, flashSizeBytes, Endian.little); // total_size
    bd.setUint32(8, 64 * 1024, Endian.little); // block_size
    bd.setUint32(12, 4 * 1024, Endian.little); // sector_size
    bd.setUint32(16, 256, Endian.little); // page_size
    bd.setUint32(20, 0xFFFF, Endian.little); // status_mask
    return buf;
  }

  /// Payload de 8 bytes para `CHANGE_BAUDRATE (0x0F)` en modo ROM.
  static Uint8List changeBaudPayload(int newBaud) {
    final buf = Uint8List(8);
    final bd = ByteData.sublistView(buf);
    bd.setUint32(0, newBaud, Endian.little);
    bd.setUint32(4, 0, Endian.little); // 0 en ROM (sin stub)
    return buf;
  }

  /// Payload de 16 bytes para `FLASH_BEGIN (0x02)` en ESP32 ROM.
  static Uint8List flashBeginPayload({
    required int eraseSize,
    required int numBlocks,
    required int blockSize,
    required int offset,
  }) {
    final buf = Uint8List(16);
    final bd = ByteData.sublistView(buf);
    bd.setUint32(0, eraseSize, Endian.little);
    bd.setUint32(4, numBlocks, Endian.little);
    bd.setUint32(8, blockSize, Endian.little);
    bd.setUint32(12, offset, Endian.little);
    return buf;
  }

  /// Payload para `FLASH_DATA (0x03)`: 16 bytes de subcabecera + bloque de 1024 bytes.
  static Uint8List flashDataPayload({
    required Uint8List paddedBlock,
    required int sequence,
  }) {
    final buf = Uint8List(16 + paddedBlock.length);
    final bd = ByteData.sublistView(buf);
    bd.setUint32(0, paddedBlock.length, Endian.little);
    bd.setUint32(4, sequence, Endian.little);
    bd.setUint32(8, 0, Endian.little);
    bd.setUint32(12, 0, Endian.little);
    buf.setRange(16, buf.length, paddedBlock);
    return buf;
  }

  /// Payload de 4 bytes para `FLASH_END (0x04)` (`0` = reiniciar, `1` = seguir en bootloader).
  static Uint8List flashEndPayload({required bool reboot}) {
    final buf = Uint8List(4);
    final bd = ByteData.sublistView(buf);
    bd.setUint32(0, reboot ? 0 : 1, Endian.little);
    return buf;
  }

  /// Rellena un bloque con `0xFF` hasta [blockSize].
  static Uint8List padBlock(Uint8List chunk, {int blockSize = flashWriteSize}) {
    if (chunk.length == blockSize) {
      return chunk;
    }
    final padded = Uint8List(blockSize)..fillRange(0, blockSize, 0xFF);
    padded.setRange(0, chunk.length, chunk);
    return padded;
  }
}

/// Decodificador SLIP en streaming para tramas recibidas por USB serie.
class Esp32SlipDecoder {
  final List<int> _current = <int>[];
  bool _inFrame = false;
  bool _escaping = false;

  /// Procesa un fragmento de bytes y retorna las tramas SLIP completas halladas.
  List<Uint8List> addBytes(List<int> chunk) {
    final frames = <Uint8List>[];
    for (final b in chunk) {
      if (b == Esp32RomProtocol.slipEnd) {
        if (_inFrame && _current.isNotEmpty) {
          frames.add(Uint8List.fromList(_current));
          _current.clear();
        }
        _inFrame = true;
        _escaping = false;
      } else if (_inFrame) {
        if (_escaping) {
          _escaping = false;
          if (b == Esp32RomProtocol.slipEscEnd) {
            _current.add(Esp32RomProtocol.slipEnd);
          } else if (b == Esp32RomProtocol.slipEscEsc) {
            _current.add(Esp32RomProtocol.slipEsc);
          } else {
            _current.add(b);
          }
        } else if (b == Esp32RomProtocol.slipEsc) {
          _escaping = true;
        } else {
          _current.add(b);
        }
      }
    }
    return frames;
  }

  void reset() {
    _current.clear();
    _inFrame = false;
    _escaping = false;
  }
}

/// Flasheador nativo de ESP32 por USB OTG en Android usando el protocolo
/// oficial del ROM Bootloader (SLIP sobre `usb_serial`).
class Esp32UsbFlasher {
  final _decoder = Esp32SlipDecoder();
  final _frameQueue = <Uint8List>[];
  Completer<Uint8List>? _frameWaiter;

  /// Lista dispositivos USB-Serie conectados al teléfono por OTG.
  Future<List<UsbDevice>> listDevices() async {
    return UsbSerial.listDevices();
  }

  /// Flashea los archivos de BlueRetro HW1 seleccionados ([target]) en el ESP32.
  Future<void> flashBlueRetro({
    required UsbDevice device,
    BlueRetroFirmwareTarget target = BlueRetroFirmwareTarget.universal,
    int flashBaudRate = 460800,
    Future<Uint8List> Function(String fileName)? fileLoader,
    required void Function(double progress, String status) onProgress,
    required void Function(String line) onLog,
    bool Function()? isCancelled,
  }) async {
    UsbPort? port;
    StreamSubscription<Uint8List>? rxSub;

    try {
      final session = await _openAndSyncBootloader(
        device: device,
        onProgress: onProgress,
        onLog: onLog,
        isCancelled: isCancelled,
      );
      port = session.port;
      rxSub = session.rxSub;

      // Subir velocidad opcionalmente si se seleccionó > 115200.
      if (flashBaudRate > 115200) {
        try {
          onLog('Cambiando velocidad a $flashBaudRate baudios...');
          await _sendCommand(
            port,
            opcode: Esp32RomProtocol.cmdChangeBaud,
            data: Esp32RomProtocol.changeBaudPayload(flashBaudRate),
            timeout: const Duration(seconds: 2),
          );
          await port.setPortParameters(
            flashBaudRate,
            UsbPort.DATABITS_8,
            UsbPort.STOPBITS_1,
            UsbPort.PARITY_NONE,
          );
          await Future<void>.delayed(const Duration(milliseconds: 80));
          _clearRxQueue();
          onLog('Velocidad cambiada a $flashBaudRate baudios.');
        } catch (_) {
          onLog('No se pudo subir a $flashBaudRate baudios; continuando a 115200.');
          await port.setPortParameters(
            115200,
            UsbPort.DATABITS_8,
            UsbPort.STOPBITS_1,
            UsbPort.PARITY_NONE,
          );
        }
      }

      // Cargar los 4 binarios desde la carpeta data local (o assets como respaldo).
      final segments = BlueRetroFirmwareBundle.fullFlashSegmentsFor(target);
      final loaded = <(Esp32FlashSegment, Uint8List)>[];
      var totalBlocks = 0;
      for (final seg in segments) {
        final bytes = fileLoader != null
            ? await fileLoader(seg.fileName)
            : await BlueRetroFirmwareBundle.loadAsset(seg.assetPath);
        loaded.add((seg, bytes));
        totalBlocks += (bytes.length + Esp32RomProtocol.flashWriteSize - 1) ~/
            Esp32RomProtocol.flashWriteSize;
      }

      onLog('Firmware seleccionado: ${target.label} (${target.fileName}).');
      var blocksWritten = 0;

      for (final (seg, bytes) in loaded) {
        if (isCancelled?.call() ?? false) {
          throw StateError('Flasheo cancelado por el usuario.');
        }

        final numBlocks =
            (bytes.length + Esp32RomProtocol.flashWriteSize - 1) ~/
                Esp32RomProtocol.flashWriteSize;
        final kb = (bytes.length / 1024).toStringAsFixed(1);

        onLog('Borrando y preparando ${seg.name} en ${seg.offsetHex} ($kb KB, $numBlocks bloques)...');
        onProgress(
          0.08 + (blocksWritten / totalBlocks) * 0.88,
          'Borrando región ${seg.name} (${seg.offsetHex})...',
        );

        // El ROM ESP32 borra la región durante FLASH_BEGIN; dar timeout generoso.
        final eraseTimeoutSecs = (bytes.length / (1024 * 1024) * 30).ceil().clamp(10, 45);
        await _sendCommand(
          port,
          opcode: Esp32RomProtocol.cmdFlashBegin,
          data: Esp32RomProtocol.flashBeginPayload(
            eraseSize: bytes.length,
            numBlocks: numBlocks,
            blockSize: Esp32RomProtocol.flashWriteSize,
            offset: seg.offset,
          ),
          timeout: Duration(seconds: eraseTimeoutSecs),
        );

        for (var seq = 0; seq < numBlocks; seq++) {
          if (isCancelled?.call() ?? false) {
            throw StateError('Flasheo cancelado por el usuario.');
          }

          final start = seq * Esp32RomProtocol.flashWriteSize;
          final end = (start + Esp32RomProtocol.flashWriteSize > bytes.length)
              ? bytes.length
              : start + Esp32RomProtocol.flashWriteSize;
          final block = Esp32RomProtocol.padBlock(bytes.sublist(start, end));
          final chk = Esp32RomProtocol.computeChecksum(block);

          var ok = false;
          Object? lastErr;
          for (var retry = 0; retry < 3; retry++) {
            try {
              await _sendCommand(
                port,
                opcode: Esp32RomProtocol.cmdFlashData,
                data: Esp32RomProtocol.flashDataPayload(
                  paddedBlock: block,
                  sequence: seq,
                ),
                checksum: chk,
                timeout: const Duration(seconds: 5),
              );
              ok = true;
              break;
            } catch (e) {
              lastErr = e;
              _clearRxQueue();
            }
          }
          if (!ok) {
            throw StateError(
              'Error escribiendo bloque $seq de ${seg.name}: $lastErr',
            );
          }

          blocksWritten++;
          final pct = 0.08 + (blocksWritten / totalBlocks) * 0.88;
          onProgress(
            pct,
            'Flasheando ${seg.name}: ${seq + 1}/$numBlocks (${(pct * 100).toStringAsFixed(0)}%)',
          );
        }

        onLog('✓ ${seg.name} grabado en ${seg.offsetHex}.');
      }

      // Finalizar y reiniciar ESP32 hacia BlueRetro.
      onProgress(0.98, 'Finalizando y reiniciando ESP32...');
      onLog('Enviando FLASH_END y reiniciando ESP32...');
      try {
        await _sendCommand(
          port,
          opcode: Esp32RomProtocol.cmdFlashEnd,
          data: Esp32RomProtocol.flashEndPayload(reboot: true),
          timeout: const Duration(seconds: 3),
        );
      } catch (_) {
        // Algunos ESP32 reinician antes de enviar respuesta a FLASH_END.
      }

      await _hardReset(port);
      onLog('¡Flasheo completado! El ESP32 arrancó con BlueRetro HW1 (${target.shortLabel}).');
      onProgress(1.0, '¡Flasheo de ${target.shortLabel} completado con éxito!');
    } finally {
      await rxSub?.cancel();
      try {
        await port?.close();
      } catch (_) {}
    }
  }

  /// Formatea y borra por completo la memoria flash SPI del ESP32 (4 MB por defecto),
  /// eliminando BlueRetro, bootloader, tabla de particiones, NVS y mandos guardados.
  Future<void> eraseFlash({
    required UsbDevice device,
    int flashSizeBytes = 4 * 1024 * 1024,
    int chunkSizeBytes = 256 * 1024,
    required void Function(double progress, String status) onProgress,
    required void Function(String line) onLog,
    bool Function()? isCancelled,
  }) async {
    UsbPort? port;
    StreamSubscription<Uint8List>? rxSub;

    try {
      final session = await _openAndSyncBootloader(
        device: device,
        flashSizeBytes: flashSizeBytes,
        onProgress: onProgress,
        onLog: onLog,
        isCancelled: isCancelled,
      );
      port = session.port;
      rxSub = session.rxSub;

      final totalChunks = (flashSizeBytes + chunkSizeBytes - 1) ~/ chunkSizeBytes;
      final totalMb = (flashSizeBytes / (1024 * 1024)).toStringAsFixed(0);
      onLog('Iniciando borrado completo de Flash ($totalMb MB en $totalChunks bloques de ${chunkSizeBytes ~/ 1024} KB)...');

      for (var i = 0; i < totalChunks; i++) {
        if (isCancelled?.call() ?? false) {
          throw StateError('Formateo cancelado por el usuario.');
        }

        final offset = i * chunkSizeBytes;
        final remaining = flashSizeBytes - offset;
        final eraseLen = remaining < chunkSizeBytes ? remaining : chunkSizeBytes;
        final numBlocks =
            (eraseLen + Esp32RomProtocol.flashWriteSize - 1) ~/
                Esp32RomProtocol.flashWriteSize;
        final offHex = '0x${offset.toRadixString(16).padLeft(6, '0')}';

        final pct = 0.08 + (i / totalChunks) * 0.88;
        onProgress(
          pct,
          'Borrando flash $offHex (${i + 1}/$totalChunks)...',
        );
        onLog('Borrando región $offHex (${eraseLen ~/ 1024} KB)...');

        await _sendCommand(
          port,
          opcode: Esp32RomProtocol.cmdFlashBegin,
          data: Esp32RomProtocol.flashBeginPayload(
            eraseSize: eraseLen,
            numBlocks: numBlocks,
            blockSize: Esp32RomProtocol.flashWriteSize,
            offset: offset,
          ),
          timeout: const Duration(seconds: 20),
        );
      }

      onProgress(0.98, 'Finalizando formateo del ESP32...');
      try {
        await _sendCommand(
          port,
          opcode: Esp32RomProtocol.cmdFlashEnd,
          data: Esp32RomProtocol.flashEndPayload(reboot: false),
          timeout: const Duration(seconds: 3),
        );
      } catch (_) {}

      await _hardReset(port);
      onLog('✓ Flash borrada por completo ($totalMb MB en 0xFF). BlueRetro fue eliminado del ESP32.');
      onProgress(1.0, '¡ESP32 formateado con éxito! Memoria flash vacía.');
    } finally {
      await rxSub?.cancel();
      try {
        await port?.close();
      } catch (_) {}
    }
  }

  Future<({UsbPort port, StreamSubscription<Uint8List>? rxSub})>
      _openAndSyncBootloader({
    required UsbDevice device,
    int flashSizeBytes = 4 * 1024 * 1024,
    required void Function(double progress, String status) onProgress,
    required void Function(String line) onLog,
    bool Function()? isCancelled,
  }) async {
    onProgress(0.0, 'Abriendo puerto USB-Serie...');
    onLog(
      'Conectando a ${device.productName ?? 'ESP32 USB'} (VID:${device.vid?.toRadixString(16)} PID:${device.pid?.toRadixString(16)})...',
    );

    final port = await device.create();
    if (port == null) {
      throw StateError(
        'No se pudo crear el puerto USB-Serie. Verifica el permiso USB.',
      );
    }

    final opened = await port.open();
    if (!opened) {
      throw StateError('No se pudo abrir el puerto USB-Serie.');
    }

    await port.setFlowControl(UsbPort.FLOW_CONTROL_OFF);
    await port.setPortParameters(
      115200,
      UsbPort.DATABITS_8,
      UsbPort.STOPBITS_1,
      UsbPort.PARITY_NONE,
    );

    _decoder.reset();
    _frameQueue.clear();
    final rxSub = port.inputStream?.listen((chunk) {
      for (final frame in _decoder.addBytes(chunk)) {
        if (_frameWaiter != null && !_frameWaiter!.isCompleted) {
          final waiter = _frameWaiter!;
          _frameWaiter = null;
          waiter.complete(frame);
        } else {
          _frameQueue.add(frame);
        }
      }
    });

    try {
      // Secuencia clásica de auto-reset DTR/RTS para entrar en modo bootloader.
      onProgress(0.02, 'Entrando en modo bootloader del ESP32...');
      onLog(
        'Enviando secuencia DTR/RTS (si no sincroniza, mantén presionado BOOT en tu ESP32)...',
      );
      await _enterBootloader(port);

      // Sincronizar con el ROM Bootloader (hasta 12 intentos).
      var synced = false;
      for (var attempt = 1; attempt <= 12; attempt++) {
        if (isCancelled?.call() ?? false) {
          throw StateError('Operación cancelada por el usuario.');
        }
        onLog('Sincronizando con ESP32 (intento $attempt/12)...');
        if (attempt == 5 || attempt == 9) {
          await _enterBootloader(port);
        }
        try {
          _clearRxQueue();
          await _sendCommand(
            port,
            opcode: Esp32RomProtocol.cmdSync,
            data: Esp32RomProtocol.syncPayload(),
            timeout: const Duration(milliseconds: 450),
          );
          // Drenar las 7 respuestas adicionales de SYNC del ROM ESP32.
          await Future<void>.delayed(const Duration(milliseconds: 120));
          _clearRxQueue();
          synced = true;
          break;
        } catch (_) {
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
      }

      if (!synced) {
        throw StateError(
          'No respondió el bootloader del ESP32. Desconecta/reconecta el cable OTG o mantén presionado el botón BOOT mientras inicias el proceso.',
        );
      }

      onLog('¡ESP32 sincronizado en modo bootloader!');
      onProgress(0.06, 'Configurando memoria Flash SPI...');

      // Adjuntar pines SPI Flash por defecto (obligatorio en ESP32 ROM).
      await _sendCommand(
        port,
        opcode: Esp32RomProtocol.cmdSpiAttach,
        data: Esp32RomProtocol.spiAttachPayload(),
        timeout: const Duration(seconds: 3),
      );
      await _sendCommand(
        port,
        opcode: Esp32RomProtocol.cmdSpiSetParams,
        data: Esp32RomProtocol.spiSetParamsPayload(
          flashSizeBytes: flashSizeBytes,
        ),
        timeout: const Duration(seconds: 3),
      );
      onLog('SPI Flash configurada (${flashSizeBytes ~/ (1024 * 1024)} MB).');

      return (port: port, rxSub: rxSub);
    } catch (_) {
      await rxSub?.cancel();
      try {
        await port.close();
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _enterBootloader(UsbPort port) async {
    // Secuencia estándar esptool ClassicReset (EN=RTS, IO0=DTR en placas DevKit/NodeMCU).
    await port.setDTR(false);
    await port.setRTS(true);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await port.setDTR(true);
    await port.setRTS(false);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await port.setDTR(false);
    await Future<void>.delayed(const Duration(milliseconds: 80));
  }

  Future<void> _hardReset(UsbPort port) async {
    try {
      await port.setDTR(false);
      await port.setRTS(true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await port.setRTS(false);
    } catch (_) {}
  }

  void _clearRxQueue() {
    _frameQueue.clear();
    _decoder.reset();
  }

  Future<Uint8List> _readFrame(Duration timeout) async {
    if (_frameQueue.isNotEmpty) {
      return _frameQueue.removeAt(0);
    }
    final completer = Completer<Uint8List>();
    _frameWaiter = completer;
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        if (identical(_frameWaiter, completer)) {
          _frameWaiter = null;
        }
        throw TimeoutException('Sin respuesta del bootloader ESP32.');
      },
    );
  }

  Future<void> _sendCommand(
    UsbPort port, {
    required int opcode,
    required Uint8List data,
    int checksum = 0,
    required Duration timeout,
  }) async {
    final rawPkt = Esp32RomProtocol.buildCommandPacket(
      opcode: opcode,
      data: data,
      checksum: checksum,
    );
    final slipPkt = Esp32RomProtocol.slipEncode(rawPkt);
    await port.write(slipPkt);

    final deadline = DateTime.now().add(timeout);
    while (true) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining.isNegative || remaining == Duration.zero) {
        throw TimeoutException(
          'Tiempo agotado esperando respuesta al comando 0x${opcode.toRadixString(16)}.',
        );
      }

      final frame = await _readFrame(remaining);
      if (frame.length < 10) {
        continue;
      }
      final bd = ByteData.sublistView(frame);
      final respDir = bd.getUint8(0);
      final respOp = bd.getUint8(1);
      if (respDir != 0x01) {
        continue;
      }
      if (respOp != opcode) {
        continue;
      }

      // En ESP32 ROM: payload[0] = status (0 OK), payload[1] = código de error.
      final status = frame[8];
      final errCode = frame[9];
      if (status != 0) {
        throw StateError(
          'Error ROM ESP32 en comando 0x${opcode.toRadixString(16)}: status=0x${status.toRadixString(16)}, err=0x${errCode.toRadixString(16)}',
        );
      }
      return;
    }
  }
}
