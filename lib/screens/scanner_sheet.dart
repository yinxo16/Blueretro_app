import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:provider/provider.dart';

import '../models/blueretro_protocol.dart';
import '../providers/blueretro_provider.dart';

/// Hoja modal para escanear dispositivos BLE cercanos filtrando por el servicio
/// específico de BlueRetro y conectar a una consola.
class ScannerSheet extends StatefulWidget {
  const ScannerSheet({super.key});

  @override
  State<ScannerSheet> createState() => _ScannerSheetState();
}

class _ScannerSheetState extends State<ScannerSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<BlueRetroProvider>().startScan();
      }
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  String _displayName(ScanResult r) {
    if (r.advertisementData.advName.isNotEmpty) {
      return r.advertisementData.advName;
    }
    if (r.device.platformName.isNotEmpty) {
      return r.device.platformName;
    }
    return 'BlueRetro (${r.device.remoteId.str})';
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.5,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Consumer<BlueRetroProvider>(
          builder: (context, provider, _) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Buscar Adaptador BlueRetro',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (provider.isScanning)
                        TextButton.icon(
                          onPressed: provider.stopScan,
                          icon: const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          label: const Text('Detener'),
                        )
                      else
                        FilledButton.tonalIcon(
                          onPressed: provider.startScan,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Escanear'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          provider.strictServiceFilter
                              ? 'Filtro activo: Servicio ${BlueRetroUuids.serviceUuid}'
                              : 'Mostrando todos los dispositivos BLE cercanos',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.white.withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                      Switch.adaptive(
                        value: provider.strictServiceFilter,
                        onChanged: (v) {
                          provider.setStrictServiceFilter(v);
                          provider.startScan();
                        },
                      ),
                    ],
                  ),
                  if (provider.errorMessage != null) ...[
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        provider.errorMessage!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Colors.redAccent,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Expanded(
                    child: provider.scanResults.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.bluetooth_searching_rounded,
                                  size: 48,
                                  color: Colors.white.withValues(alpha: 0.3),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  provider.isScanning
                                      ? 'Buscando consolas BlueRetro cercanas...'
                                      : 'No se encontraron dispositivos BlueRetro.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.7),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            controller: scrollController,
                            itemCount: provider.scanResults.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final result = provider.scanResults[index];
                              final name = _displayName(result);
                              return Card(
                                margin: EdgeInsets.zero,
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: const Color(0xFF2979FF)
                                        .withValues(alpha: 0.2),
                                    child: const Icon(
                                      Icons.videogame_asset_rounded,
                                      color: Color(0xFF448AFF),
                                    ),
                                  ),
                                  title: Text(
                                    name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${result.device.remoteId.str} · ${result.rssi} dBm',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: FilledButton(
                                    onPressed: provider.isBusyConnecting
                                        ? null
                                        : () async {
                                            Navigator.of(context).pop();
                                            await provider.connectToDevice(
                                              result.device,
                                              name: name,
                                            );
                                          },
                                    child: const Text('Conectar'),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
