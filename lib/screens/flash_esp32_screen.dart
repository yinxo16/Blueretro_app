import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:usb_serial/usb_serial.dart';

import '../l10n/app_strings.dart';
import '../providers/blueretro_provider.dart';
import '../services/esp32_usb_flasher.dart';
import '../services/firmware_download_service.dart';
import 'scanner_sheet.dart';

/// Pantalla dedicada para flashear y formatear el ESP32 desde el teléfono:
/// - Permite elegir el firmware HW1 embebido: **Universal**, **N64**,
///   **GameCube** o **PS1 / PS2**.
/// - Pestaña 1 (**USB OTG**): flash completo (4 binarios) o **Formatear /
///   Borrar ESP32** (borra toda la flash de 4 MB eliminando BlueRetro).
/// - Pestaña 2 (**BLE OTA**): actualización inalámbrica de consola o
///   restablecimiento de fábrica por Bluetooth.
class FlashEsp32Screen extends StatefulWidget {
  const FlashEsp32Screen({super.key, this.initialTab});

  /// `0` = USB (OTG), `1` = BLE (OTA). Si es `null`, selecciona USB en Android
  /// y BLE en iOS.
  final int? initialTab;

  @override
  State<FlashEsp32Screen> createState() => _FlashEsp32ScreenState();
}

class _FlashEsp32ScreenState extends State<FlashEsp32Screen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final Esp32UsbFlasher _usbFlasher = Esp32UsbFlasher();
  final ScrollController _logScrollController = ScrollController();

  // Firmware elegido (Universal, N64, GameCube, PS1/PS2)
  BlueRetroFirmwareTarget _selectedTarget = BlueRetroFirmwareTarget.universal;

  // Estado USB OTG
  List<UsbDevice> _usbDevices = const [];
  UsbDevice? _selectedUsbDevice;
  StreamSubscription<UsbEvent>? _usbEventSub;
  int _baudRate = 460800;
  bool _loadingUsb = false;
  bool _isFlashingUsb = false;
  bool _isErasingUsb = false;
  bool _cancelUsbRequested = false;
  double _usbProgress = 0.0;
  String? _usbStatus;
  String? _usbError;
  bool _usbSuccess = false;
  final List<String> _usbLogs = <String>[];

  // Estado BLE OTA
  bool _isFlashingOta = false;
  bool _cancelOtaRequested = false;
  double _otaProgress = 0.0;
  String? _otaStatus;
  String? _otaError;
  bool _otaSuccess = false;

  // Tamaños reales de los binarios embebidos en assets/firmware/
  final Map<String, int> _assetSizes = <String, int>{};

  bool get _usbBusy => _isFlashingUsb || _isErasingUsb;
  bool get _anyFlashing => _usbBusy || _isFlashingOta;

  @override
  void initState() {
    super.initState();
    final startIndex = widget.initialTab ?? (Platform.isAndroid ? 0 : 1);
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: startIndex.clamp(0, 1),
    );
    _loadAssetSizes();
    if (Platform.isAndroid) {
      _refreshUsbDevices();
      _usbEventSub = UsbSerial.usbEventStream?.listen((_) {
        if (!_usbBusy) {
          _refreshUsbDevices();
        }
      });
    }
  }

  @override
  void dispose() {
    _usbEventSub?.cancel();
    _tabController.dispose();
    _logScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadAssetSizes([BlueRetroFirmwareTarget? target]) async {
    final activeTarget = target ?? _selectedTarget;
    final fwService = context.read<FirmwareDownloadService>();
    final segments = BlueRetroFirmwareBundle.fullFlashSegmentsFor(activeTarget);
    final sizes = <String, int>{};
    for (final seg in segments) {
      try {
        final size = await fwService.getLocalFileSize(seg.fileName);
        if (size != null) {
          sizes[seg.assetPath] = size;
        }
      } catch (_) {}
    }
    if (mounted && sizes.isNotEmpty) {
      setState(() {
        _assetSizes.addAll(sizes);
      });
    }
  }

  Future<void> _refreshUsbDevices() async {
    if (!Platform.isAndroid) return;
    setState(() => _loadingUsb = true);
    try {
      final devices = await _usbFlasher.listDevices();
      if (!mounted) return;
      setState(() {
        _usbDevices = devices;
        if (devices.isEmpty) {
          _selectedUsbDevice = null;
        } else if (_selectedUsbDevice == null ||
            !devices.any((d) => d.deviceId == _selectedUsbDevice!.deviceId)) {
          _selectedUsbDevice = devices.first;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _usbError = AppStrings.of(context).flashUsbListError(e);
      });
    } finally {
      if (mounted) {
        setState(() => _loadingUsb = false);
      }
    }
  }

  void _appendUsbLog(String line) {
    if (!mounted) return;
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    setState(() {
      _usbLogs.add('[$hh:$mm:$ss] $line');
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_logScrollController.hasClients) {
        _logScrollController.jumpTo(
          _logScrollController.position.maxScrollExtent,
        );
      }
    });
  }

  Future<void> _startUsbFlash() async {
    final device = _selectedUsbDevice;
    if (device == null || _usbBusy) return;
    final target = _selectedTarget;

    final s = AppStrings.of(context);
    setState(() {
      _isFlashingUsb = true;
      _isErasingUsb = false;
      _cancelUsbRequested = false;
      _usbProgress = 0.0;
      _usbError = null;
      _usbSuccess = false;
      _usbStatus = s.flashUsbPreparing(target.shortLabel);
      _usbLogs.clear();
    });

    try {
      final fwService = context.read<FirmwareDownloadService>();
      await _usbFlasher.flashBlueRetro(
        device: device,
        target: target,
        flashBaudRate: _baudRate,
        fileLoader: fwService.loadFirmwareBytes,
        onProgress: (progress, status) {
          if (!mounted) return;
          setState(() {
            _usbProgress = progress.clamp(0.0, 1.0);
            _usbStatus = status;
          });
        },
        onLog: _appendUsbLog,
        isCancelled: () => _cancelUsbRequested,
      );

      if (!mounted) return;
      setState(() {
        _usbSuccess = true;
        _usbProgress = 1.0;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.flashUsbSuccessSnack(target.shortLabel)),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _appendUsbLog('ERROR: $e');
      setState(() {
        _usbError = '$e';
        _usbStatus = s.flashUsbStopped;
      });
    } finally {
      if (mounted) {
        setState(() => _isFlashingUsb = false);
      }
    }
  }

  Future<void> _confirmAndEraseUsbFlash() async {
    final device = _selectedUsbDevice;
    if (device == null || _usbBusy) return;
    final s = AppStrings.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.delete_forever_rounded,
          color: Colors.redAccent,
          size: 36,
        ),
        title: Text(s.eraseDialogTitle),
        content: Text(s.eraseDialogBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.delete_forever_rounded),
            label: Text(s.eraseDialogConfirm),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _isErasingUsb = true;
      _isFlashingUsb = false;
      _cancelUsbRequested = false;
      _usbProgress = 0.0;
      _usbError = null;
      _usbSuccess = false;
      _usbStatus = s.eraseStarting;
      _usbLogs.clear();
    });

    try {
      await _usbFlasher.eraseFlash(
        device: device,
        onProgress: (progress, status) {
          if (!mounted) return;
          setState(() {
            _usbProgress = progress.clamp(0.0, 1.0);
            _usbStatus = status;
          });
        },
        onLog: _appendUsbLog,
        isCancelled: () => _cancelUsbRequested,
      );

      if (!mounted) return;
      setState(() {
        _usbSuccess = true;
        _usbProgress = 1.0;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.eraseSuccessSnack),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _appendUsbLog('ERROR: $e');
      setState(() {
        _usbError = '$e';
        _usbStatus = s.eraseStopped;
      });
    } finally {
      if (mounted) {
        setState(() => _isErasingUsb = false);
      }
    }
  }

  Future<void> _startBleOtaFlash(BlueRetroProvider provider) async {
    if (_isFlashingOta || !provider.supportsBleOta) return;
    final target = _selectedTarget;
    final s = AppStrings.of(context);

    setState(() {
      _isFlashingOta = true;
      _cancelOtaRequested = false;
      _otaProgress = 0.0;
      _otaError = null;
      _otaSuccess = false;
      _otaStatus = s.otaLoadingFile(target.fileName);
    });

    try {
      final fwService = context.read<FirmwareDownloadService>();
      final bytes = await fwService.loadFirmwareBytes(target.fileName);

      await provider.flashFirmwareBleOta(
        firmwareBytes: bytes,
        onProgress: (progress, status) {
          if (!mounted) return;
          setState(() {
            _otaProgress = progress.clamp(0.0, 1.0);
            _otaStatus = status;
          });
        },
        isCancelled: () => _cancelOtaRequested,
      );

      if (!mounted) return;
      setState(() {
        _otaSuccess = true;
        _otaProgress = 1.0;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.otaSuccessSnack(target.shortLabel)),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _otaError = '$e';
        _otaStatus = s.otaStopped;
      });
    } finally {
      if (mounted) {
        setState(() => _isFlashingOta = false);
      }
    }
  }

  Future<void> _confirmBleFactoryReset(BlueRetroProvider provider) async {
    if (_isFlashingOta || !provider.canResetAdapter) return;
    final s = AppStrings.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.restore_rounded,
          color: Colors.amber,
          size: 36,
        ),
        title: Text(s.factoryDialogTitle),
        content: Text(s.factoryDialogBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.restore),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await provider.factoryResetAdapter();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.factorySentSnack),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _otaError = s.factoryError(e));
    }
  }

  void _openScanner() {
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

  String _formatSize(int? bytes) {
    if (bytes == null) return '—';
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }

  int _totalBundleBytesFor(BlueRetroFirmwareTarget target) {
    var sum = 0;
    for (final seg in BlueRetroFirmwareBundle.fullFlashSegmentsFor(target)) {
      sum += _assetSizes[seg.assetPath] ?? 0;
    }
    return sum;
  }

  IconData _targetIcon(BlueRetroFirmwareTarget target) {
    switch (target) {
      case BlueRetroFirmwareTarget.universal:
        return Icons.all_inclusive_rounded;
      case BlueRetroFirmwareTarget.n64:
        return Icons.videogame_asset_rounded;
      case BlueRetroFirmwareTarget.gamecube:
        return Icons.view_in_ar_rounded;
      case BlueRetroFirmwareTarget.playstation:
        return Icons.sports_esports_rounded;
      default:
        return Icons.memory_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return PopScope(
      canPop: !_anyFlashing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _anyFlashing) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(s.flashBusyExitSnack),
            ),
          );
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              const Icon(Icons.memory_rounded, color: Color(0xFF448AFF)),
              const SizedBox(width: 10),
              Text(
                s.flashTitle,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          bottom: TabBar(
            controller: _tabController,
            tabs: [
              Tab(
                icon: const Icon(Icons.usb_rounded),
                text: s.flashTabUsb,
              ),
              Tab(
                icon: const Icon(Icons.bluetooth_drive_rounded),
                text: s.flashTabBle,
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: TabBarView(
            controller: _tabController,
            physics: _anyFlashing
                ? const NeverScrollableScrollPhysics()
                : null,
            children: [
              _buildUsbTab(s),
              _buildBleOtaTab(s),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTargetSelectorCard({
    required AppStrings s,
    required bool disabled,
  }) {
    final target = _selectedTarget;
    final binSize = _assetSizes[target.assetPath];
    final fwService = context.watch<FirmwareDownloadService>();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.tune_rounded, color: Color(0xFF448AFF)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.flashSelectFwTitle,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: s.fwSyncCheckTooltip,
                  onPressed: (disabled || fwService.isSyncing)
                      ? null
                      : () async {
                          await fwService.syncFirmwares(force: true);
                          if (mounted) _loadAssetSizes(_selectedTarget);
                        },
                  icon: fwService.isSyncing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cloud_download_outlined, size: 20),
                ),
              ],
            ),
            if (fwService.isSyncing) ...[
              const SizedBox(height: 6),
              Text(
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
                  color: Color(0xFF82B1FF),
                ),
              ),
              const SizedBox(height: 4),
              LinearProgressIndicator(value: fwService.progress, minHeight: 4),
            ] else if (fwService.isReady) ...[
              Text(
                s.fwSyncReady(fwService.totalCount, fwService.localVersion),
                style: TextStyle(
                  fontSize: 11.5,
                  color: Colors.greenAccent.withValues(alpha: 0.85),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: BlueRetroFirmwareTarget.featured.map((t) {
                final selected = t == _selectedTarget;
                return ChoiceChip(
                  avatar: Icon(
                    _targetIcon(t),
                    size: 16,
                    color: selected ? Colors.white : const Color(0xFF82B1FF),
                  ),
                  label: Text(t.shortLabel),
                  selected: selected,
                  onSelected: disabled
                      ? null
                      : (_) {
                          setState(() => _selectedTarget = t);
                          _loadAssetSizes(t);
                        },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<BlueRetroFirmwareTarget>(
              key: ValueKey(_selectedTarget),
              initialValue: _selectedTarget,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: s.flashAllConsolesLabel(
                  BlueRetroFirmwareTarget.values.length,
                ),
                prefixIcon: Icon(
                  _targetIcon(_selectedTarget),
                  color: const Color(0xFF82B1FF),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                isDense: true,
              ),
              items: BlueRetroFirmwareTarget.values
                  .map(
                    (t) => DropdownMenuItem<BlueRetroFirmwareTarget>(
                      value: t,
                      child: Text(
                        s.firmwareLabel(t),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: disabled
                  ? null
                  : (t) {
                      if (t == null) return;
                      setState(() => _selectedTarget = t);
                      _loadAssetSizes(t);
                    },
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF448AFF).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF448AFF).withValues(alpha: 0.30),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.firmwareLabel(target),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF82B1FF),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    s.firmwareSubtitle(target),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${target.fileName} · ${_formatSize(binSize)}',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUsbTab(AppStrings s) {
    if (!Platform.isAndroid) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.usb_off_rounded,
                    size: 48,
                    color: Colors.amberAccent,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.usbAndroidOnlyTitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.usbAndroidOnlyBody,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => _tabController.animateTo(1),
                    icon: const Icon(Icons.bluetooth_rounded),
                    label: Text(s.usbGoToBleOta),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final segments = BlueRetroFirmwareBundle.fullFlashSegmentsFor(_selectedTarget);
    final totalBytes = _totalBundleBytesFor(_selectedTarget);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildInfoBanner(
          icon: Icons.info_outline_rounded,
          color: const Color(0xFF448AFF),
          title: s.usbBannerTitle,
          body: s.usbBannerBody,
        ),
        const SizedBox(height: 12),

        // Selector de consola / firmware
        _buildTargetSelectorCard(s: s, disabled: _usbBusy),
        const SizedBox(height: 12),

        // Selección de dispositivo USB-Serie
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.usb_rounded, color: Color(0xFF448AFF)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.usbDeviceCardTitle,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: s.usbRefreshTooltip,
                      onPressed: _usbBusy ? null : _refreshUsbDevices,
                      icon: _loadingUsb
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_usbDevices.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      s.usbNoDeviceMsg,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                  )
                else
                  DropdownButtonFormField<UsbDevice>(
                    key: ValueKey(_selectedUsbDevice?.deviceId),
                    initialValue: _selectedUsbDevice,
                    isExpanded: true,
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: _usbDevices.map((d) {
                      final name = d.productName?.trim().isNotEmpty == true
                          ? d.productName!
                          : (d.manufacturerName?.trim().isNotEmpty == true
                              ? d.manufacturerName!
                              : s.usbGenericAdapter);
                      final vid = d.vid?.toRadixString(16).padLeft(4, '0') ?? '????';
                      final pid = d.pid?.toRadixString(16).padLeft(4, '0') ?? '????';
                      return DropdownMenuItem<UsbDevice>(
                        value: d,
                        child: Text(
                          '$name ($vid:$pid)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: _usbBusy
                        ? null
                        : (d) => setState(() => _selectedUsbDevice = d),
                  ),
                const SizedBox(height: 14),
                Text(
                  s.usbBaudRateTitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment<int>(
                      value: 460800,
                      label: Text(s.usbBaudFast),
                      icon: const Icon(Icons.bolt_rounded, size: 16),
                    ),
                    ButtonSegment<int>(
                      value: 115200,
                      label: Text(s.usbBaudSafe),
                      icon: const Icon(Icons.shield_outlined, size: 16),
                    ),
                  ],
                  selected: {_baudRate},
                  onSelectionChanged: _usbBusy
                      ? null
                      : (sel) => setState(() => _baudRate = sel.first),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Archivos embebidos que se grabarán
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.folder_zip_rounded, color: Color(0xFF448AFF)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.usbFilesCardTitle,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (totalBytes > 0)
                      Text(
                        _formatSize(totalBytes),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                for (final seg in segments)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF448AFF).withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            seg.offsetHex,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                              color: Color(0xFF82B1FF),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.segmentDisplayName(seg),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        Text(
                          _formatSize(_assetSizes[seg.assetPath]),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Progreso y acciones USB
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _usbStatus ?? s.flashUsbInitialStatus,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _usbSuccess
                        ? Colors.greenAccent
                        : (_usbError != null
                            ? Colors.redAccent
                            : Colors.white.withValues(alpha: 0.9)),
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: _usbBusy || _usbProgress > 0 ? _usbProgress : 0,
                    minHeight: 8,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    color: _isErasingUsb
                        ? Colors.redAccent
                        : (_usbSuccess
                            ? Colors.greenAccent
                            : const Color(0xFF448AFF)),
                  ),
                ),
                if (_usbError != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.redAccent.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      _usbError!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.redAccent,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed:
                            (!_usbBusy && _selectedUsbDevice != null)
                                ? _startUsbFlash
                                : null,
                        icon: const Icon(Icons.flash_on_rounded),
                        label: Text(
                          _isFlashingUsb
                              ? s.usbFlashBtnBusy(_selectedTarget.shortLabel)
                              : s.usbFlashBtnIdle(_selectedTarget.shortLabel),
                        ),
                      ),
                    ),
                    if (_usbBusy) ...[
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () {
                          setState(() => _cancelUsbRequested = true);
                        },
                        icon: const Icon(Icons.stop_rounded),
                        label: Text(s.cancel),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: BorderSide(
                      color: (!_usbBusy && _selectedUsbDevice != null)
                          ? Colors.redAccent.withValues(alpha: 0.6)
                          : Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  onPressed: (!_usbBusy && _selectedUsbDevice != null)
                      ? _confirmAndEraseUsbFlash
                      : null,
                  icon: const Icon(Icons.delete_forever_rounded),
                  label: Text(
                    _isErasingUsb ? s.usbEraseBtnBusy : s.usbEraseBtnIdle,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  s.usbBootTip,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.white.withValues(alpha: 0.58),
                  ),
                ),
              ],
            ),
          ),
        ),

        if (_usbLogs.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.usbLogTitle,
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1.0,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 170,
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0E16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: ListView.builder(
                      controller: _logScrollController,
                      itemCount: _usbLogs.length,
                      itemBuilder: (_, idx) => Text(
                        _usbLogs[idx],
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: Color(0xFFB6C6E3),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBleOtaTab(AppStrings s) {
    return Consumer<BlueRetroProvider>(
      builder: (context, provider, _) {
        final target = _selectedTarget;
        final appSize = _assetSizes[target.assetPath];
        final canOta = provider.supportsBleOta;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildInfoBanner(
              icon: Icons.bluetooth_connected_rounded,
              color: Colors.tealAccent,
              title: s.otaBannerTitle,
              body: s.otaBannerBody,
            ),
            const SizedBox(height: 12),

            // Selector de consola / firmware
            _buildTargetSelectorCard(s: s, disabled: _isFlashingOta),
            const SizedBox(height: 12),

            // Estado conexión BLE
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          canOta
                              ? Icons.check_circle_rounded
                              : Icons.bluetooth_disabled_rounded,
                          color: canOta ? Colors.greenAccent : Colors.amber,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            canOta
                                ? s.otaConnectedTo(
                                    provider.connectedDeviceName ?? 'BlueRetro',
                                  )
                                : s.otaNotConnected,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (canOta) ...[
                      Text(
                        s.otaCurrentFw(
                          provider.firmwareVersion ?? s.unknown,
                          provider.supportsPortControl,
                        ),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        s.otaFileToInstall(
                          target.fileName,
                          _formatSize(appSize),
                        ),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF82B1FF),
                        ),
                      ),
                    ] else ...[
                      Text(
                        s.otaConnectHint,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _isFlashingOta ? null : _openScanner,
                        icon: const Icon(Icons.bluetooth_searching_rounded),
                        label: Text(s.editorFindAndConnect),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Progreso y acción OTA
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _otaStatus ?? s.flashOtaInitialStatus,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _otaSuccess
                            ? Colors.greenAccent
                            : (_otaError != null
                                ? Colors.redAccent
                                : Colors.white.withValues(alpha: 0.9)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: _isFlashingOta || _otaProgress > 0
                            ? _otaProgress
                            : 0,
                        minHeight: 8,
                        backgroundColor: Colors.white.withValues(alpha: 0.08),
                        color: _otaSuccess
                            ? Colors.greenAccent
                            : Colors.tealAccent,
                      ),
                    ),
                    if (_otaError != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.redAccent.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          _otaError!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.redAccent,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: (!_isFlashingOta && canOta)
                                ? () => _startBleOtaFlash(provider)
                                : null,
                            icon: const Icon(Icons.system_update_alt_rounded),
                            label: Text(
                              _isFlashingOta
                                  ? s.otaBtnBusy
                                  : s.otaBtnIdle(target.shortLabel),
                            ),
                          ),
                        ),
                        if (_isFlashingOta) ...[
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: () {
                              setState(() => _cancelOtaRequested = true);
                            },
                            icon: const Icon(Icons.stop_rounded),
                            label: Text(s.cancel),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.amber,
                        side: BorderSide(
                          color: (!_isFlashingOta && provider.canResetAdapter)
                              ? Colors.amber.withValues(alpha: 0.55)
                              : Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      onPressed: (!_isFlashingOta && provider.canResetAdapter)
                          ? () => _confirmBleFactoryReset(provider)
                          : null,
                      icon: const Icon(Icons.restore_rounded),
                      label: Text(s.otaFactoryResetBtn),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.otaKeepOpenTip,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: 0.58),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildInfoBanner({
    required IconData icon,
    required Color color,
    required String title,
    required String body,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
