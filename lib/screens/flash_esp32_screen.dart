import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:usb_serial/usb_serial.dart';

import '../providers/blueretro_provider.dart';
import '../services/esp32_usb_flasher.dart';
import 'scanner_sheet.dart';

/// Pantalla dedicada para flashear el firmware modificado de BlueRetro HW1
/// directamente desde el teléfono:
/// - Pestaña 1: **USB (OTG)** para ESP32 nuevo o flasheo completo (4 binarios).
/// - Pestaña 2: **BLE (OTA)** para actualizar inalámbricamente un ESP32 que ya
///   tiene BlueRetro instalado (stock o modificado).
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

  // Estado USB OTG
  List<UsbDevice> _usbDevices = const [];
  UsbDevice? _selectedUsbDevice;
  StreamSubscription<UsbEvent>? _usbEventSub;
  int _baudRate = 460800;
  bool _loadingUsb = false;
  bool _isFlashingUsb = false;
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

  bool get _anyFlashing => _isFlashingUsb || _isFlashingOta;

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
        if (!_isFlashingUsb) {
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

  Future<void> _loadAssetSizes() async {
    final sizes = <String, int>{};
    for (final seg in BlueRetroFirmwareBundle.fullFlashSegments) {
      try {
        final bytes = await BlueRetroFirmwareBundle.loadAsset(seg.assetPath);
        sizes[seg.assetPath] = bytes.length;
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _assetSizes
          ..clear()
          ..addAll(sizes);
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
    if (device == null || _isFlashingUsb) return;

    setState(() {
      _isFlashingUsb = true;
      _cancelUsbRequested = false;
      _usbProgress = 0.0;
      _usbError = null;
      _usbSuccess = false;
      _usbStatus = 'Preparando flasheo USB...';
      _usbLogs.clear();
    });

    try {
      await _usbFlasher.flashBlueRetro(
        device: device,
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
        const SnackBar(
          content: Text(
            '¡ESP32 flasheado con BlueRetro HW1 Universal! Ya puedes conectarlo por BLE.',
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

  Future<void> _startBleOtaFlash(BlueRetroProvider provider) async {
    if (_isFlashingOta || !provider.supportsBleOta) return;

    setState(() {
      _isFlashingOta = true;
      _cancelOtaRequested = false;
      _otaProgress = 0.0;
      _otaError = null;
      _otaSuccess = false;
      _otaStatus = 'Cargando BlueRetro_hw1_universal.bin...';
    });

    try {
      final bytes = await BlueRetroFirmwareBundle.loadAsset(
        BlueRetroFirmwareBundle.appAssetPath,
      );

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
        const SnackBar(
          content: Text(
            '¡Firmware actualizado vía BLE OTA! Espera unos segundos mientras reinicia el ESP32.',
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

  int get _totalBundleBytes =>
      _assetSizes.values.fold<int>(0, (sum, v) => sum + v);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_anyFlashing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _anyFlashing) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Espera a que termine el flasheo o presiona Cancelar antes de salir.',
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

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildInfoBanner(
          icon: Icons.info_outline_rounded,
          color: const Color(0xFF448AFF),
          title: 'Flash completo para ESP32 nuevo o sin firmware (HW1)',
          body:
              'Graba los 4 archivos de BlueRetro HW1 Universal (bootloader, particiones, OTA data y firmware modificado con control de puertos Hi-Z) usando un cable USB OTG.',
        ),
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
                      onPressed: _isFlashingUsb ? null : _refreshUsbDevices,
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
                    onChanged: _isFlashingUsb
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
                  onSelectionChanged: _isFlashingUsb
                      ? null
                      : (sel) => setState(() => _baudRate = sel.first),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Archivos embebidos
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
                        'Archivos BlueRetro HW1 incluidos',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (_totalBundleBytes > 0)
                      Text(
                        _formatSize(_totalBundleBytes),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                for (final seg in BlueRetroFirmwareBundle.fullFlashSegments)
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
                    value: _isFlashingUsb || _usbProgress > 0
                        ? _usbProgress
                        : 0,
                    minHeight: 8,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    color: _usbSuccess
                        ? Colors.greenAccent
                        : const Color(0xFF448AFF),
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
                            (!_isFlashingUsb && _selectedUsbDevice != null)
                                ? _startUsbFlash
                                : null,
                        icon: const Icon(Icons.flash_on_rounded),
                        label: Text(
                          _isFlashingUsb
                              ? 'Flasheando...'
                              : 'Flashear BlueRetro por USB',
                        ),
                      ),
                    ),
                    if (_isFlashingUsb) ...[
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
                Text(
                  'Tip: Si tu placa ESP32 no entra automáticamente en modo bootloader, mantén presionado el botón BOOT del ESP32 mientras tocas "Flashear BlueRetro por USB".',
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
                    'REGISTRO DE FLASHEO',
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
        final appSize = _assetSizes[BlueRetroFirmwareBundle.appAssetPath];
        final canOta = provider.supportsBleOta;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildInfoBanner(
              icon: Icons.bluetooth_connected_rounded,
              color: Colors.tealAccent,
              title: 'Actualización inalámbrica BLE OTA (Android e iOS)',
              body:
                  'Si tu ESP32 ya tiene BlueRetro (original o modificado), puedes instalar el firmware HW1 Universal con control de puertos Hi-Z por Bluetooth sin cables ni PC.',
            ),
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
                        'Archivo a instalar: BlueRetro_hw1_universal.bin (${_formatSize(appSize)})',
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
                                  : 'Actualizar Firmware por BLE',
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
