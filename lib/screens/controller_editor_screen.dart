import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/blueretro_config.dart';
import '../providers/blueretro_provider.dart';
import 'scanner_sheet.dart';

/// Editor simplificado de controles estilo blueretro.io:
/// - **Joysticks & Especiales:** zona muerta (anti-drift Xbox), sensibilidad,
///   inversión X/Y, Rumble Pak / Controller Pak, banco de memoria N64.
/// - **Gatillos GC (L / R):** configuración de 2 etapas (presión suave vs click
///   digital al fondo, ej. Super Mario Sunshine).
/// - **Botones:** remapeo libre botón -> botón de consola, doble mapeo, umbral y turbo.
class ControllerEditorScreen extends StatefulWidget {
  const ControllerEditorScreen({super.key, this.initialPortIndex = 0});

  final int initialPortIndex;

  @override
  State<ControllerEditorScreen> createState() => _ControllerEditorScreenState();
}

class _ControllerEditorScreenState extends State<ControllerEditorScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late int _portIndex;
  EditorConsoleType _consoleType = EditorConsoleType.generic;

  bool _loading = false;
  bool _saving = false;
  bool _dirty = false;
  String? _error;

  BlueRetroGlobalConfig _globalCfg = const BlueRetroGlobalConfig();
  BlueRetroOutputConfig _outputCfg = const BlueRetroOutputConfig();
  BlueRetroInputConfig _inputCfg = BlueRetroInputConfig.defaultForPort(0);

  @override
  void initState() {
    super.initState();
    _portIndex = widget.initialPortIndex.clamp(0, 3);
    _tabController = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadFromEsp32();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadFromEsp32() async {
    final provider = context.read<BlueRetroProvider>();
    if (!provider.supportsControllerEditor) {
      setState(() {
        _consoleType = EditorConsoleType.detect(
          firmwareName: provider.firmwareName,
          firmwareVersion: provider.firmwareVersion,
        );
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final loaded = await provider.loadPortEditorConfig(_portIndex);
      if (!mounted) return;
      setState(() {
        _globalCfg = loaded.global;
        _outputCfg = loaded.output;
        _inputCfg = loaded.input;
        _consoleType = EditorConsoleType.detect(
          firmwareName: provider.firmwareName,
          firmwareVersion: provider.firmwareVersion,
          globalSystemCfg: loaded.global.systemCfg,
        );
        _dirty = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo leer la configuración de P${_portIndex + 1}: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _saveToEsp32() async {
    final provider = context.read<BlueRetroProvider>();
    if (!provider.supportsControllerEditor || _saving) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await provider.savePortEditorConfig(
        portIndex: _portIndex,
        global: _globalCfg,
        output: _outputCfg,
        input: _inputCfg,
      );
      if (!mounted) return;
      setState(() => _dirty = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '¡Configuración de Puerto ${_portIndex + 1} guardada en el ESP32!',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Error al guardar en el ESP32: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _switchPort(int nextPort) async {
    if (nextPort == _portIndex || _loading || _saving) return;
    if (_dirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cambios sin guardar'),
          content: Text(
            'Tienes cambios sin guardar en Puerto ${_portIndex + 1}. '
            '¿Deseas descartarlos y cargar Puerto ${nextPort + 1}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Descartar'),
            ),
          ],
        ),
      );
      if (discard != true) return;
    }
    setState(() => _portIndex = nextPort);
    await _loadFromEsp32();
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
    ).then((_) {
      if (mounted) {
        _loadFromEsp32();
      }
    });
  }

  void _resetMappingsToDefault() {
    setState(() {
      // Conservar las reglas no-gamepad (teclado/ratón/combos) que pudiera tener el ESP32.
      final nonGamepad = _inputCfg.mappings
          .where((m) =>
              m.srcBtn >= BrPadBtn.maxGamepadButtons ||
              m.dstBtn >= BrPadBtn.maxGamepadButtons)
          .toList();
      final base = [
        for (var i = 0; i < BrPadBtn.maxGamepadButtons; i++)
          BlueRetroMapEntry(
            srcBtn: i,
            dstBtn: i,
            dstId: _portIndex,
            percMax: 100,
            percThreshold: 50,
            percDeadzone: 135,
          ),
        ...nonGamepad,
      ];
      _inputCfg = _inputCfg.copyWith(mappings: base);
      _dirty = true;
    });
  }

  Future<void> _showAdvancedRuleDialog(int mappingIndex) async {
    final entry = _inputCfg.mappings[mappingIndex];
    var percMax = entry.percMax.clamp(10, 200);
    var percThreshold = entry.percThreshold.clamp(0, 100);
    var percDeadzone = entry.percDeadzone.clamp(0, 255);
    var turbo = entry.turbo.clamp(0, 15);
    var scaling = BrScalingMode.fromAlgo(entry.algo);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
            '${BrButtonLabels.sourceLabel(entry.srcBtn)} → ${BrButtonLabels.destinationLabel(entry.dstBtn, _consoleType)}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Alcance máximo (Max): $percMax%'),
                Slider(
                  value: percMax.toDouble(),
                  min: 10,
                  max: 150,
                  divisions: 28,
                  onChanged: (v) => setLocal(() => percMax = v.round()),
                ),
                Text('Umbral (Threshold): $percThreshold%'),
                Slider(
                  value: percThreshold.toDouble(),
                  min: 5,
                  max: 98,
                  divisions: 93,
                  onChanged: (v) => setLocal(() => percThreshold = v.round()),
                ),
                Text(
                  'Zona muerta (Deadzone): ${(percDeadzone / 10.0).toStringAsFixed(1)}%',
                ),
                Slider(
                  value: percDeadzone.toDouble(),
                  min: 0,
                  max: 255,
                  divisions: 51,
                  onChanged: (v) => setLocal(() => percDeadzone = v.round()),
                ),
                Text('Turbo: ${turbo == 0 ? "Desactivado" : "Nivel $turbo"}'),
                Slider(
                  value: turbo.toDouble(),
                  min: 0,
                  max: 15,
                  divisions: 15,
                  onChanged: (v) => setLocal(() => turbo = v.round()),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<BrScalingMode>(
                  initialValue: scaling,
                  decoration: const InputDecoration(
                    labelText: 'Curva de escalado',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: BrScalingMode.values
                      .map((m) => DropdownMenuItem(
                            value: m,
                            child: Text(m.label),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => scaling = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && mounted) {
      setState(() {
        final list = List<BlueRetroMapEntry>.from(_inputCfg.mappings);
        list[mappingIndex] = entry.copyWith(
          percMax: percMax,
          percThreshold: percThreshold,
          percDeadzone: percDeadzone,
          turbo: turbo,
          algo: scaling.value,
        );
        _inputCfg = _inputCfg.copyWith(mappings: list);
        _dirty = true;
      });
    }
  }

  Future<void> _showAddRuleDialog() async {
    if (_inputCfg.mappings.length >= BrPadBtn.maxMappings) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Se alcanzó el límite máximo de 128 reglas.'),
        ),
      );
      return;
    }

    var srcBtn = BrPadBtn.rm;
    final destChoices = BrButtonLabels.destinationChoices(_consoleType);
    var dstBtn = destChoices.contains(BrPadBtn.rt)
        ? BrPadBtn.rt
        : destChoices.first;

    final added = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Agregar regla de mapeo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: srcBtn,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Botón / Eje de tu mando',
                  border: OutlineInputBorder(),
                ),
                items: List<int>.generate(BrPadBtn.maxGamepadButtons, (i) => i)
                    .map((id) => DropdownMenuItem(
                          value: id,
                          child: Text(BrButtonLabels.sourceLabel(id)),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setLocal(() => srcBtn = v);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: dstBtn,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Función en ${_consoleType.shortLabel}',
                  border: const OutlineInputBorder(),
                ),
                items: destChoices
                    .map((id) => DropdownMenuItem(
                          value: id,
                          child: Text(
                            BrButtonLabels.destinationLabel(id, _consoleType),
                          ),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setLocal(() => dstBtn = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Agregar'),
            ),
          ],
        ),
      ),
    );

    if (added == true && mounted) {
      setState(() {
        final list = List<BlueRetroMapEntry>.from(_inputCfg.mappings)
          ..insert(
            0,
            BlueRetroMapEntry(
              srcBtn: srcBtn,
              dstBtn: dstBtn,
              dstId: _portIndex,
              percMax: 100,
              percThreshold: 50,
              percDeadzone: 135,
            ),
          );
        _inputCfg = _inputCfg.copyWith(mappings: list);
        _dirty = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<BlueRetroProvider>(
      builder: (context, provider, _) {
        final canEdit = provider.supportsControllerEditor;

        return Scaffold(
          appBar: AppBar(
            title: const Row(
              children: [
                Icon(Icons.tune_rounded, color: Color(0xFF448AFF)),
                SizedBox(width: 10),
                Text(
                  'Editar Controles',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            actions: [
              if (canEdit)
                IconButton(
                  tooltip: 'Recargar desde el ESP32',
                  onPressed: (_loading || _saving) ? null : _loadFromEsp32,
                  icon: const Icon(Icons.refresh_rounded),
                ),
            ],
            bottom: TabBar(
              controller: _tabController,
              tabs: const [
                Tab(
                  icon: Icon(Icons.gamepad_rounded),
                  text: 'Joysticks',
                ),
                Tab(
                  icon: Icon(Icons.touch_app_rounded),
                  text: 'Gatillos GC',
                ),
                Tab(
                  icon: Icon(Icons.sports_esports_rounded),
                  text: 'Botones',
                ),
              ],
            ),
          ),
          body: SafeArea(
            child: !canEdit
                ? _buildDisconnectedState()
                : Column(
                    children: [
                      _buildPortAndConsoleHeader(),
                      if (_error != null)
                        Container(
                          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.redAccent.withValues(alpha: 0.4),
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
                                  _error!,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.redAccent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: _loading
                            ? const Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircularProgressIndicator(),
                                    SizedBox(height: 12),
                                    Text('Leyendo configuración del ESP32...'),
                                  ],
                                ),
                              )
                            : TabBarView(
                                controller: _tabController,
                                children: [
                                  _buildSticksAndSpecialTab(),
                                  _buildGcTriggersTab(),
                                  _buildButtonsTab(),
                                ],
                              ),
                      ),
                      _buildBottomSaveBar(),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _buildDisconnectedState() {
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
                  Icons.bluetooth_disabled_rounded,
                  size: 48,
                  color: Colors.amber,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Conecta tu adaptador BlueRetro primero',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  'El editor lee y guarda botones, joysticks, Rumble Pak y gatillos de 2 etapas directamente en la memoria del ESP32 vía BLE.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _openScanner,
                  icon: const Icon(Icons.bluetooth_searching_rounded),
                  label: const Text('Buscar y conectar BlueRetro'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPortAndConsoleHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 0, label: Text('P1')),
                    ButtonSegment(value: 1, label: Text('P2')),
                    ButtonSegment(value: 2, label: Text('P3')),
                    ButtonSegment(value: 3, label: Text('P4')),
                  ],
                  selected: {_portIndex},
                  onSelectionChanged: (sel) => _switchPort(sel.first),
                ),
              ),
              const SizedBox(width: 10),
              DropdownButton<EditorConsoleType>(
                value: _consoleType,
                underline: const SizedBox.shrink(),
                borderRadius: BorderRadius.circular(12),
                items: EditorConsoleType.values
                    .map((c) => DropdownMenuItem(
                          value: c,
                          child: Text(
                            c.shortLabel,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ))
                    .toList(),
                onChanged: (c) {
                  if (c != null) setState(() => _consoleType = c);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSticksAndSpecialTab() {
    final left = _inputCfg.getStickSettings(isLeft: true);
    final right = _inputCfg.getStickSettings(isLeft: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      children: [
        // Funciones especiales (Rumble Pak / Controller Pak / Modo)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.vibration_rounded, color: Color(0xFF448AFF)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Funciones Especiales y Accesorios',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<BrAccessoryMode>(
                  key: ValueKey('acc_${_portIndex}_${_outputCfg.accMode.byteValue}'),
                  initialValue: _outputCfg.accMode,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Accesorio virtual (Rumble Pak / Memoria)',
                    helperText: _outputCfg.accMode.description,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: BrAccessoryMode.values
                      .map((m) => DropdownMenuItem(
                            value: m,
                            child: Text(m.label),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _outputCfg = _outputCfg.copyWith(accMode: v);
                        _dirty = true;
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<BrDeviceMode>(
                  key: ValueKey('dev_${_portIndex}_${_outputCfg.devMode.byteValue}'),
                  initialValue: _outputCfg.devMode,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Modo del control en la consola',
                    helperText: _consoleType == EditorConsoleType.gamecube
                        ? 'GamePad Alt alterna los botones A/B/X/Y por nombre vs posición'
                        : 'Usa GamePad estándar en la mayoría de juegos',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: BrDeviceMode.values
                      .map((m) => DropdownMenuItem(
                            value: m,
                            child: Text(m.label),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _outputCfg = _outputCfg.copyWith(devMode: v);
                        _dirty = true;
                      });
                    }
                  },
                ),
                if (_consoleType == EditorConsoleType.n64 ||
                    _consoleType == EditorConsoleType.generic) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Banco de memoria N64 (Controller Pak)',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.72),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 0, label: Text('Banco 1')),
                      ButtonSegment(value: 1, label: Text('Banco 2')),
                      ButtonSegment(value: 2, label: Text('Banco 3')),
                      ButtonSegment(value: 3, label: Text('Banco 4')),
                    ],
                    selected: {_globalCfg.bankSel},
                    onSelectionChanged: (sel) {
                      setState(() {
                        _globalCfg = _globalCfg.copyWith(bankSel: sel.first);
                        _dirty = true;
                      });
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Joystick Izquierdo
        _buildStickCard(
          title: 'Joystick Izquierdo (Palanca principal)',
          subtitle:
              'Si en un mando de Xbox la palanca se queda pegada arriba o abajo, sube la Zona Muerta a 13%–18%.',
          isLeft: true,
          settings: left,
        ),
        const SizedBox(height: 12),

        // Joystick Derecho
        _buildStickCard(
          title: _consoleType == EditorConsoleType.n64
              ? 'Joystick Derecho (Botones C en N64)'
              : 'Joystick Derecho (C-Stick / Stick Der)',
          subtitle: 'Ajusta zona muerta, alcance máximo o inversión de ejes.',
          isLeft: false,
          settings: right,
        ),
      ],
    );
  }

  Widget _buildStickCard({
    required String title,
    required String subtitle,
    required bool isLeft,
    required StickSettings settings,
  }) {
    void update({
      int? deadzoneRaw,
      int? maxPct,
      BrScalingMode? scaling,
      bool? invertX,
      bool? invertY,
    }) {
      setState(() {
        _inputCfg = _inputCfg.applyStickSettings(
          portIndex: _portIndex,
          isLeft: isLeft,
          deadzoneRaw: deadzoneRaw ?? settings.deadzoneRaw,
          maxPct: maxPct ?? settings.maxPct,
          scalingMode: scaling ?? settings.scalingMode,
          invertX: invertX ?? settings.invertX,
          invertY: invertY ?? settings.invertY,
        );
        _dirty = true;
      });
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.gamepad_rounded, color: Color(0xFF448AFF)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Zona Muerta (Deadzone): ${settings.deadzonePercent.toStringAsFixed(1)}%',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => update(deadzoneRaw: 150),
                  child: const Text('Anti-drift 15%'),
                ),
              ],
            ),
            Slider(
              value: settings.deadzoneRaw.toDouble().clamp(0, 255),
              min: 0,
              max: 255,
              divisions: 51,
              label: '${settings.deadzonePercent.toStringAsFixed(1)}%',
              onChanged: (v) => update(deadzoneRaw: v.round()),
            ),
            Text(
              'Sensibilidad / Alcance Máximo: ${settings.maxPct}%',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Slider(
              value: settings.maxPct.toDouble().clamp(50, 135),
              min: 50,
              max: 135,
              divisions: 17,
              label: '${settings.maxPct}%',
              onChanged: (v) => update(maxPct: v.round()),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Invertir Y (↑/↓)'),
                    value: settings.invertY,
                    onChanged: (v) => update(invertY: v),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Invertir X (←/→)'),
                    value: settings.invertX,
                    onChanged: (v) => update(invertX: v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<BrScalingMode>(
              key: ValueKey('scale_${isLeft}_${settings.scalingMode.value}'),
              initialValue: settings.scalingMode,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Curva de respuesta',
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              items: BrScalingMode.values
                  .map((m) => DropdownMenuItem(
                        value: m,
                        child: Text(m.label),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) update(scaling: v);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGcTriggersTab() {
    final rightCfg = _inputCfg.getGcTriggerSettings(isRight: true);
    final leftCfg = _inputCfg.getGcTriggerSettings(isRight: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF448AFF).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0xFF448AFF).withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.water_drop_rounded,
                color: Color(0xFF82B1FF),
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Gatillos de 2 etapas en GameCube (ej. Mario Sunshine)',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF82B1FF),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '• Presión suave (R/L Analógico): correr mientras echas agua.\n'
                      '• Click al fondo (R/L Digital): plantarse quieto para apuntar.\n'
                      'Con mandos de Xbox/PS4 elige "2 etapas en el mismo gatillo" y ajusta el umbral del Click (ej. 90%). '
                      'Con Switch Pro elige "Separado: Bumper suave + Gatillo Click".',
                      style: TextStyle(
                        fontSize: 12.2,
                        color: Colors.white.withValues(alpha: 0.82),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildGcTriggerCard(
          title: 'Gatillo R (Derecho · Agua en Mario Sunshine)',
          isRight: true,
          settings: rightCfg,
        ),
        const SizedBox(height: 12),
        _buildGcTriggerCard(
          title: 'Gatillo L (Izquierdo)',
          isRight: false,
          settings: leftCfg,
        ),
      ],
    );
  }

  Widget _buildGcTriggerCard({
    required String title,
    required bool isRight,
    required GcTriggerSettings settings,
  }) {
    void apply({
      GcTriggerMode? mode,
      int? softMaxPct,
      int? clickThresholdPct,
    }) {
      final nextMode = mode ?? settings.mode;
      if (nextMode == GcTriggerMode.custom) return;
      setState(() {
        _inputCfg = _inputCfg.applyGcTriggerSettings(
          portIndex: _portIndex,
          isRight: isRight,
          mode: nextMode,
          softMaxPct: softMaxPct ?? settings.softMaxPct,
          clickThresholdPct: clickThresholdPct ?? settings.clickThresholdPct,
        );
        _dirty = true;
      });
    }

    final isCustom = settings.mode == GcTriggerMode.custom;
    final trigName = isRight ? 'R2 / RT' : 'L2 / LT';
    final bumpName = isRight ? 'R1 / RB' : 'L1 / LB';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.touch_app_rounded, color: Colors.tealAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<GcTriggerMode>(
              key: ValueKey('gc_${isRight}_${settings.mode.name}'),
              initialValue: settings.mode,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Modo de 2 etapas ($trigName / $bumpName)',
                helperText: settings.mode.description,
                helperMaxLines: 3,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              items: GcTriggerMode.values
                  .map((m) => DropdownMenuItem(
                        value: m,
                        child: Text(
                          m.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null && v != GcTriggerMode.custom) {
                  final defaultSoft =
                      v == GcTriggerMode.dualStageOnTrigger ? 100 : 65;
                  apply(
                    mode: v,
                    softMaxPct: defaultSoft,
                    clickThresholdPct: 90,
                  );
                }
              },
            ),
            if (!isCustom) ...[
              const SizedBox(height: 14),
              Text(
                'Fuerza de presión suave (Analógico): ${settings.softMaxPct}%',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                settings.mode == GcTriggerMode.dualStageOnTrigger
                    ? 'Recomendado: 85%–100% para rango analógico completo al presionar suavemente $trigName.'
                    : 'Recomendado: 55%–75% para que $bumpName dispare agua corriendo sin activar el click.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
              Slider(
                value: settings.softMaxPct.toDouble().clamp(30, 100),
                min: 30,
                max: 100,
                divisions: 14,
                label: '${settings.softMaxPct}%',
                onChanged: (v) => apply(softMaxPct: v.round()),
              ),
              if (settings.mode != GcTriggerMode.splitTriggerSoftBumperClick) ...[
                Text(
                  'Umbral para Click al fondo (plantarse): ${settings.clickThresholdPct}%',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  'Mientras presiones $trigName por debajo de ${settings.clickThresholdPct}% solo activa la etapa suave; al pasar de ${settings.clickThresholdPct}% hace Click.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.white.withValues(alpha: 0.6),
                  ),
                ),
                Slider(
                  value: settings.clickThresholdPct.toDouble().clamp(50, 98),
                  min: 50,
                  max: 98,
                  divisions: 48,
                  label: '${settings.clickThresholdPct}%',
                  onChanged: (v) => apply(clickThresholdPct: v.round()),
                ),
              ],
            ] else ...[
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () => apply(
                  mode: GcTriggerMode.dualStageOnTrigger,
                  softMaxPct: 100,
                  clickThresholdPct: 90,
                ),
                icon: const Icon(Icons.auto_fix_high_rounded),
                label: const Text('Activar 2 etapas en mismo gatillo (90%)'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildButtonsTab() {
    final indices = _inputCfg.gamepadMappingIndices;
    final destChoices = BrButtonLabels.destinationChoices(_consoleType);
    final srcChoices =
        List<int>.generate(BrPadBtn.maxGamepadButtons, (i) => i);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _showAddRuleDialog,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Agregar regla'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _resetMappingsToDefault,
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: const Text('1:1 Default'),
              ),
            ],
          ),
        ),
        Expanded(
          child: indices.isEmpty
              ? const Center(
                  child: Text('No hay reglas de mando configuradas.'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: indices.length,
                  itemBuilder: (context, pos) {
                    final idx = indices[pos];
                    final entry = _inputCfg.mappings[idx];
                    final choicesForRow = destChoices.contains(entry.dstBtn)
                        ? destChoices
                        : <int>[...destChoices, entry.dstBtn];

                    final badges = <String>[
                      if (entry.percMax != 100) 'Max ${entry.percMax}%',
                      if (entry.percThreshold != 50)
                        'Umb ${entry.percThreshold}%',
                      if (entry.turbo > 0) 'Turbo ${entry.turbo}',
                    ];

                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<int>(
                                    key: ValueKey('src_${idx}_${entry.srcBtn}'),
                                    initialValue: entry.srcBtn,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Mando',
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 8,
                                      ),
                                      border: OutlineInputBorder(),
                                    ),
                                    items: srcChoices
                                        .map((id) => DropdownMenuItem(
                                              value: id,
                                              child: Text(
                                                BrButtonLabels.sourceLabel(id),
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 12.5),
                                              ),
                                            ))
                                        .toList(),
                                    onChanged: (v) {
                                      if (v == null) return;
                                      setState(() {
                                        final list = List<BlueRetroMapEntry>.from(
                                            _inputCfg.mappings);
                                        list[idx] = entry.copyWith(srcBtn: v);
                                        _inputCfg =
                                            _inputCfg.copyWith(mappings: list);
                                        _dirty = true;
                                      });
                                    },
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 6),
                                  child: Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 16,
                                    color: Color(0xFF82B1FF),
                                  ),
                                ),
                                Expanded(
                                  child: DropdownButtonFormField<int>(
                                    key: ValueKey(
                                        'dst_${idx}_${entry.dstBtn}_${_consoleType.name}'),
                                    initialValue: entry.dstBtn,
                                    isExpanded: true,
                                    decoration: InputDecoration(
                                      labelText: _consoleType.shortLabel,
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 8,
                                      ),
                                      border: const OutlineInputBorder(),
                                    ),
                                    items: choicesForRow
                                        .map((id) => DropdownMenuItem(
                                              value: id,
                                              child: Text(
                                                BrButtonLabels.destinationLabel(
                                                  id,
                                                  _consoleType,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 12.5),
                                              ),
                                            ))
                                        .toList(),
                                    onChanged: (v) {
                                      if (v == null) return;
                                      setState(() {
                                        final list = List<BlueRetroMapEntry>.from(
                                            _inputCfg.mappings);
                                        list[idx] = entry.copyWith(dstBtn: v);
                                        _inputCfg =
                                            _inputCfg.copyWith(mappings: list);
                                        _dirty = true;
                                      });
                                    },
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Ajuste fino (Max, Umbral, Turbo)',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.tune_rounded, size: 19),
                                  onPressed: () => _showAdvancedRuleDialog(idx),
                                ),
                                IconButton(
                                  tooltip: 'Eliminar regla',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 19,
                                    color: Colors.redAccent,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      final list = List<BlueRetroMapEntry>.from(
                                          _inputCfg.mappings)
                                        ..removeAt(idx);
                                      _inputCfg =
                                          _inputCfg.copyWith(mappings: list);
                                      _dirty = true;
                                    });
                                  },
                                ),
                              ],
                            ),
                            if (badges.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                children: badges
                                    .map((b) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF448AFF)
                                                .withValues(alpha: 0.16),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            b,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: Color(0xFF82B1FF),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ))
                                    .toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildBottomSaveBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF141A26),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Puerto ${_portIndex + 1} · ${_consoleType.shortLabel}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  _dirty
                      ? 'Hay cambios pendientes por guardar'
                      : 'Sincronizado con el ESP32',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: _dirty
                        ? Colors.amber
                        : Colors.white.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: (_saving || _loading) ? null : _saveToEsp32,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_rounded),
            label: Text(_saving ? 'Guardando...' : 'Guardar en ESP32'),
          ),
        ],
      ),
    );
  }
}
