import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/blueretro_provider.dart';
import '../services/update_service.dart';
import '../widgets/connection_banner.dart';
import '../widgets/port_card.dart';
import '../widgets/profiles_sheet.dart';
import '../widgets/update_dialog.dart';
import 'controller_editor_screen.dart';
import 'flash_esp32_screen.dart';
import 'scanner_sheet.dart';

/// Vista principal de control de los 4 puertos del adaptador BlueRetro.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final AppUpdateService _updateService = AppUpdateService();
  String _appVersion = '1.5.0';
  bool _checkingUpdates = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadVersionAndCheckUpdates();
    });
  }

  Future<void> _loadVersionAndCheckUpdates() async {
    final ver = await _updateService.getCurrentVersion();
    if (mounted) {
      setState(() => _appVersion = ver);
    }
    await _checkForUpdates(silent: true);
  }

  Future<void> _checkForUpdates({required bool silent}) async {
    if (_checkingUpdates) return;
    _checkingUpdates = true;
    try {
      final update = await _updateService.checkForUpdate();
      if (!mounted) return;

      if (update != null) {
        await showAppUpdateDialog(context, update);
      } else if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ya tienes la última versión (v$_appVersion).'),
          ),
        );
      }
    } catch (e) {
      if (!silent && mounted) {
        final msg = e is HttpException
            ? e.message
            : 'No se pudo comprobar actualizaciones. Revisa tu conexión.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
    } finally {
      _checkingUpdates = false;
    }
  }

  void _openScanner(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141A26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const ScannerSheet(),
    );
  }

  void _openProfiles(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141A26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const ProfilesSheet(),
    );
  }

  void _openFlashScreen(BuildContext context, {int? initialTab}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FlashEsp32Screen(initialTab: initialTab),
      ),
    );
  }

  void _openControllerEditor(BuildContext context, {int portIndex = 0}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ControllerEditorScreen(initialPortIndex: portIndex),
      ),
    );
  }

  Future<void> _confirmReset(
    BuildContext context,
    BlueRetroProvider provider,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reiniciar adaptador ESP32'),
        content: const Text(
          'Se enviará el comando de reinicio (0x38) al adaptador BlueRetro. '
          'La configuración de puertos y perfiles se conservará en memoria NVS.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reiniciar'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await provider.resetAdapter();
    }
  }

  void _showDeviceInfoDialog(BuildContext context, BlueRetroProvider provider) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Información del Adaptador'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _infoRow('App', 'v$_appVersion'),
            _infoRow('Dispositivo', provider.connectedDeviceName ?? '—'),
            _infoRow('ID BLE', provider.connectedDeviceId ?? '—'),
            _infoRow('Firmware', provider.firmwareVersion ?? 'No disponible'),
            _infoRow('Proyecto', provider.firmwareName ?? 'BlueRetro'),
            const Divider(height: 20),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Reconexión automática'),
              subtitle: const Text('Intentar reconectar si se pierde la señal'),
              value: provider.autoReconnect,
              onChanged: (v) {
                provider.setAutoReconnect(v);
                Navigator.of(ctx).pop();
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _checkForUpdates(silent: false);
            },
            child: const Text('Buscar actualización'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              '$label:',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.65),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<BlueRetroProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Row(
              children: [
                Icon(Icons.sports_esports_rounded, color: Color(0xFF448AFF)),
                SizedBox(width: 10),
                Text(
                  'BlueRetro Control',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Editar controles',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => _openControllerEditor(context),
              ),
              IconButton(
                tooltip: 'Flashear ESP32',
                icon: const Icon(Icons.memory_rounded),
                onPressed: () => _openFlashScreen(context),
              ),
              IconButton(
                tooltip: 'Perfiles favoritos',
                icon: const Icon(Icons.bookmarks_outlined),
                onPressed: () => _openProfiles(context),
              ),
              if (provider.supportsPortControl)
                IconButton(
                  tooltip: 'Sincronizar estado P1–P4',
                  icon: const Icon(Icons.sync_rounded),
                  onPressed: provider.refreshAllPorts,
                ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'scan') {
                    _openScanner(context);
                  } else if (value == 'editor') {
                    _openControllerEditor(context);
                  } else if (value == 'flash') {
                    _openFlashScreen(context);
                  } else if (value == 'update') {
                    _checkForUpdates(silent: false);
                  } else if (value == 'info') {
                    _showDeviceInfoDialog(context, provider);
                  } else if (value == 'reset') {
                    _confirmReset(context, provider);
                  }
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 'scan',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.bluetooth_searching),
                      title: Text('Escanear adaptadores'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'editor',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.tune_rounded),
                      title: Text('Editar controles'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'flash',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.memory_rounded),
                      title: Text('Flashear ESP32'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'update',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.system_update_rounded),
                      title: Text('Buscar actualizaciones'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'info',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.info_outline),
                      title: Text('Info y reconexión'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'reset',
                    enabled: provider.canResetAdapter,
                    child: const ListTile(
                      dense: true,
                      leading: Icon(Icons.restart_alt_rounded),
                      title: Text('Reiniciar ESP32'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                ConnectionBanner(
                  onOpenScanner: () => _openScanner(context),
                ),
                if (provider.supportsBleOta && !provider.supportsPortControl)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.amber.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.system_update_alt_rounded,
                          color: Colors.amber,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'BlueRetro original detectado. Flashea el firmware modificado por BLE OTA para controlar los puertos.',
                            style: TextStyle(fontSize: 12.5),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () =>
                              _openFlashScreen(context, initialTab: 1),
                          child: const Text('Flashear'),
                        ),
                      ],
                    ),
                  ),
                if (provider.errorMessage != null)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.redAccent.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Colors.redAccent,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            provider.errorMessage!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Colors.redAccent,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: provider.clearError,
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                  child: Row(
                    children: [
                      Text(
                        'CONTROL DE PUERTOS (P1–P4)',
                        style: TextStyle(
                          fontSize: 12,
                          letterSpacing: 1.0,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _openProfiles(context),
                        icon: const Icon(Icons.auto_awesome_mosaic, size: 16),
                        label: const Text('Perfiles'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: provider.refreshAllPorts,
                    child: ListView.builder(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: provider.ports.length,
                      itemBuilder: (context, index) {
                        final port = provider.ports[index];
                        return PortCard(
                          config: port,
                          enabled: provider.supportsPortControl,
                          busy: provider.isPortBusy(index),
                          onToggleBluetooth: (btOn) =>
                              provider.togglePortMode(index, btOn),
                          onPresetChanged: (preset) =>
                              provider.changePortPreset(index, preset),
                          onEditController: provider.supportsControllerEditor
                              ? () => _openControllerEditor(
                                    context,
                                    portIndex: index,
                                  )
                              : null,
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
