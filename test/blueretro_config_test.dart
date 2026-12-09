import 'package:blueretro_controller/models/blueretro_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BlueRetroConfig binary encode/decode', () {
    test('GlobalConfig y OutputConfig hacen round-trip exacto', () {
      const g = BlueRetroGlobalConfig(
        systemCfg: 15,
        multitapCfg: 0,
        inquiryMode: 1,
        bankSel: 2,
      );
      final gDec = BlueRetroGlobalConfig.decode(g.encode());
      expect(gDec.systemCfg, 15);
      expect(gDec.inquiryMode, 1);
      expect(gDec.bankSel, 2);

      const o = BlueRetroOutputConfig(
        devMode: BrDeviceMode.gamePadAlt,
        accMode: BrAccessoryMode.rumble,
      );
      final oDec = BlueRetroOutputConfig.decode(o.encode());
      expect(oDec.devMode, BrDeviceMode.gamePadAlt);
      expect(oDec.accMode, BrAccessoryMode.rumble);
    });

    test('InputConfig codifica cabecera de 3 bytes + 8 bytes por regla', () {
      final cfg = BlueRetroInputConfig.defaultForPort(1);
      final bytes = cfg.encode();
      expect(bytes.length, 3 + cfg.mappings.length * 8);
      final decoded = BlueRetroInputConfig.decode(bytes);
      expect(decoded.mappings.length, cfg.mappings.length);
      expect(decoded.mappings.first.dstId, 1);
      expect(decoded.mappings.first.percDeadzone, 135);
    });

    test('applyStickSettings actualiza zona muerta, sensibilidad e inversión Y/X', () {
      final base = BlueRetroInputConfig.defaultForPort(0);
      final updated = base.applyStickSettings(
        portIndex: 0,
        isLeft: true,
        deadzoneRaw: 160,
        maxPct: 115,
        scalingMode: BrScalingMode.linear,
        invertX: false,
        invertY: true,
      );

      final s = updated.getStickSettings(isLeft: true);
      expect(s.deadzoneRaw, 160);
      expect(s.deadzonePercent, closeTo(16.0, 0.01));
      expect(s.maxPct, 115);
      expect(s.invertX, isFalse);
      expect(s.invertY, isTrue);

      final lyDown = updated.mappings.firstWhere((m) => m.srcBtn == BrPadBtn.lyDown);
      final lyUp = updated.mappings.firstWhere((m) => m.srcBtn == BrPadBtn.lyUp);
      expect(lyDown.dstBtn, BrPadBtn.lyUp);
      expect(lyUp.dstBtn, BrPadBtn.lyDown);
    });

    test('GameCube 2-stage trigger (Mario Sunshine) configura R suave + R Click', () {
      final base = BlueRetroInputConfig.defaultForPort(0);

      // Modo 1: 2 etapas en mismo gatillo R2 (Xbox/PS4)
      final dual = base.applyGcTriggerSettings(
        portIndex: 0,
        isRight: true,
        mode: GcTriggerMode.dualStageOnTrigger,
        softMaxPct: 95,
        clickThresholdPct: 92,
      );
      final dualRead = dual.getGcTriggerSettings(isRight: true);
      expect(dualRead.mode, GcTriggerMode.dualStageOnTrigger);
      expect(dualRead.softMaxPct, 95);
      expect(dualRead.clickThresholdPct, 92);

      // Modo 2: Separado R1 suave + R2 click (Switch Pro)
      final split = dual.applyGcTriggerSettings(
        portIndex: 0,
        isRight: true,
        mode: GcTriggerMode.splitBumperSoftTriggerClick,
        softMaxPct: 65,
        clickThresholdPct: 80,
      );
      final splitRead = split.getGcTriggerSettings(isRight: true);
      expect(splitRead.mode, GcTriggerMode.splitBumperSoftTriggerClick);
      expect(splitRead.softMaxPct, 65);
      expect(splitRead.clickThresholdPct, 80);
    });
  });
}
