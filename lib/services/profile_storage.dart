import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/blueretro_protocol.dart';

/// Persistencia local en el dispositivo (Android/iOS) para perfiles favoritos,
/// último adaptador BlueRetro conectado y preferencia de reconexión automática.
class ProfileStorage {
  static const String _profilesKey = 'blueretro_saved_profiles_v1';
  static const String _lastDeviceIdKey = 'blueretro_last_device_id';
  static const String _lastDeviceNameKey = 'blueretro_last_device_name';
  static const String _autoReconnectKey = 'blueretro_auto_reconnect';

  Future<List<SavedPortProfile>> loadProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_profilesKey);
    if (raw == null || raw.isEmpty) {
      return _defaultProfiles();
    }

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(SavedPortProfile.fromJson)
          .toList();
    } catch (_) {
      return _defaultProfiles();
    }
  }

  Future<void> saveProfiles(List<SavedPortProfile> profiles) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(profiles.map((p) => p.toJson()).toList());
    await prefs.setString(_profilesKey, encoded);
  }

  Future<({String? id, String? name})> loadLastDevice() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      id: prefs.getString(_lastDeviceIdKey),
      name: prefs.getString(_lastDeviceNameKey),
    );
  }

  Future<void> saveLastDevice({
    required String id,
    required String name,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastDeviceIdKey, id);
    await prefs.setString(_lastDeviceNameKey, name);
  }

  Future<void> clearLastDevice() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastDeviceIdKey);
    await prefs.remove(_lastDeviceNameKey);
  }

  Future<bool> loadAutoReconnect() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoReconnectKey) ?? true;
  }

  Future<void> saveAutoReconnect(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoReconnectKey, enabled);
  }

  List<SavedPortProfile> _defaultProfiles() {
    return [
      SavedPortProfile(
        id: 'preset_all_bt_xbox',
        name: '4P Bluetooth (Xbox)',
        ports: List.generate(
          PortCtrlCmd.maxPorts,
          (i) => PortConfig(
            portIndex: i,
            mode: PortMode.bluetooth,
            preset: MappingPreset.xbox,
          ),
        ),
      ),
      const SavedPortProfile(
        id: 'preset_p1_wired_p2_ps4',
        name: 'P1 Cable (Hi-Z) + P2–P4 PS4',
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
            preset: MappingPreset.ps4,
          ),
          PortConfig(
            portIndex: 3,
            mode: PortMode.bluetooth,
            preset: MappingPreset.ps4,
          ),
        ],
      ),
      SavedPortProfile(
        id: 'preset_all_wired',
        name: 'Todos Cableados (Hi-Z)',
        ports: List.generate(
          PortCtrlCmd.maxPorts,
          (i) => PortConfig(
            portIndex: i,
            mode: PortMode.wiredHiZ,
            preset: MappingPreset.xbox,
          ),
        ),
      ),
    ];
  }
}
