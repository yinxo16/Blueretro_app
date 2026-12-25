import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../providers/blueretro_provider.dart';
import '../providers/locale_provider.dart';
import '../services/firmware_download_service.dart';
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
  String _appVersion = '1.6.0';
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
        final s = AppStrings.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.alreadyUpToDate(_appVersion)),
          ),
        );
      }
    } catch (e) {
      if (!silent && mounted) {
        final s = AppStrings.of(context);
        final msg = e is HttpException ? e.message : s.updateCheckError;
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
    final s = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.resetDialogTitle),
        content: Text(s.resetDialogBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.reset),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await provider.resetAdapter();
    }
  }

  void _showLanguageDialog(BuildContext context) {
    final localeProvider = context.read<LocaleProvider>();
    final s = AppStrings.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.languageTitle),
        content: RadioGroup<AppLanguage>(
          groupValue: localeProvider.language,
          onChanged: (v) {
            if (v != null) {
              localeProvider.setLanguage(v);
              Navigator.of(ctx).pop();
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: AppLanguage.values
                .map(
                  (lang) => RadioListTile<AppLanguage>(
                    contentPadding: EdgeInsets.zero,
                    value: lang,
                    title: Text(s.languageLabel(lang)),
                  ),
                )
                .toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.close),
          ),
        ],
      ),
    );
  }

  void _showDeviceInfoDialog(BuildContext context, BlueRetroProvider provider) {
    final s = AppStrings.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.deviceInfoTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _infoRow(s.infoLabelApp, 'v$_appVersion'),
            _infoRow(s.infoLabelDevice, provider.connectedDeviceName ?? '—'),
            _infoRow(s.infoLabelBleId, provider.connectedDeviceId ?? '—'),
            _infoRow(
              s.infoLabelFirmware,
              provider.firmwareVersion ?? s.unavailable,
            ),
            _infoRow(s.infoLabelProject, provider.firmwareName ?? 'BlueRetro'),
            const Divider(height: 20),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.autoReconnectTitle),
              subtitle: Text(s.autoReconnectSubtitle),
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
            child: Text(s.checkUpdateButton),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.close),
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
    context.watch<LocaleProvider>();
    final fwService = context.watch<FirmwareDownloadService>();
    final s = AppStrings.of(context);
    return Consumer<BlueRetroProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                const Icon(Icons.sports_esports_rounded, color: Color(0xFF448AFF)),
                const SizedBox(width: 10),
                Text(
                  s.appTitle,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: s.tooltipEditControllers,
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => _openControllerEditor(context),
              ),
              IconButton(
                tooltip: s.tooltipFlashEsp32,
                icon: const Icon(Icons.memory_rounded),
                onPressed: () => _openFlashScreen(context),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'scan') {
                    _openScanner(context);
                  } else if (value == 'editor') {
                    _openControllerEditor(context);
                  } else if (value == 'flash') {
                    _openFlashScreen(context);
                  } else if (value == 'profiles') {
                    _openProfiles(context);
                  } else if (value == 'sync') {
                    provider.refreshAllPorts();
                  } else if (value == 'language') {
                    _showLanguageDialog(context);
                  } else if (value == 'update') {
                    _checkForUpdates(silent: false);
                  } else if (value == 'info') {
                    _showDeviceInfoDialog(context, provider);
                  } else if (value == 'reset') {
                    _confirmReset(context, provider);
                  }
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(
                    value: 'scan',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.bluetooth_searching),
                      title: Text(s.menuScanAdapters),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'editor',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.tune_rounded),
                      title: Text(s.menuEditControllers),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'flash',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.memory_rounded),
                      title: Text(s.menuFlashEsp32),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'profiles',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.bookmarks_outlined),
                      title: Text(s.menuFavoriteProfiles),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'sync',
                    enabled: provider.supportsPortControl,
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.sync_rounded),
                      title: Text(s.menuSyncPorts),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'language',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.language_rounded),
                      title: Text(s.menuLanguage),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'update',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.system_update_rounded),
                      title: Text(s.menuCheckUpdates),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'info',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.info_outline),
                      title: Text(s.menuAdapterInfo),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'reset',
                    enabled: provider.canResetAdapter,
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.restart_alt_rounded),
                      title: Text(s.menuRestartEsp32),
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
                if (fwService.isSyncing)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF448AFF).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF448AFF).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                fwService.isUpdatingFirmwares
                                    ? s.fwSyncUpdating(
                                        fwService.downloadedCount,
                                        fwService.totalCount,
                                      )
                                    : s.fwSyncDownloading(
                                        fwService.downloadedCount,
                                        fwService.totalCount,
                                      ),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: fwService.progress,
                            minHeight: 4,
                          ),
                        ),
                      ],
                    ),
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
                        Expanded(
                          child: Text(
                            s.stockFirmwareBanner,
                            style: const TextStyle(fontSize: 12.5),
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
                          child: Text(s.flash),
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
                        s.sectionPortControl,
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
                        label: Text(s.profiles),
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
