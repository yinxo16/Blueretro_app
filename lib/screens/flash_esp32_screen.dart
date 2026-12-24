import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:usb_serial/usb_serial.dart';

import '../providers/blueretro_provider.dart';
import '../services/esp32_usb_flasher.dart';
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
  String _usbStatus = 'Conecta tu ESP32 mediante cable USB OTG para comenzar.';
  String? _usbError;
  bool _usbSuccess = false;
  final List<String> _usbLogs = <String>[];

  // Estado BLE OTA
  bool _isFlashingOta = false;
  bool _cancelOtaRequested = false;
  double _otaProgress = 0.0;
  String _otaStatus =
      'Conecta un adaptador BlueRetro por Bluetooth para actualizarlo sin cables.';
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
    final paths = <String>[
      for (final s in BlueRetroFirmwareBundle.commonSegments) s.assetPath,
      activeTarget.assetPath,
    ];
    final sizes = <String, int>{};
    for (final path in paths) {
      if (_assetSizes.containsKey(path)) continue;
      try {
        final bytes = await BlueRetroFirmwareBundle.loadAsset(path);
        sizes[path] = bytes.length;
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
        _usbError = 'No se pudieron listar dispositivos USB: $e';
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

    setState(() {
      _isFlashingUsb = true;
      _isErasingUsb = false;
      _cancelUsbRequested = false;
      _usbProgress = 0.0;
      _usbError = null;
      _usbSuccess = false;
      _usbStatus = 'Preparando flasheo de ${target.shortLabel} por USB...';
      _usbLogs.clear();
    });

    try {
      await _usbFlasher.flashBlueRetro(
        device: device,
        target: target,
        flashBaudRate: _baudRate,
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
          content: Text(
            '¡ESP32 flasheado con BlueRetro HW1 (${target.shortLabel})! Ya puedes conectarlo por BLE.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _appendUsbLog('ERROR: $e');
      setState(() {
        _usbError = '$e';
        _usbStatus = 'Flasheo detenido.';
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

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.delete_forever_rounded,
          color: Colors.redAccent,
          size: 36,
        ),
        title: const Text('Formatear / Borrar ESP32'),
        content: const Text(
          'Esta acción borrará por completo la memoria flash (4 MB) del ESP32:\n\n'
          '• Eliminará el firmware de BlueRetro y el bootloader.\n'
          '• Eliminará la configuración de puertos (NVS) y mandos emparejados.\n\n'
          'El ESP32 quedará completamente vacío hasta que vuelvas a flashearlo. ¿Deseas continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.delete_forever_rounded),
            label: const Text('Sí, borrar todo'),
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
      _usbStatus = 'Iniciando formateo completo del ESP32...';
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
        const SnackBar(
          content: Text(
            '¡ESP32 formateado! BlueRetro y todos los datos fueron eliminados.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _appendUsbLog('ERROR: $e');
      setState(() {
        _usbError = '$e';
        _usbStatus = 'Formateo detenido.';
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

    setState(() {
      _isFlashingOta = true;
      _cancelOtaRequested = false;
      _otaProgress = 0.0;
      _otaError = null;
      _otaSuccess = false;
      _otaStatus = 'Cargando ${target.fileName}...';
    });

    try {
      final bytes = await BlueRetroFirmwareBundle.loadAsset(target.assetPath);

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
          content: Text(
            '¡Firmware ${target.shortLabel} instalado vía BLE OTA! Espera unos segundos mientras reinicia el ESP32.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _otaError = '$e';
        _otaStatus = 'Actualización BLE OTA detenida.';
      });
    } finally {
      if (mounted) {
        setState(() => _isFlashingOta = false);
      }
    }
  }

  Future<void> _confirmBleFactoryReset(BlueRetroProvider provider) async {
    if (_isFlashingOta || !provider.canResetAdapter) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.restore_rounded,
          color: Colors.amber,
          size: 36,
        ),
        title: const Text('Restablecer de fábrica (BLE)'),
        content: const Text(
          'Se enviará el comando CFG_CMD_SYS_FACTORY (0x39) al ESP32 para borrar '
          'todos los mandos emparejados y configuraciones guardadas, manteniendo '
          'BlueRetro instalado.\n\n'
          'Si deseas eliminar BlueRetro por completo del ESP32, usa la opción '
          '"Formatear / Borrar ESP32" en la pestaña USB (OTG).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restablecer'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await provider.factoryResetAdapter();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Comando de restablecimiento enviado. El ESP32 borrará la configuración y reiniciará.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _otaError = 'Error al restablecer de fábrica: $e');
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
    return PopScope(
      canPop: !_anyFlashing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _anyFlashing) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Espera a que termine la operación o presiona Cancelar antes de salir.',
              ),
            ),
          );
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Row(
            children: [
              Icon(Icons.memory_rounded, color: Color(0xFF448AFF)),
              SizedBox(width: 10),
              Text(
                'Flashear ESP32',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          bottom: TabBar(
            controller: _tabController,
            tabs: const [
              Tab(
                icon: Icon(Icons.usb_rounded),
                text: 'USB (OTG)',
              ),
              Tab(
                icon: Icon(Icons.bluetooth_drive_rounded),
                text: 'BLE (OTA)',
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
              _buildUsbTab(),
              _buildBleOtaTab(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTargetSelectorCard({required bool disabled}) {
    final target = _selectedTarget;
    final binSize = _assetSizes[target.assetPath];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.tune_rounded, color: Color(0xFF448AFF)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Elegir Firmware BlueRetro (HW1)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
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
                labelText:
                    'Todas las consolas HW1 (${BlueRetroFirmwareTarget.values.length} firmwares)',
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
                        t.label,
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
                    target.label,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF82B1FF),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    target.subtitle,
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

  Widget _buildUsbTab() {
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
                  const Text(
                    'Flasheo USB OTG solo disponible en Android',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'iOS no permite acceso directo a puertos USB-Serie (CH340/CP2102). '
                    'Si tu ESP32 ya tiene BlueRetro, usa la pestaña BLE (OTA) para actualizarlo inalámbricamente.',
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
                    label: const Text('Ir a BLE (OTA)'),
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
          title: 'Flash completo o formateo total por USB OTG',
          body:
              'Elige la consola (Universal, N64, GameCube o PS1/PS2) para grabar los 4 archivos de BlueRetro HW1 con control de puertos Hi-Z, o formatea la memoria flash del ESP32 para dejarlo en blanco.',
        ),
        const SizedBox(height: 12),

        // Selector de consola / firmware
        _buildTargetSelectorCard(disabled: _usbBusy),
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
                    const Expanded(
                      child: Text(
                        'Dispositivo ESP32 USB',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Actualizar dispositivos USB',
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
                      'No se detecta ningún ESP32 por USB.\n'
                      'Conecta tu ESP32 al teléfono con un adaptador OTG de datos y acepta el permiso USB.',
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
                              : 'Adaptador USB-Serie');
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
                  'Velocidad de flasheo (baudios)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment<int>(
                      value: 460800,
                      label: Text('460800 (Rápido)'),
                      icon: Icon(Icons.bolt_rounded, size: 16),
                    ),
                    ButtonSegment<int>(
                      value: 115200,
                      label: Text('115200 (Seguro)'),
                      icon: Icon(Icons.shield_outlined, size: 16),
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
                    const Expanded(
                      child: Text(
                        'Archivos a grabar en el ESP32',
                        style: TextStyle(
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
                            seg.name,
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
                  _usbStatus,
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
                              ? 'Flasheando ${_selectedTarget.shortLabel}...'
                              : 'Flashear ${_selectedTarget.shortLabel} por USB',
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
                        label: const Text('Cancelar'),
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
                    _isErasingUsb
                        ? 'Formateando memoria flash...'
                        : 'Formatear / Borrar ESP32 (Eliminar BlueRetro)',
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Tip: Si tu placa ESP32 no entra automáticamente en modo bootloader, mantén presionado el botón BOOT del ESP32 mientras tocas Flashear o Formatear.',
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
                    'REGISTRO DE OPERACIÓN',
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

  Widget _buildBleOtaTab() {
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
              title: 'Actualización inalámbrica BLE OTA',
              body:
                  'Si tu ESP32 ya tiene BlueRetro (original o modificado), puedes cambiar entre Universal, N64, GameCube o PS1/PS2 por Bluetooth sin cables.',
            ),
            const SizedBox(height: 12),

            // Selector de consola / firmware
            _buildTargetSelectorCard(disabled: _isFlashingOta),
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
                                ? 'Conectado a ${provider.connectedDeviceName ?? "BlueRetro"}'
                                : 'Sin adaptador BlueRetro conectado',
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
                        'Firmware actual: ${provider.firmwareVersion ?? "Desconocido"} '
                        '(${provider.supportsPortControl ? "con control de puertos" : "BlueRetro stock"})',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Archivo a instalar: ${target.fileName} (${_formatSize(appSize)})',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF82B1FF),
                        ),
                      ),
                    ] else ...[
                      Text(
                        'Conecta tu adaptador BlueRetro primero. Funciona incluso con BlueRetro original.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _isFlashingOta ? null : _openScanner,
                        icon: const Icon(Icons.bluetooth_searching_rounded),
                        label: const Text('Buscar y conectar BlueRetro'),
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
                      _otaStatus,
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
                                  ? 'Actualizando por BLE...'
                                  : 'Instalar ${target.shortLabel} por BLE',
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
                            label: const Text('Cancelar'),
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
                      label: const Text('Borrar config y mandos (Fábrica BLE)'),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No apagues el ESP32 ni cierres la app durante la transferencia. '
                      'Al llegar al 100%, el ESP32 se reiniciará automáticamente con el nuevo firmware.',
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
