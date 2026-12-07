import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/blueretro_provider.dart';

/// Banner superior siempre visible que muestra el estado de conexión BLE,
/// nombre de la consola/adaptador, versión de firmware y accesos rápidos.
class ConnectionBanner extends StatelessWidget {
  const ConnectionBanner({
    super.key,
    required this.onOpenScanner,
  });

  final VoidCallback onOpenScanner;

  @override
  Widget build(BuildContext context) {
    return Consumer<BlueRetroProvider>(
      builder: (context, provider, _) {
        final (color, icon, title, subtitle) = _statusMeta(provider);

        return Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: provider.isBusyConnecting || provider.isScanning
                        ? Padding(
                            padding: const EdgeInsets.all(10),
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: color,
                            ),
                          )
                        : Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (provider.isConnected)
                    FilledButton.tonalIcon(
                      onPressed: provider.disconnect,
                      icon: const Icon(Icons.link_off, size: 18),
                      label: const Text('Desconectar'),
                    )
                  else
                    FilledButton.icon(
                      onPressed:
                          provider.isBusyConnecting ? null : onOpenScanner,
                      icon: const Icon(Icons.bluetooth_searching, size: 18),
                      label: const Text('Conectar'),
                    ),
                ],
              ),
              if (!provider.isConnected &&
                  !provider.isBusyConnecting &&
                  provider.lastDeviceId != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: provider.reconnectLastDevice,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Text(
                          'Reconectar a ${provider.lastDeviceName ?? 'BlueRetro'}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (provider.isConnected && provider.lastFrameLog != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.swap_horiz_rounded,
                      size: 14,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Última trama: ${provider.lastFrameLog}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  (Color, IconData, String, String) _statusMeta(BlueRetroProvider p) {
    switch (p.connectionStatus) {
      case BleUiConnectionStatus.connected:
        final fw = (p.firmwareVersion != null && p.firmwareVersion!.isNotEmpty)
            ? 'FW: ${p.firmwareVersion}'
            : 'Conectado vía BLE GATT';
        return (
          const Color(0xFF00E676),
          Icons.bluetooth_connected,
          p.connectedDeviceName ?? 'BlueRetro Conectado',
          fw,
        );
      case BleUiConnectionStatus.connecting:
        return (
          const Color(0xFF40C4FF),
          Icons.bluetooth_searching,
          'Conectando...',
          p.connectedDeviceName ?? 'Estableciendo enlace GATT',
        );
      case BleUiConnectionStatus.syncing:
        return (
          const Color(0xFF40C4FF),
          Icons.sync,
          'Sincronizando puertos...',
          'Leyendo estado P1–P4 desde NVS del ESP32',
        );
      case BleUiConnectionStatus.scanning:
        return (
          const Color(0xFF448AFF),
          Icons.radar,
          'Escaneando dispositivos BlueRetro...',
          'Filtrando por servicio 56830f56-...-9a00',
        );
      case BleUiConnectionStatus.disconnected:
        return (
          const Color(0xFFFFAB40),
          Icons.bluetooth_disabled,
          'Sin conexión BLE',
          'Pulsa Conectar para buscar tu adaptador BlueRetro',
        );
    }
  }
}
