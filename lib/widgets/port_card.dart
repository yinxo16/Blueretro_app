import 'package:flutter/material.dart';

import '../models/blueretro_protocol.dart';

/// Tarjeta de control individual para un puerto físico (P1–P4).
///
/// - Interruptor (`Switch`): alterna entre 'Control Cableado' (OFF / Hi-Z)
///   y 'Bluetooth Activo' (ON).
/// - Selector desplegable (`DropdownButtonFormField`): elige el preajuste
///   de mapeo deseado (Xbox, Switch o PS4) para el puerto activo.
class PortCard extends StatelessWidget {
  const PortCard({
    super.key,
    required this.config,
    required this.enabled,
    required this.busy,
    required this.onToggleBluetooth,
    required this.onPresetChanged,
    this.onEditController,
  });

  final PortConfig config;
  final bool enabled;
  final bool busy;
  final ValueChanged<bool> onToggleBluetooth;
  final ValueChanged<MappingPreset> onPresetChanged;
  final VoidCallback? onEditController;

  @override
  Widget build(BuildContext context) {
    final isBt = config.isBluetoothActive;
    final accentColor = isBt
        ? _presetColor(config.preset)
        : const Color(0xFFFFB74D);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.45),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    config.shortLabel,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            config.portName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (busy) ...[
                            const SizedBox(width: 8),
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(
                            isBt
                                ? Icons.bluetooth_rounded
                                : Icons.cable_rounded,
                            size: 15,
                            color: accentColor,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              isBt
                                  ? 'Bluetooth Activo'
                                  : 'Control Cableado (Hi-Z)',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: accentColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (onEditController != null)
                  IconButton(
                    tooltip: 'Editar botones, joystick y extras de ${config.shortLabel}',
                    icon: const Icon(Icons.tune_rounded, size: 20),
                    onPressed: busy ? null : onEditController,
                  ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Switch.adaptive(
                      value: isBt,
                      activeTrackColor:
                          const Color(0xFF2979FF).withValues(alpha: 0.65),
                      activeThumbColor: Colors.white,
                      onChanged: (enabled && !busy) ? onToggleBluetooth : null,
                    ),
                    Text(
                      isBt ? 'ON (BT)' : 'OFF (Hi-Z)',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            AnimatedOpacity(
              opacity: isBt ? 1.0 : 0.45,
              duration: const Duration(milliseconds: 200),
              child: DropdownButtonFormField<MappingPreset>(
                key: ValueKey('preset_${config.portIndex}_${config.preset.byteValue}'),
                initialValue: config.preset,
                decoration: InputDecoration(
                  labelText: 'Preajuste de Mapeo',
                  helperText: isBt
                      ? config.preset.description
                      : 'Bus liberado en alta impedancia para control original',
                  helperMaxLines: 2,
                  prefixIcon: Icon(
                    Icons.sports_esports_rounded,
                    color: accentColor,
                  ),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.04),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                ),
                items: MappingPreset.values.map((preset) {
                  return DropdownMenuItem<MappingPreset>(
                    value: preset,
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: _presetColor(preset),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          preset.label,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (enabled && isBt && !busy)
                    ? (preset) {
                        if (preset != null) {
                          onPresetChanged(preset);
                        }
                      }
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _presetColor(MappingPreset preset) {
    switch (preset) {
      case MappingPreset.xbox:
        return const Color(0xFF4CAF50);
      case MappingPreset.nintendoSwitch:
        return const Color(0xFFFF5252);
      case MappingPreset.ps4:
        return const Color(0xFF448AFF);
    }
  }
}
