import 'dart:typed_data';

import 'package:blueretro_controller/services/esp32_usb_flasher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Esp32RomProtocol & Esp32SlipDecoder', () {
    test('SLIP encode y decode con escapes 0xC0 y 0xDB en fragmentos', () {
      final raw = Uint8List.fromList([
        0x01,
        0x08,
        0xC0,
        0xDB,
        0xDC,
        0xDD,
        0x00,
        0xFF,
      ]);
      final encoded = Esp32RomProtocol.slipEncode(raw);
      expect(encoded.first, Esp32RomProtocol.slipEnd);
      expect(encoded.last, Esp32RomProtocol.slipEnd);

      // Alimentar byte por byte para validar decodificación en streaming.
      final decoder = Esp32SlipDecoder();
      final frames = <Uint8List>[];
      for (final b in encoded) {
        frames.addAll(decoder.addBytes([b]));
      }
      expect(frames.length, 1);
      expect(frames.first, orderedEquals(raw));
    });

    test('computeChecksum usa semilla 0xEF con XOR', () {
      expect(Esp32RomProtocol.computeChecksum([]), 0xEF);
      expect(Esp32RomProtocol.computeChecksum([0xEF]), 0x00);
      expect(Esp32RomProtocol.computeChecksum([0x01, 0x02, 0x04]), 0xEF ^ 0x07);
    });

    test('buildCommandPacket genera cabecera little-endian de 8 bytes', () {
      final payload = Uint8List.fromList([0xAA, 0xBB, 0xCC]);
      final pkt = Esp32RomProtocol.buildCommandPacket(
        opcode: Esp32RomProtocol.cmdFlashData,
        data: payload,
        checksum: 0x12345678,
      );
      expect(pkt.length, 11);
      expect(pkt[0], 0x00);
      expect(pkt[1], Esp32RomProtocol.cmdFlashData);
      final bd = ByteData.sublistView(pkt);
      expect(bd.getUint16(2, Endian.little), 3);
      expect(bd.getUint32(4, Endian.little), 0x12345678);
      expect(pkt.sublist(8), orderedEquals(payload));
    });

    test('padBlock rellena con 0xFF hasta 1024 bytes', () {
      final small = Uint8List.fromList([1, 2, 3, 4]);
      final padded = Esp32RomProtocol.padBlock(small);
      expect(padded.length, Esp32RomProtocol.flashWriteSize);
      expect(padded.sublist(0, 4), orderedEquals(small));
      expect(padded[4], 0xFF);
      expect(padded.last, 0xFF);
    });

    test('flashBeginPayload, flashDataPayload y flashEndPayload son exactos', () {
      final begin = Esp32RomProtocol.flashBeginPayload(
        eraseSize: 0x10000,
        numBlocks: 64,
        blockSize: 1024,
        offset: 0x10000,
      );
      final bdBegin = ByteData.sublistView(begin);
      expect(begin.length, 16);
      expect(bdBegin.getUint32(0, Endian.little), 0x10000);
      expect(bdBegin.getUint32(4, Endian.little), 64);
      expect(bdBegin.getUint32(8, Endian.little), 1024);
      expect(bdBegin.getUint32(12, Endian.little), 0x10000);

      final block = Esp32RomProtocol.padBlock(Uint8List.fromList([0x42]));
      final data = Esp32RomProtocol.flashDataPayload(
        paddedBlock: block,
        sequence: 7,
      );
      final bdData = ByteData.sublistView(data);
      expect(data.length, 16 + 1024);
      expect(bdData.getUint32(0, Endian.little), 1024);
      expect(bdData.getUint32(4, Endian.little), 7);
      expect(data[16], 0x42);
      expect(data[17], 0xFF);

      final endReboot = Esp32RomProtocol.flashEndPayload(reboot: true);
      expect(ByteData.sublistView(endReboot).getUint32(0, Endian.little), 0);

      final endStay = Esp32RomProtocol.flashEndPayload(reboot: false);
      expect(ByteData.sublistView(endStay).getUint32(0, Endian.little), 1);
    });

    test('BlueRetroFirmwareBundle define los 4 segmentos HW1 en offsets válidos para cada consola', () {
      for (final target in BlueRetroFirmwareTarget.values) {
        final segs = BlueRetroFirmwareBundle.fullFlashSegmentsFor(target);
        expect(segs.length, 4);
        expect(
          segs.map((s) => s.offset),
          orderedEquals([0x1000, 0x8000, 0xD000, 0x10000]),
        );
        expect(segs.last.assetPath, target.assetPath);
      }
      expect(BlueRetroFirmwareTarget.values.length, 22);
      expect(BlueRetroFirmwareBundle.allAssetPaths.length, 25);
    });
  });
}
