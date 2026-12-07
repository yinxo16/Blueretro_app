import 'package:flutter_test/flutter_test.dart';
import 'package:blueretro_controller/models/blueretro_protocol.dart';

void main() {
  group('BlueRetroFrame 4-byte protocol', () {
    test('encodes status request (0x01) for ports 0..3', () {
      expect(BlueRetroFrame.encodeGetStatus(0), [0x01, 0x00, 0x00, 0x00]);
      expect(BlueRetroFrame.encodeGetStatus(3), [0x01, 0x03, 0x00, 0x00]);
    });

    test('encodes set port command (0x02) for Wired Hi-Z and BT modes', () {
      expect(
        BlueRetroFrame.encodeSetPort(
          portIndex: 0,
          mode: PortMode.wiredHiZ,
          preset: MappingPreset.xbox,
        ),
        [0x02, 0x00, 0x00, 0x00],
      );
      expect(
        BlueRetroFrame.encodeSetPort(
          portIndex: 1,
          mode: PortMode.bluetooth,
          preset: MappingPreset.nintendoSwitch,
        ),
        [0x02, 0x01, 0x01, 0x01],
      );
      expect(
        BlueRetroFrame.encodeSetPort(
          portIndex: 2,
          mode: PortMode.bluetooth,
          preset: MappingPreset.ps4,
        ),
        [0x02, 0x02, 0x01, 0x02],
      );
    });

    test('rejects out-of-range port indices', () {
      expect(() => BlueRetroFrame.encodeGetStatus(-1), throwsRangeError);
      expect(() => BlueRetroFrame.encodeGetStatus(4), throwsRangeError);
    });

    test('decodes valid 4-byte notifications and rejects invalid payloads', () {
      final decoded = BlueRetroFrame.tryDecode([0x01, 0x02, 0x00, 0x02]);
      expect(decoded, isNotNull);
      expect(decoded!.command, PortCtrlCmd.getStatus);
      expect(decoded.portIndex, 2);
      expect(decoded.mode, PortMode.wiredHiZ);
      expect(decoded.preset, MappingPreset.ps4);
      expect(decoded.toHexString(), '0x01 0x02 0x00 0x02');

      expect(BlueRetroFrame.tryDecode([0x01, 0x00, 0x00]), isNull);
      expect(BlueRetroFrame.tryDecode([0x99, 0x00, 0x00, 0x00]), isNull);
      expect(BlueRetroFrame.tryDecode([0x02, 0x04, 0x01, 0x00]), isNull);
      expect(BlueRetroFrame.tryDecode([0x02, 0x00, 0x02, 0x00]), isNull);
      expect(BlueRetroFrame.tryDecode([0x02, 0x00, 0x01, 0x05]), isNull);
    });
  });

  group('SavedPortProfile JSON serialization', () {
    test('round-trips 4-port profile cleanly', () {
      const profile = SavedPortProfile(
        id: 'test_1',
        name: 'P1 Cable + P2 PS4',
        ports: [
          PortConfig(
            portIndex: 0,
            mode: PortMode.wiredHiZ,
            preset: MappingPreset.xbox,
          ),
          PortConfig(
            portIndex: 1,
            mode: PortMode.bluetooth,
            preset: MappingPreset.ps4,
          ),
          PortConfig(
            portIndex: 2,
            mode: PortMode.bluetooth,
            preset: MappingPreset.nintendoSwitch,
          ),
          PortConfig(
            portIndex: 3,
            mode: PortMode.wiredHiZ,
            preset: MappingPreset.ps4,
          ),
        ],
      );

      final restored = SavedPortProfile.fromJson(profile.toJson());
      expect(restored.id, profile.id);
      expect(restored.name, profile.name);
      expect(restored.ports.length, 4);
      expect(restored.ports[0].mode, PortMode.wiredHiZ);
      expect(restored.ports[1].preset, MappingPreset.ps4);
      expect(restored.ports[2].preset, MappingPreset.nintendoSwitch);
      expect(restored.ports[3].mode, PortMode.wiredHiZ);
    });
  });
}
