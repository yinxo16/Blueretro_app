import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../models/blueretro_config.dart';
import '../models/blueretro_protocol.dart';
import '../providers/locale_provider.dart';
import '../services/esp32_usb_flasher.dart';

/// Preferencia de idioma de la aplicación.
enum AppLanguage {
  system,
  es,
  en,
}

/// Cadenas localizadas (Español / English) con textos claros y mejorados
/// para toda la app, modelos y servicios.
class AppStrings {
  const AppStrings._(this.isEnglish);

  final bool isEnglish;

  static const AppStrings es = AppStrings._(false);
  static const AppStrings en = AppStrings._(true);

  static AppStrings _current = _detectSystemStrings();

  static AppStrings _detectSystemStrings() {
    final code = PlatformDispatcher.instance.locale.languageCode.toLowerCase();
    return code == 'es' ? es : en;
  }

  /// Instancia activa para servicios/providers que no tienen [BuildContext].
  static AppStrings get current => _current;

  /// Actualiza el idioma activo global desde [LocaleProvider].
  static void setActiveLocale(Locale? overrideLocale) {
    final code = (overrideLocale?.languageCode ??
            PlatformDispatcher.instance.locale.languageCode)
        .toLowerCase();
    _current = code == 'es' ? es : en;
  }

  /// Obtiene las cadenas correspondientes al idioma activo (seguro tanto en
  /// `build()` como en callbacks `onPressed` / `async`).
  static AppStrings of(BuildContext context) {
    try {
      return Provider.of<LocaleProvider>(context, listen: false).strings;
    } catch (_) {
      return _current;
    }
  }

  String _t(String esText, String enText) => isEnglish ? enText : esText;

  // ---------------------------------------------------------------------------
  // General / Comunes
  // ---------------------------------------------------------------------------
  String get appTitle => 'HiZBlue';
  String get cancel => _t('Cancelar', 'Cancel');
  String get close => _t('Cerrar', 'Close');
  String get apply => _t('Aplicar', 'Apply');
  String get save => _t('Guardar', 'Save');
  String get add => _t('Agregar', 'Add');
  String get discard => _t('Descartar', 'Discard');
  String get reset => _t('Reiniciar', 'Restart');
  String get restore => _t('Restablecer', 'Reset');
  String get connect => _t('Conectar', 'Connect');
  String get disconnect => _t('Desconectar', 'Disconnect');
  String get scan => _t('Escanear', 'Scan');
  String get stop => _t('Detener', 'Stop');
  String get flash => _t('Flashear', 'Flash');
  String get profiles => _t('Perfiles', 'Profiles');
  String get unknown => _t('Desconocido', 'Unknown');
  String get unavailable => _t('No disponible', 'Unavailable');
  String get disabled => _t('Desactivado', 'Off');
  String get wiredShort => _t('Cable', 'Wired');

  // ---------------------------------------------------------------------------
  // Idioma / Language Selector
  // ---------------------------------------------------------------------------
  String get languageTitle => _t('Idioma / Language', 'Language / Idioma');
  String get languageSystem =>
      _t('Automático (idioma del teléfono)', 'Automatic (phone language)');
  String get languageSpanish => 'Español';
  String get languageEnglish => 'English';
  String languageLabel(AppLanguage lang) {
    switch (lang) {
      case AppLanguage.system:
        return languageSystem;
      case AppLanguage.es:
        return languageSpanish;
      case AppLanguage.en:
        return languageEnglish;
    }
  }

  // ---------------------------------------------------------------------------
  // Home Screen & AppBar
  // ---------------------------------------------------------------------------
  String get tooltipEditControllers => _t('Editar controles', 'Edit controllers');
  String get tooltipFlashEsp32 => _t('Flashear ESP32', 'Flash ESP32');
  String get tooltipFavoriteProfiles =>
      _t('Perfiles favoritos', 'Saved profiles');
  String get tooltipSyncPorts =>
      _t('Sincronizar estado P1–P4', 'Sync P1–P4 status');
  String get menuScanAdapters =>
      _t('Escanear adaptadores', 'Scan for adapters');
  String get menuEditControllers => _t('Editar controles', 'Edit controllers');
  String get menuFlashEsp32 => _t('Flashear ESP32', 'Flash ESP32');
  String get menuFavoriteProfiles =>
      _t('Perfiles favoritos', 'Saved profiles');
  String get menuSyncPorts =>
      _t('Sincronizar estado P1–P4', 'Sync P1–P4 status');
  String get menuCheckUpdates =>
      _t('Buscar actualizaciones', 'Check for updates');
  String get menuLanguage => _t('Idioma (ES / EN)', 'Language (EN / ES)');
  String get menuAdapterInfo =>
      _t('Info del adaptador y reconexión', 'Adapter info & auto-reconnect');
  String get menuRestartEsp32 => _t('Reiniciar ESP32', 'Restart ESP32');

  // Firmware Sync (data folder)
  String fwSyncDownloading(int done, int total) => _t(
        'Descargando firmwares HW1 ($done/$total)...',
        'Downloading HW1 firmwares ($done/$total)...',
      );
  String fwSyncUpdating(int done, int total) => _t(
        'Actualizando firmwares HW1 ($done/$total)...',
        'Updating HW1 firmwares ($done/$total)...',
      );
  String fwSyncReady(int total, String? version) => _t(
        '$total archivos de firmware listos en el dispositivo${version != null ? " (v$version)" : ""}',
        '$total firmware files cached locally${version != null ? " (v$version)" : ""}',
      );
  String get fwSyncCheckTooltip =>
      _t('Comprobar actualizaciones de firmwares', 'Check for firmware updates');
  String get fwSyncRetry => _t('Reintentar descarga', 'Retry download');
  String get fwNotDownloadedYet => _t('Pendiente', 'Pending');

  String get sectionPortControl =>
      _t('CONTROL DE PUERTOS (P1–P4)', 'PORT CONTROL (P1–P4)');

  String get stockFirmwareBanner => _t(
        'Se detectó BlueRetro original. Instala el firmware modificado por BLE OTA para controlar los puertos en tiempo real.',
        'Stock BlueRetro firmware detected. Flash the modified firmware via BLE OTA to enable real-time port control.',
      );

  String alreadyUpToDate(String version) => _t(
        'Ya tienes la última versión instalada (v$version).',
        'You already have the latest version installed (v$version).',
      );
  String get updateCheckError => _t(
        'No se pudieron comprobar actualizaciones. Revisa tu conexión a internet.',
        'Could not check for updates. Please check your internet connection.',
      );

  String get resetDialogTitle =>
      _t('Reiniciar adaptador ESP32', 'Restart ESP32 Adapter');
  String get resetDialogBody => _t(
        'Se enviará el comando de reinicio (0x38) al adaptador BlueRetro. '
        'Tus puertos, perfiles y configuraciones guardadas en memoria NVS se conservarán.',
        'This sends the restart command (0x38) to your BlueRetro adapter. '
        'Your port states, presets, and settings saved in NVS flash will be preserved.',
      );

  String get deviceInfoTitle =>
      _t('Información del adaptador', 'Adapter Information');
  String get infoLabelApp => 'App';
  String get infoLabelDevice => _t('Dispositivo', 'Device');
  String get infoLabelBleId => _t('ID BLE', 'BLE ID');
  String get infoLabelFirmware => 'Firmware';
  String get infoLabelProject => _t('Proyecto', 'Project');
  String get autoReconnectTitle =>
      _t('Reconexión automática', 'Auto-reconnect');
  String get autoReconnectSubtitle => _t(
        'Intentar reconectar automáticamente si se pierde la señal BLE',
        'Automatically attempt to reconnect if the BLE link drops',
      );
  String get checkUpdateButton =>
      _t('Buscar actualización', 'Check for update');

  // ---------------------------------------------------------------------------
  // Connection Banner
  // ---------------------------------------------------------------------------
  String reconnectTo(String name) =>
      _t('Reconectar a $name', 'Reconnect to $name');
  String lastFrameLabel(String log) =>
      _t('Última trama: $log', 'Last frame: $log');
  String get statusConnectedTitle =>
      _t('BlueRetro conectado', 'BlueRetro Connected');
  String get statusConnectedSubtitle =>
      _t('Conectado por BLE GATT', 'Connected via BLE GATT');
  String get statusConnectingTitle => _t('Conectando...', 'Connecting...');
  String get statusConnectingSubtitle =>
      _t('Estableciendo enlace BLE GATT', 'Establishing BLE GATT link');
  String get statusSyncingTitle =>
      _t('Sincronizando puertos...', 'Syncing ports...');
  String get statusSyncingSubtitle => _t(
        'Leyendo estado de P1–P4 desde la memoria NVS del ESP32',
        'Reading P1–P4 state from ESP32 NVS memory',
      );
  String get statusScanningTitle => _t(
        'Buscando adaptadores BlueRetro...',
        'Scanning for BlueRetro adapters...',
      );
  String get statusScanningSubtitle => _t(
        'Filtrando por servicio 56830f56-...-9a00',
        'Filtering by service 56830f56-...-9a00',
      );
  String get statusDisconnectedTitle =>
      _t('Sin conexión BLE', 'Not connected');
  String get statusDisconnectedSubtitle => _t(
        'Toca Conectar para buscar tu adaptador BlueRetro',
        'Tap Connect to find your BlueRetro adapter',
      );

  // ---------------------------------------------------------------------------
  // Port Card & Protocol Models
  // ---------------------------------------------------------------------------
  String portTitle(int portIndex) =>
      _t('Puerto ${portIndex + 1}', 'Port ${portIndex + 1}');
  String get portBluetoothActive =>
      _t('Bluetooth activo', 'Bluetooth Active');
  String get portWiredHiZ =>
      _t('Control por cable (Hi-Z)', 'Wired Controller (Hi-Z)');
  String get portSwitchOn => 'ON (BT)';
  String get portSwitchOff => 'OFF (Hi-Z)';
  String tooltipEditPort(String shortLabel) => _t(
        'Editar botones, joysticks y accesorios de $shortLabel',
        'Edit buttons, sticks, and accessories for $shortLabel',
      );
  String get mappingPresetLabel =>
      _t('Preajuste de mapeo', 'Mapping Preset');
  String get portHiZHelper => _t(
        'Bus liberado en alta impedancia (Hi-Z) para usar un control original por cable sin interferencias.',
        'Bus released in high-impedance (Hi-Z) so you can plug in an original wired controller with no conflict.',
      );

  String mappingPresetDescription(MappingPreset preset) {
    switch (preset) {
      case MappingPreset.xbox:
        return _t(
          'Mapeo posicional estándar (Xbox A/B/X/Y)',
          'Standard positional layout (Xbox A/B/X/Y)',
        );
      case MappingPreset.nintendoSwitch:
        return _t(
          'Botones frontales intercambiados (Switch A↔B, X↔Y)',
          'Swapped face buttons (Switch A↔B, X↔Y)',
        );
      case MappingPreset.ps4:
        return _t(
          'DualShock 4 / DualSense (Touchpad→Select, gatillos adaptados)',
          'DualShock 4 / DualSense (Touchpad→Select, adapted triggers)',
        );
    }
  }

  // ---------------------------------------------------------------------------
  // Scanner Sheet
  // ---------------------------------------------------------------------------
  String get scannerTitle =>
      _t('Buscar adaptador BlueRetro', 'Find BlueRetro Adapter');
  String get scannerFilterStrict => _t(
        'Solo dispositivos BlueRetro (${BlueRetroUuids.serviceUuid})',
        'BlueRetro devices only (${BlueRetroUuids.serviceUuid})',
      );
  String get scannerFilterAll => _t(
        'Mostrando todos los dispositivos BLE cercanos',
        'Showing all nearby BLE devices',
      );
  String get scannerSearching => _t(
        'Buscando adaptadores BlueRetro cercanos...',
        'Searching for nearby BlueRetro adapters...',
      );
  String get scannerEmpty => _t(
        'No se encontraron adaptadores BlueRetro. Verifica que el ESP32 esté encendido.',
        'No BlueRetro adapters found. Make sure your ESP32 is powered on.',
      );

  // ---------------------------------------------------------------------------
  // Profiles Sheet
  // ---------------------------------------------------------------------------
  String get profilesTitle =>
      _t('Perfiles favoritos (4 puertos)', 'Saved Profiles (4 Ports)');
  String get profilesSubtitle => _t(
        'Guarda combinaciones de puertos BT/Cable y aplícalas al ESP32 con un solo toque.',
        'Save BT/Wired port combinations and apply them to your ESP32 with one tap.',
      );
  String get profilesNameHint => _t(
        'Ej: N64 P1 Cable + P2–P4 Switch',
        'e.g. N64 P1 Wired + P2–P4 Switch',
      );
  String profileSavedSnack(String name) =>
      _t('Perfil "$name" guardado.', 'Profile "$name" saved.');
  String get tooltipDeleteProfile => _t('Eliminar perfil', 'Delete profile');

  // ---------------------------------------------------------------------------
  // Update Dialog & Service
  // ---------------------------------------------------------------------------
  String get updateMandatoryTitle =>
      _t('Actualización obligatoria', 'Required Update');
  String get updateAvailableTitle =>
      _t('Nueva versión disponible', 'New Version Available');
  String updateVersionCompare(String current, String latest) => _t(
        'Instalada: v$current  →  Nueva: v$latest',
        'Installed: v$current  →  New: v$latest',
      );
  String get updateMandatoryMessage => _t(
        'Esta versión requiere actualizar para continuar usando la aplicación.',
        'This version requires updating to continue using the app.',
      );
  String get updateReleaseNotesLabel => _t('Novedades:', 'What\'s new:');
  String get updateLater => _t('Más tarde', 'Later');
  String get updateNow => _t('Actualizar ahora', 'Update Now');
  String get updateAction => _t('Actualizar', 'Update');

  String updateHttp404(String owner, String repo) => _t(
        'No hay versiones publicadas accesibles en $owner/$repo (HTTP 404).',
        'No accessible releases found in $owner/$repo (HTTP 404).',
      );
  String get updateHttp403 => _t(
        'Límite de consultas de GitHub alcanzado (HTTP 403). Intenta de nuevo en unos minutos.',
        'GitHub API rate limit reached (HTTP 403). Please try again in a few minutes.',
      );
  String updateHttpError(int statusCode) => _t(
        'Error al consultar actualizaciones en GitHub (HTTP $statusCode).',
        'Error checking GitHub updates (HTTP $statusCode).',
      );
  String get updateInvalidJson => _t(
        'Respuesta inválida del servidor de versiones.',
        'Invalid response from the release server.',
      );

  // ---------------------------------------------------------------------------
  // Provider Errors & Status Messages
  // ---------------------------------------------------------------------------
  String get errBlePermissions => _t(
        'Se requieren permisos de Bluetooth (y Ubicación en Android 11 o inferior) para buscar adaptadores BlueRetro.',
        'Bluetooth permissions (and Location on Android 11 or lower) are required to scan for BlueRetro adapters.',
      );
  String get errBluetoothOff => _t(
        'Activa el Bluetooth en tu dispositivo para continuar.',
        'Turn on Bluetooth on your device to continue.',
      );
  String errScanStart(Object e) => _t(
        'No se pudo iniciar el escaneo BLE: $e',
        'Could not start BLE scan: $e',
      );
  String get errSyncLost => _t(
        'Se perdió la conexión durante la sincronización.',
        'Connection lost during synchronization.',
      );
  String errConnectFailed(Object e) =>
      _t('No se pudo conectar: $e', 'Could not connect: $e');
  String get errReconnectPerms => _t(
        'Faltan permisos de Bluetooth para reconectar.',
        'Bluetooth permissions are required to reconnect.',
      );
  String get errBluetoothDisabled =>
      _t('Bluetooth desactivado.', 'Bluetooth is turned off.');
  String errSyncPorts(Object e) =>
      _t('Error al sincronizar puertos: $e', 'Failed to sync ports: $e');
  String get errConnectFirst => _t(
        'Conecta un adaptador BlueRetro primero.',
        'Connect a BlueRetro adapter first.',
      );
  String get errStockNoPortControl => _t(
        'Este adaptador tiene BlueRetro original. Ve a "Flashear ESP32" > "BLE (OTA)" para instalar el firmware modificado.',
        'This adapter is running stock BlueRetro. Go to "Flash ESP32" > "BLE (OTA)" to install the modified firmware.',
      );
  String errUpdatePort(int portIndex, Object e) => _t(
        'Error al actualizar P${portIndex + 1}: $e',
        'Failed to update P${portIndex + 1}: $e',
      );
  String get errConnectForProfile => _t(
        'Conecta un adaptador BlueRetro para aplicar el perfil.',
        'Connect a BlueRetro adapter to apply this profile.',
      );
  String get logResetSent =>
      _t('TX [0x38] Reinicio ESP32', 'TX [0x38] ESP32 Restart');
  String errResetFailed(Object e) => _t(
        'Error al reiniciar el adaptador: $e',
        'Failed to restart adapter: $e',
      );
  String get errConnectForFactory => _t(
        'Conecta un adaptador BlueRetro por BLE primero.',
        'Connect a BlueRetro adapter via BLE first.',
      );
  String get logFactorySent => _t(
        'TX [0x39] Restablecimiento de fábrica',
        'TX [0x39] Factory Reset',
      );
  String get errConnectForOta => _t(
        'Conecta primero un adaptador BlueRetro por BLE para usar la actualización inalámbrica.',
        'Connect a BlueRetro adapter via BLE first to use wireless OTA updates.',
      );

  // ---------------------------------------------------------------------------
  // Controller Editor Screen
  // ---------------------------------------------------------------------------
  String get editorTitle => _t('Editar controles', 'Controller Editor');
  String get editorReloadTooltip =>
      _t('Recargar configuración desde el ESP32', 'Reload config from ESP32');
  String get editorTabSticks => _t('Joysticks', 'Sticks');
  String get editorTabGcTriggers => _t('Gatillos GC', 'GC Triggers');
  String get editorTabButtons => _t('Botones', 'Buttons');
  String get editorLoading => _t(
        'Leyendo configuración del ESP32...',
        'Reading configuration from ESP32...',
      );
  String editorLoadError(int portIndex, Object e) => _t(
        'No se pudo leer la configuración de P${portIndex + 1}: $e',
        'Could not read P${portIndex + 1} configuration: $e',
      );
  String editorSavedSnack(int portIndex) => _t(
        '¡Configuración de Puerto ${portIndex + 1} guardada en el ESP32!',
        'Port ${portIndex + 1} configuration saved to ESP32!',
      );
  String editorSaveError(Object e) =>
      _t('Error al guardar en el ESP32: $e', 'Failed to save to ESP32: $e');
  String get editorUnsavedTitle =>
      _t('Cambios sin guardar', 'Unsaved Changes');
  String editorUnsavedBody(int currentPort, int nextPort) => _t(
        'Tienes cambios sin guardar en Puerto ${currentPort + 1}. '
        '¿Deseas descartarlos y cargar Puerto ${nextPort + 1}?',
        'You have unsaved changes on Port ${currentPort + 1}. '
        'Discard them and load Port ${nextPort + 1}?',
      );
  String get editorDisconnectedTitle => _t(
        'Conecta tu adaptador BlueRetro primero',
        'Connect your BlueRetro adapter first',
      );
  String get editorDisconnectedBody => _t(
        'El editor lee y guarda botones, joysticks, Rumble Pak y gatillos de 2 etapas directamente en la memoria del ESP32 vía BLE.',
        'The editor reads and writes button mappings, sticks, Rumble Pak, and 2-stage triggers directly to the ESP32 over BLE.',
      );
  String get editorFindAndConnect =>
      _t('Buscar y conectar BlueRetro', 'Find & Connect BlueRetro');

  String get editorSpecialSectionTitle => _t(
        'Funciones especiales y accesorios',
        'Special Features & Accessories',
      );
  String get editorAccessoryLabel => _t(
        'Accesorio virtual (Rumble Pak / Memoria)',
        'Virtual Accessory (Rumble Pak / Memory)',
      );
  String get editorDeviceModeLabel =>
      _t('Modo de control en la consola', 'Console Controller Mode');
  String get editorDeviceModeHelperGc => _t(
        'GamePad Alt alterna los botones A/B/X/Y por nombre frente a posición física.',
        'GamePad Alt swaps A/B/X/Y layout between label-based and positional.',
      );
  String get editorDeviceModeHelperDefault => _t(
        'Usa GamePad estándar en la mayoría de los juegos.',
        'Use standard GamePad for most games.',
      );
  String get editorN64BankTitle => _t(
        'Banco de memoria N64 (Controller Pak)',
        'N64 Memory Bank (Controller Pak)',
      );
  String editorBankLabel(int bankNumber) =>
      _t('Banco $bankNumber', 'Bank $bankNumber');

  String get editorLeftStickTitle => _t(
        'Joystick izquierdo (palanca principal)',
        'Left Stick (Main Analog Stick)',
      );
  String get editorLeftStickSubtitle => _t(
        'Si la palanca de tu mando (ej. Xbox) se queda pegada arriba o abajo, sube la zona muerta a 13%–18%.',
        'If your controller stick (e.g. Xbox) drifts or sticks up/down, raise the deadzone to 13%–18%.',
      );
  String editorRightStickTitle(EditorConsoleType console) =>
      console == EditorConsoleType.n64
          ? _t(
              'Joystick derecho (botones C en N64)',
              'Right Stick (N64 C-Buttons)',
            )
          : _t(
              'Joystick derecho (C-Stick / Stick Der)',
              'Right Stick (C-Stick / Right Analog)',
            );
  String get editorRightStickSubtitle => _t(
        'Ajusta zona muerta, sensibilidad máxima o inversión de ejes.',
        'Adjust deadzone, maximum sensitivity, or axis inversion.',
      );
  String editorDeadzoneLabel(double pct) => _t(
        'Zona muerta (Deadzone): ${pct.toStringAsFixed(1)}%',
        'Deadzone: ${pct.toStringAsFixed(1)}%',
      );
  String get editorAntiDriftButton => _t('Anti-drift 15%', 'Anti-drift 15%');
  String editorSensitivityLabel(int maxPct) => _t(
        'Sensibilidad / alcance máximo: $maxPct%',
        'Sensitivity / Max range: $maxPct%',
      );
  String get editorInvertY => _t('Invertir Y (↑/↓)', 'Invert Y (↑/↓)');
  String get editorInvertX => _t('Invertir X (←/→)', 'Invert X (←/→)');
  String get editorResponseCurve =>
      _t('Curva de respuesta', 'Response Curve');

  // GameCube 2-Stage Triggers
  String get gcBannerTitle => _t(
        'Gatillos de 2 etapas en GameCube (ej. Super Mario Sunshine)',
        'GameCube 2-Stage Triggers (e.g. Super Mario Sunshine)',
      );
  String get gcBannerBody => _t(
        '• Presión suave (R/L analógico): corre mientras echas agua.\n'
        '• Click al fondo (R/L digital): plántate quieto para apuntar.\n'
        'Con Xbox/PS4 elige "2 etapas en el mismo gatillo" y ajusta el umbral del Click (ej. 90%). '
        'Con Switch Pro elige "Separado: Bumper suave + Gatillo Click".',
        '• Soft press (R/L analog): run while spraying water.\n'
        '• Full click (R/L digital): stand still to aim.\n'
        'On Xbox/PS4 choose "2 stages on the same trigger" and set the Click threshold (e.g. 90%). '
        'On Switch Pro choose "Split: Bumper soft + Trigger click".',
      );
  String get gcRightTriggerTitle => _t(
        'Gatillo R (derecho · agua en Mario Sunshine)',
        'R Trigger (Right · FLUDD in Mario Sunshine)',
      );
  String get gcLeftTriggerTitle => _t('Gatillo L (izquierdo)', 'L Trigger (Left)');
  String gcModeLabel(String trig, String bump) =>
      _t('Modo de 2 etapas ($trig / $bump)', '2-Stage Mode ($trig / $bump)');
  String gcSoftStrengthLabel(int pct) => _t(
        'Fuerza de presión suave (analógico): $pct%',
        'Soft press strength (analog): $pct%',
      );
  String gcSoftStrengthHintDual(String trig) => _t(
        'Recomendado: 85%–100% para rango analógico completo al presionar suavemente $trig.',
        'Recommended: 85%–100% for full analog range when pressing $trig halfway.',
      );
  String gcSoftStrengthHintSplit(String bump) => _t(
        'Recomendado: 55%–75% para que $bump dispare agua corriendo sin activar el click.',
        'Recommended: 55%–75% so $bump sprays while running without triggering the click.',
      );
  String gcClickThresholdLabel(int pct) => _t(
        'Umbral para Click al fondo (plantarse): $pct%',
        'Full Click threshold (stand still): $pct%',
      );
  String gcClickThresholdHint(String trig, int pct) => _t(
        'Mientras presiones $trig por debajo de $pct% solo actúa la etapa suave; al pasar de $pct% se activa el Click.',
        'Pressing $trig below $pct% sends only the soft analog press; pressing past $pct% triggers the digital Click.',
      );
  String get gcQuickEnableDual => _t(
        'Activar 2 etapas en mismo gatillo (90%)',
        'Enable 2-stage on same trigger (90%)',
      );

  // Buttons Tab & Rule Dialogs
  String get editorAddRule => _t('Agregar regla', 'Add rule');
  String get editorReset1to1 => _t('Restaurar 1:1', 'Reset 1:1');
  String get editorNoRules => _t(
        'No hay reglas de mando configuradas.',
        'No controller mapping rules configured.',
      );
  String get editorMaxRulesSnack => _t(
        'Se alcanzó el límite máximo de 128 reglas.',
        'Maximum limit of 128 mapping rules reached.',
      );
  String get editorAddRuleTitle =>
      _t('Agregar regla de mapeo', 'Add Mapping Rule');
  String get editorSourceFieldLabel =>
      _t('Botón o eje de tu mando', 'Controller button or axis');
  String editorDestFieldLabel(String consoleShort) =>
      _t('Función en $consoleShort', 'Action on $consoleShort');
  String get editorControllerCol => _t('Mando', 'Controller');
  String get editorFineTuneTooltip => _t(
        'Ajuste fino (Max, Umbral, Zona muerta, Turbo)',
        'Fine-tune (Max, Threshold, Deadzone, Turbo)',
      );
  String get editorDeleteRuleTooltip => _t('Eliminar regla', 'Delete rule');
  String editorBadgeMax(int v) => 'Max $v%';
  String editorBadgeThreshold(int v) => _t('Umb $v%', 'Thr $v%');
  String editorBadgeTurbo(int v) => 'Turbo $v';

  String editorAdvMax(int v) =>
      _t('Alcance máximo (Max): $v%', 'Maximum range (Max): $v%');
  String editorAdvThreshold(int v) =>
      _t('Umbral de activación (Threshold): $v%', 'Activation threshold: $v%');
  String editorAdvDeadzone(double pct) => _t(
        'Zona muerta (Deadzone): ${pct.toStringAsFixed(1)}%',
        'Deadzone: ${pct.toStringAsFixed(1)}%',
      );
  String editorAdvTurbo(int v) => v == 0
      ? _t('Turbo: Desactivado', 'Turbo: Off')
      : _t('Turbo: Nivel $v', 'Turbo: Level $v');
  String get editorAdvScaling => _t('Curva de escalado', 'Scaling Curve');

  String get editorPendingChanges => _t(
        'Tienes cambios sin guardar',
        'You have unsaved changes',
      );
  String get editorSyncedWithEsp32 =>
      _t('Sincronizado con el ESP32', 'Synced with ESP32');
  String get editorSaving => _t('Guardando...', 'Saving...');
  String get editorSaveToEsp32 =>
      _t('Guardar en ESP32', 'Save to ESP32');

  // ---------------------------------------------------------------------------
  // Flash ESP32 Screen
  // ---------------------------------------------------------------------------
  String get flashTitle => _t('Flashear ESP32', 'Flash ESP32');
  String get flashTabUsb => 'USB (OTG)';
  String get flashTabBle => 'BLE (OTA)';
  String get flashBusyExitSnack => _t(
        'Espera a que termine la operación o presiona Cancelar antes de salir.',
        'Wait for the operation to finish or tap Cancel before leaving.',
      );
  String get flashSelectFwTitle =>
      _t('Elegir firmware BlueRetro (HW1)', 'Choose BlueRetro Firmware (HW1)');
  String flashAllConsolesLabel(int count) => _t(
        'Todas las consolas HW1 ($count firmwares)',
        'All HW1 consoles ($count firmwares)',
      );

  String get flashUsbInitialStatus => _t(
        'Conecta tu ESP32 con un cable USB OTG de datos para comenzar.',
        'Connect your ESP32 with a USB OTG data cable to get started.',
      );
  String get flashOtaInitialStatus => _t(
        'Conecta un adaptador BlueRetro por Bluetooth para actualizarlo sin cables.',
        'Connect a BlueRetro adapter over Bluetooth to update wirelessly.',
      );
  String flashUsbListError(Object e) => _t(
        'No se pudieron listar dispositivos USB: $e',
        'Could not list USB devices: $e',
      );
  String flashUsbPreparing(String shortLabel) => _t(
        'Preparando flasheo de $shortLabel por USB...',
        'Preparing USB flash for $shortLabel...',
      );
  String flashUsbSuccessSnack(String shortLabel) => _t(
        '¡ESP32 flasheado con BlueRetro HW1 ($shortLabel)! Ya puedes conectarlo por BLE.',
        'ESP32 flashed with BlueRetro HW1 ($shortLabel)! You can now connect over BLE.',
      );
  String get flashUsbStopped => _t('Flasheo detenido.', 'Flashing stopped.');

  String get eraseDialogTitle =>
      _t('Formatear / Borrar ESP32', 'Format / Erase ESP32');
  String get eraseDialogBody => _t(
        'Esta acción borrará por completo la memoria flash (4 MB) del ESP32:\n\n'
        '• Eliminará el firmware de BlueRetro y el bootloader.\n'
        '• Eliminará la configuración de puertos (NVS) y mandos emparejados.\n\n'
        'El ESP32 quedará completamente vacío hasta que vuelvas a flashearlo. ¿Deseas continuar?',
        'This will completely wipe the ESP32 flash memory (4 MB):\n\n'
        '• Removes the BlueRetro firmware and bootloader.\n'
        '• Deletes saved port settings (NVS) and paired controllers.\n\n'
        'The ESP32 will be completely blank until you flash it again. Continue?',
      );
  String get eraseDialogConfirm => _t('Sí, borrar todo', 'Yes, erase all');
  String get eraseStarting => _t(
        'Iniciando formateo completo del ESP32...',
        'Starting full ESP32 flash erase...',
      );
  String get eraseSuccessSnack => _t(
        '¡ESP32 formateado! BlueRetro y todos los datos fueron eliminados.',
        'ESP32 erased! BlueRetro and all stored data have been wiped.',
      );
  String get eraseStopped => _t('Formateo detenido.', 'Erase stopped.');

  String otaLoadingFile(String fileName) =>
      _t('Cargando $fileName...', 'Loading $fileName...');
  String otaSuccessSnack(String shortLabel) => _t(
        '¡Firmware $shortLabel instalado vía BLE OTA! Espera unos segundos mientras reinicia el ESP32.',
        '$shortLabel firmware installed via BLE OTA! Wait a few seconds while the ESP32 restarts.',
      );
  String get otaStopped =>
      _t('Actualización BLE OTA detenida.', 'BLE OTA update stopped.');

  String get factoryDialogTitle =>
      _t('Restablecer de fábrica (BLE)', 'Factory Reset (BLE)');
  String get factoryDialogBody => _t(
        'Se enviará el comando CFG_CMD_SYS_FACTORY (0x39) al ESP32 para borrar '
        'todos los mandos emparejados y configuraciones guardadas, manteniendo '
        'BlueRetro instalado.\n\n'
        'Si deseas eliminar BlueRetro por completo del ESP32, usa la opción '
        '"Formatear / Borrar ESP32" en la pestaña USB (OTG).',
        'This sends CFG_CMD_SYS_FACTORY (0x39) to the ESP32 to clear all paired '
        'controllers and saved settings while keeping BlueRetro installed.\n\n'
        'To completely wipe BlueRetro from the ESP32, use "Format / Erase ESP32" '
        'on the USB (OTG) tab.',
      );
  String get factorySentSnack => _t(
        'Comando de restablecimiento enviado. El ESP32 borrará la configuración y reiniciará.',
        'Factory reset sent. The ESP32 will clear its settings and restart.',
      );
  String factoryError(Object e) => _t(
        'Error al restablecer de fábrica: $e',
        'Factory reset failed: $e',
      );

  String get usbAndroidOnlyTitle => _t(
        'Flasheo USB OTG solo disponible en Android',
        'USB OTG Flashing is Android-Only',
      );
  String get usbAndroidOnlyBody => _t(
        'iOS no permite acceso directo a puertos USB-Serie (CH340/CP2102). '
        'Si tu ESP32 ya tiene BlueRetro, usa la pestaña BLE (OTA) para actualizarlo inalámbricamente.',
        'iOS does not allow direct access to USB-Serial adapters (CH340/CP2102). '
        'If your ESP32 already runs BlueRetro, use the BLE (OTA) tab to update wirelessly.',
      );
  String get usbGoToBleOta => _t('Ir a BLE (OTA)', 'Go to BLE (OTA)');

  String get usbBannerTitle => _t(
        'Flash completo o formateo total por USB OTG',
        'Full Flash or Complete Wipe over USB OTG',
      );
  String get usbBannerBody => _t(
        'Elige cualquiera de las 22 consolas HW1 para grabar los 4 archivos de BlueRetro con control de puertos Hi-Z y soporte de 4 mandos BLE, o formatea el ESP32 para dejarlo en blanco.',
        'Pick any of the 22 HW1 consoles to flash all 4 BlueRetro binaries (with Hi-Z port control and 4-BLE-controller fix), or format the ESP32 back to blank.',
      );
  String get usbDeviceCardTitle =>
      _t('Dispositivo ESP32 USB', 'ESP32 USB Device');
  String get usbRefreshTooltip =>
      _t('Actualizar dispositivos USB', 'Refresh USB devices');
  String get usbNoDeviceMsg => _t(
        'No se detecta ningún ESP32 por USB.\n'
        'Conecta tu ESP32 al teléfono con un cable/adaptador OTG de datos y acepta el permiso USB.',
        'No ESP32 detected over USB.\n'
        'Connect your ESP32 using a USB OTG data cable/adapter and grant USB permission.',
      );
  String get usbGenericAdapter =>
      _t('Adaptador USB-Serie', 'USB-Serial Adapter');
  String get usbBaudRateTitle =>
      _t('Velocidad de flasheo (baudios)', 'Flashing speed (baud rate)');
  String get usbBaudFast => _t('460800 (Rápido)', '460800 (Fast)');
  String get usbBaudSafe => _t('115200 (Seguro)', '115200 (Safe)');
  String get usbFilesCardTitle =>
      _t('Archivos a grabar en el ESP32', 'Files to Flash to ESP32');
  String usbFlashBtnBusy(String shortLabel) =>
      _t('Flasheando $shortLabel...', 'Flashing $shortLabel...');
  String usbFlashBtnIdle(String shortLabel) =>
      _t('Flashear $shortLabel por USB', 'Flash $shortLabel via USB');
  String get usbEraseBtnBusy =>
      _t('Formateando memoria flash...', 'Erasing flash memory...');
  String get usbEraseBtnIdle => _t(
        'Formatear / Borrar ESP32 (Eliminar BlueRetro)',
        'Format / Erase ESP32 (Remove BlueRetro)',
      );
  String get usbBootTip => _t(
        'Consejo: si tu ESP32 no entra solo en modo bootloader, mantén presionado el botón BOOT de la placa mientras tocas Flashear o Formatear.',
        'Tip: if your ESP32 does not enter bootloader mode automatically, hold down the BOOT button on the board while tapping Flash or Erase.',
      );
  String get usbLogTitle => _t('REGISTRO DE OPERACIÓN', 'OPERATION LOG');

  String get otaBannerTitle => _t(
        'Actualización inalámbrica BLE OTA',
        'Wireless BLE OTA Update',
      );
  String get otaBannerBody => _t(
        'Si tu ESP32 ya tiene BlueRetro (original o modificado), puedes instalar cualquiera de los 22 firmwares HW1 por Bluetooth, sin cables.',
        'If your ESP32 already runs BlueRetro (stock or modified), you can flash any of the 22 HW1 firmwares over Bluetooth — no cables required.',
      );
  String otaConnectedTo(String name) =>
      _t('Conectado a $name', 'Connected to $name');
  String get otaNotConnected => _t(
        'Sin adaptador BlueRetro conectado',
        'No BlueRetro adapter connected',
      );
  String otaCurrentFw(String fw, bool hasPortCtrl) => _t(
        'Firmware actual: $fw (${hasPortCtrl ? "con control de puertos" : "BlueRetro original"})',
        'Current firmware: $fw (${hasPortCtrl ? "with port control" : "stock BlueRetro"})',
      );
  String otaFileToInstall(String fileName, String size) => _t(
        'Archivo a instalar: $fileName ($size)',
        'File to install: $fileName ($size)',
      );
  String get otaConnectHint => _t(
        'Conecta tu adaptador BlueRetro primero. Funciona incluso con BlueRetro original.',
        'Connect your BlueRetro adapter first. Works even on stock BlueRetro firmware.',
      );
  String get otaBtnBusy =>
      _t('Actualizando por BLE...', 'Updating via BLE...');
  String otaBtnIdle(String shortLabel) =>
      _t('Instalar $shortLabel por BLE', 'Install $shortLabel via BLE');
  String get otaFactoryResetBtn => _t(
        'Borrar config y mandos (Fábrica BLE)',
        'Clear Config & Controllers (BLE Factory Reset)',
      );
  String get otaKeepOpenTip => _t(
        'No apagues el ESP32 ni cierres la app durante la transferencia. '
        'Al llegar al 100%, el ESP32 se reiniciará automáticamente con el nuevo firmware.',
        'Do not power off the ESP32 or close the app during transfer. '
        'At 100%, the ESP32 will automatically restart with the new firmware.',
      );

  // ---------------------------------------------------------------------------
  // Enum Labels (Consoles, Accessories, Modes, Triggers, Buttons, Firmwares)
  // ---------------------------------------------------------------------------
  String consoleShortLabel(EditorConsoleType c) => c.shortLabel;

  String accessoryLabel(BrAccessoryMode m) {
    switch (m) {
      case BrAccessoryMode.none:
        return _t('Ninguno', 'None');
      case BrAccessoryMode.memory:
        return _t('Controller Pak (Memoria)', 'Controller Pak (Memory)');
      case BrAccessoryMode.rumble:
        return _t('Rumble Pak (Vibración)', 'Rumble Pak (Vibration)');
      case BrAccessoryMode.both:
        return _t('Memoria + Vibración', 'Memory + Vibration');
    }
  }

  String accessoryDescription(BrAccessoryMode m) {
    switch (m) {
      case BrAccessoryMode.none:
        return _t('Sin accesorio virtual conectado', 'No virtual accessory attached');
      case BrAccessoryMode.memory:
        return _t(
          'Memoria virtual en N64 (4 bancos)',
          'Virtual N64 memory card (4 banks)',
        );
      case BrAccessoryMode.rumble:
        return _t(
          'Vibración activa en N64, GameCube y PS1/PS2',
          'Rumble enabled for N64, GameCube, and PS1/PS2',
        );
      case BrAccessoryMode.both:
        return _t(
          'Ambos accesorios activos cuando la consola lo soporta',
          'Both accessories enabled where supported by the console',
        );
    }
  }

  String deviceModeLabel(BrDeviceMode m) {
    switch (m) {
      case BrDeviceMode.gamePad:
        return _t('Control estándar (GamePad)', 'Standard Controller (GamePad)');
      case BrDeviceMode.gamePadAlt:
        return _t(
          'Control alternativo (GamePad Alt)',
          'Alternate Controller (GamePad Alt)',
        );
      case BrDeviceMode.keyboard:
        return _t('Teclado', 'Keyboard');
      case BrDeviceMode.mouse:
        return _t('Ratón (Mouse)', 'Mouse');
    }
  }

  String scalingModeLabel(BrScalingMode m) {
    switch (m) {
      case BrScalingMode.linear:
        return _t('Lineal (Recomendado)', 'Linear (Recommended)');
      case BrScalingMode.passthrough:
        return _t('Directo (Sin reescalar)', 'Passthrough (No scaling)');
    }
  }

  String gcTriggerModeLabel(GcTriggerMode m) {
    switch (m) {
      case GcTriggerMode.dualStageOnTrigger:
        return _t(
          '2 etapas en el mismo gatillo (Xbox / PS4)',
          '2 stages on the same trigger (Xbox / PS4)',
        );
      case GcTriggerMode.splitBumperSoftTriggerClick:
        return _t(
          'Separado: Bumper suave + Gatillo Click (Switch)',
          'Split: Bumper soft + Trigger Click (Switch)',
        );
      case GcTriggerMode.splitTriggerSoftBumperClick:
        return _t(
          'Separado: Gatillo suave + Bumper Click',
          'Split: Trigger soft + Bumper Click',
        );
      case GcTriggerMode.custom:
        return _t(
          'Personalizado (reglas manuales)',
          'Custom (manual rules)',
        );
    }
  }

  String gcTriggerModeDescription(GcTriggerMode m) {
    switch (m) {
      case GcTriggerMode.dualStageOnTrigger:
        return _t(
          'Presión suave = analógico (correr y echar agua). Presión al fondo = Click digital (plantarse fijo).',
          'Soft press = analog (run while spraying). Full press = digital Click (stand still).',
        );
      case GcTriggerMode.splitBumperSoftTriggerClick:
        return _t(
          'R1/L1 hace presión media analógica (correr y echar agua) y R2/L2 hace el Click completo (plantarse).',
          'R1/L1 sends half-press analog (run & spray) and R2/L2 triggers the full Click (stand still).',
        );
      case GcTriggerMode.splitTriggerSoftBumperClick:
        return _t(
          'R2/L2 hace presión media analógica y R1/L1 hace el Click completo.',
          'R2/L2 sends half-press analog and R1/L1 triggers the full Click.',
        );
      case GcTriggerMode.custom:
        return _t(
          'Usa las reglas configuradas manualmente en la pestaña Botones.',
          'Uses the rules configured manually in the Buttons tab.',
        );
    }
  }

  String firmwareLabel(BlueRetroFirmwareTarget t) {
    if (!isEnglish) return t.label;
    switch (t) {
      case BlueRetroFirmwareTarget.universal:
        return 'Universal (All Consoles)';
      case BlueRetroFirmwareTarget.n64:
        return 'Nintendo 64 (N64)';
      case BlueRetroFirmwareTarget.gamecube:
        return 'GameCube (GC)';
      case BlueRetroFirmwareTarget.playstation:
        return 'PlayStation 1 / PlayStation 2';
      case BlueRetroFirmwareTarget.nes:
        return 'NES / Famicom';
      case BlueRetroFirmwareTarget.snes:
        return 'Super Nintendo (SNES)';
      case BlueRetroFirmwareTarget.genesis:
        return 'Sega Genesis / Mega Drive';
      case BlueRetroFirmwareTarget.saturn:
        return 'Sega Saturn';
      case BlueRetroFirmwareTarget.dreamcast:
        return 'Sega Dreamcast';
      case BlueRetroFirmwareTarget.pcEngine:
        return 'PC Engine / TurboGrafx-16';
      case BlueRetroFirmwareTarget.real3do:
        return '3DO Interactive Multiplayer';
      case BlueRetroFirmwareTarget.jaguar:
        return 'Atari Jaguar';
      case BlueRetroFirmwareTarget.cdi:
        return 'Philips CD-i';
      case BlueRetroFirmwareTarget.pcfx:
        return 'NEC PC-FX';
      case BlueRetroFirmwareTarget.virtualboy:
        return 'Nintendo Virtual Boy';
      case BlueRetroFirmwareTarget.wiiExtension:
        return 'Wii Extension (NES/SNES Classic)';
      case BlueRetroFirmwareTarget.gbahd:
        return 'GBA Consolizer / GBAHD';
      case BlueRetroFirmwareTarget.jvsArcade:
        return 'JVS Arcade';
      case BlueRetroFirmwareTarget.parallel1p:
        return 'Parallel 1P (5V Push-Pull)';
      case BlueRetroFirmwareTarget.parallel1p3v3:
        return 'Parallel 1P (3.3V Open-Drain)';
      case BlueRetroFirmwareTarget.parallel2p:
        return 'Parallel 2P (5V Push-Pull)';
      case BlueRetroFirmwareTarget.parallel2p3v3:
        return 'Parallel 2P (3.3V Open-Drain)';
    }
  }

  String firmwareSubtitle(BlueRetroFirmwareTarget t) {
    if (!isEnglish) return t.subtitle;
    switch (t) {
      case BlueRetroFirmwareTarget.universal:
        return 'HW1 auto-detection (N64, GameCube, PS1, PS2 & more)';
      case BlueRetroFirmwareTarget.n64:
        return 'Dedicated HW1 firmware for Nintendo 64';
      case BlueRetroFirmwareTarget.gamecube:
        return 'Dedicated HW1 firmware for Nintendo GameCube';
      case BlueRetroFirmwareTarget.playstation:
        return 'Dedicated HW1 firmware for PS1 & PS2';
      case BlueRetroFirmwareTarget.nes:
        return 'Dedicated HW1 firmware for Nintendo Entertainment System';
      case BlueRetroFirmwareTarget.snes:
        return 'Dedicated HW1 firmware for SNES / Super Famicom';
      case BlueRetroFirmwareTarget.genesis:
        return 'Dedicated HW1 firmware for Sega Mega Drive / Genesis';
      case BlueRetroFirmwareTarget.saturn:
        return 'Dedicated HW1 firmware for Sega Saturn';
      case BlueRetroFirmwareTarget.dreamcast:
        return 'Dedicated HW1 firmware for Sega Dreamcast (Maple)';
      case BlueRetroFirmwareTarget.pcEngine:
        return 'Dedicated HW1 firmware for PC Engine / TG-16';
      case BlueRetroFirmwareTarget.real3do:
        return 'Dedicated HW1 firmware for 3DO';
      case BlueRetroFirmwareTarget.jaguar:
        return 'Dedicated HW1 firmware for Atari Jaguar';
      case BlueRetroFirmwareTarget.cdi:
        return 'Dedicated HW1 firmware for Philips CD-i';
      case BlueRetroFirmwareTarget.pcfx:
        return 'Dedicated HW1 firmware for NEC PC-FX';
      case BlueRetroFirmwareTarget.virtualboy:
        return 'Dedicated HW1 firmware for Virtual Boy';
      case BlueRetroFirmwareTarget.wiiExtension:
        return 'Dedicated HW1 firmware for Wii Extension / Classic Mini';
      case BlueRetroFirmwareTarget.gbahd:
        return 'Dedicated HW1 firmware for Game Boy Advance HD';
      case BlueRetroFirmwareTarget.jvsArcade:
        return 'Dedicated HW1 firmware for JVS Arcade cabinets';
      case BlueRetroFirmwareTarget.parallel1p:
        return 'Atari, Master System, Neo Geo, C64, Amiga (1 Player)';
      case BlueRetroFirmwareTarget.parallel1p3v3:
        return '3.3V parallel consoles (1 Player)';
      case BlueRetroFirmwareTarget.parallel2p:
        return 'Atari, Master System, Neo Geo, C64, Amiga (2 Players)';
      case BlueRetroFirmwareTarget.parallel2p3v3:
        return '3.3V parallel consoles (2 Players)';
    }
  }

  String segmentDisplayName(Esp32FlashSegment seg) {
    if (!isEnglish) return seg.name;
    switch (seg.offset) {
      case 0x1000:
        return 'Bootloader';
      case 0x8000:
        return 'Partition Table';
      case 0xD000:
        return 'Initial OTA Data';
      default:
        return seg.name;
    }
  }

  // ---------------------------------------------------------------------------
  // Controller Button Labels (Source & Console Destinations)
  // ---------------------------------------------------------------------------
  String sourceButtonLabel(int id) {
    if (!isEnglish) return BrButtonLabels.sourceLabel(id);
    return _enSourceLabels[id] ?? 'Button #$id';
  }

  String destinationButtonLabel(int id, EditorConsoleType console) {
    if (!isEnglish) return BrButtonLabels.destinationLabel(id, console);
    switch (console) {
      case EditorConsoleType.n64:
        return _enN64Labels[id] ?? sourceButtonLabel(id);
      case EditorConsoleType.gamecube:
        return _enGcLabels[id] ?? sourceButtonLabel(id);
      case EditorConsoleType.playstation:
        return _enPsLabels[id] ?? sourceButtonLabel(id);
      case EditorConsoleType.generic:
        return sourceButtonLabel(id);
    }
  }

  static const Map<int, String> _enSourceLabels = {
    BrPadBtn.lxLeft: 'Left Stick ←',
    BrPadBtn.lxRight: 'Left Stick →',
    BrPadBtn.lyDown: 'Left Stick ↓',
    BrPadBtn.lyUp: 'Left Stick ↑',
    BrPadBtn.rxLeft: 'Right Stick ←',
    BrPadBtn.rxRight: 'Right Stick →',
    BrPadBtn.ryDown: 'Right Stick ↓',
    BrPadBtn.ryUp: 'Right Stick ↑',
    BrPadBtn.ldLeft: 'D-Pad ←',
    BrPadBtn.ldRight: 'D-Pad →',
    BrPadBtn.ldDown: 'D-Pad ↓',
    BrPadBtn.ldUp: 'D-Pad ↑',
    BrPadBtn.rdLeft: 'Right D-Pad ←',
    BrPadBtn.rdRight: 'Right D-Pad →',
    BrPadBtn.rdDown: 'Right D-Pad ↓',
    BrPadBtn.rdUp: 'Right D-Pad ↑',
    BrPadBtn.rbLeft: 'X / Square (Left)',
    BrPadBtn.rbRight: 'B / Circle (Right)',
    BrPadBtn.rbDown: 'A / Cross (Bottom)',
    BrPadBtn.rbUp: 'Y / Triangle (Top)',
    BrPadBtn.mm: 'Start / Menu',
    BrPadBtn.ms: 'Select / View / -',
    BrPadBtn.mt: 'Home / Xbox / PS',
    BrPadBtn.mq: 'Share / Touchpad',
    BrPadBtn.lm: 'L2 / LT Trigger',
    BrPadBtn.ls: 'L1 / LB Bumper',
    BrPadBtn.lt: 'Extra Button L4',
    BrPadBtn.lj: 'Left Stick Click (L3)',
    BrPadBtn.rm: 'R2 / RT Trigger',
    BrPadBtn.rs: 'R1 / RB Bumper',
    BrPadBtn.rt: 'Extra Button R4',
    BrPadBtn.rj: 'Right Stick Click (R3)',
  };

  static const Map<int, String> _enN64Labels = {
    BrPadBtn.lxLeft: 'N64 Stick ←',
    BrPadBtn.lxRight: 'N64 Stick →',
    BrPadBtn.lyDown: 'N64 Stick ↓',
    BrPadBtn.lyUp: 'N64 Stick ↑',
    BrPadBtn.rxLeft: 'N64 C-Left',
    BrPadBtn.rxRight: 'N64 C-Right',
    BrPadBtn.ryDown: 'N64 C-Down',
    BrPadBtn.ryUp: 'N64 C-Up',
    BrPadBtn.ldLeft: 'N64 D-Pad ←',
    BrPadBtn.ldRight: 'N64 D-Pad →',
    BrPadBtn.ldDown: 'N64 D-Pad ↓',
    BrPadBtn.ldUp: 'N64 D-Pad ↑',
    BrPadBtn.rbDown: 'N64 A Button',
    BrPadBtn.rbLeft: 'N64 B Button',
    BrPadBtn.rbRight: 'N64 C-Down',
    BrPadBtn.rbUp: 'N64 C-Left',
    BrPadBtn.mm: 'N64 Start',
    BrPadBtn.mt: 'Toggle Rumble / MemPak',
    BrPadBtn.mq: 'Switch MemPak Bank',
    BrPadBtn.lm: 'N64 Z Trigger',
    BrPadBtn.ls: 'N64 L Button',
    BrPadBtn.lt: 'N64 C-Up',
    BrPadBtn.rm: 'N64 Z Trigger',
    BrPadBtn.rs: 'N64 R Button',
    BrPadBtn.rt: 'N64 C-Right',
  };

  static const Map<int, String> _enGcLabels = {
    BrPadBtn.lxLeft: 'GC Stick ←',
    BrPadBtn.lxRight: 'GC Stick →',
    BrPadBtn.lyDown: 'GC Stick ↓',
    BrPadBtn.lyUp: 'GC Stick ↑',
    BrPadBtn.rxLeft: 'GC C-Stick ←',
    BrPadBtn.rxRight: 'GC C-Stick →',
    BrPadBtn.ryDown: 'GC C-Stick ↓',
    BrPadBtn.ryUp: 'GC C-Stick ↑',
    BrPadBtn.ldLeft: 'GC D-Pad ←',
    BrPadBtn.ldRight: 'GC D-Pad →',
    BrPadBtn.ldDown: 'GC D-Pad ↓',
    BrPadBtn.ldUp: 'GC D-Pad ↑',
    BrPadBtn.rbDown: 'GC A Button',
    BrPadBtn.rbLeft: 'GC B Button',
    BrPadBtn.rbRight: 'GC X Button',
    BrPadBtn.rbUp: 'GC Y Button',
    BrPadBtn.mm: 'GC Start / Pause',
    BrPadBtn.ms: 'Swap A/B/X/Y (pos/name)',
    BrPadBtn.lm: 'GC L Analog (Soft Press)',
    BrPadBtn.ls: 'GC Z Button',
    BrPadBtn.lt: 'GC L Digital Click (Full)',
    BrPadBtn.rm: 'GC R Analog (Soft Press)',
    BrPadBtn.rs: 'GC Z Button',
    BrPadBtn.rt: 'GC R Digital Click (Full)',
  };

  static const Map<int, String> _enPsLabels = {
    BrPadBtn.lxLeft: 'PS Left Stick ←',
    BrPadBtn.lxRight: 'PS Left Stick →',
    BrPadBtn.lyDown: 'PS Left Stick ↓',
    BrPadBtn.lyUp: 'PS Left Stick ↑',
    BrPadBtn.rxLeft: 'PS Right Stick ←',
    BrPadBtn.rxRight: 'PS Right Stick →',
    BrPadBtn.ryDown: 'PS Right Stick ↓',
    BrPadBtn.ryUp: 'PS Right Stick ↑',
    BrPadBtn.ldLeft: 'PS D-Pad ←',
    BrPadBtn.ldRight: 'PS D-Pad →',
    BrPadBtn.ldDown: 'PS D-Pad ↓',
    BrPadBtn.ldUp: 'PS D-Pad ↑',
    BrPadBtn.rbDown: 'PS Cross (✕)',
    BrPadBtn.rbRight: 'PS Circle (○)',
    BrPadBtn.rbLeft: 'PS Square (□)',
    BrPadBtn.rbUp: 'PS Triangle (△)',
    BrPadBtn.mm: 'PS Start',
    BrPadBtn.ms: 'PS Select',
    BrPadBtn.lm: 'PS L2',
    BrPadBtn.ls: 'PS L1',
    BrPadBtn.lj: 'PS L3',
    BrPadBtn.rm: 'PS R2',
    BrPadBtn.rs: 'PS R1',
    BrPadBtn.rj: 'PS R3',
  };
}
