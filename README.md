**Español** | [English](README.en.md)

# HiZBlue (App Android + Firmware BlueRetro HW1 Modificado)

Aplicación en **Flutter (Android)** para controlar, editar y flashear adaptadores **BlueRetro HW1 (ESP32)** directamente desde el teléfono, sin necesidad de PC.

> **Créditos y licencia:** Este proyecto está basado en **BlueRetro**, creado por **Jacques Gagnon (`darthcloud`)** (https://github.com/darthcloud/BlueRetro), distribuido bajo **Apache License 2.0**. Es un proyecto independiente y no está afiliado oficialmente al autor original. Consulta [NOTICE.md](NOTICE.md) y [LICENSE-BLUERETRO-APACHE-2.0.txt](LICENSE-BLUERETRO-APACHE-2.0.txt) para el detalle completo de atribuciones y modificaciones.

---

## Consolas Compatibles

Esta app está diseñada para adaptadores **BlueRetro HW1 (ESP32 estándar de 4 MB)**. Al iniciar, **HiZBlue** descarga automáticamente los **22 firmwares HW1 precompilados** en la carpeta `data` de la app (solo si no los tiene descargados, y los reemplaza automáticamente si hay una nueva versión en `firmwares/hw1/manifest.json`):

| Firmware embebido | Consolas soportadas | Modo Hi-Z (cable original sin desconectar ESP32) | Funciones especiales |
| :--- | :--- | :---: | :--- |
| **Universal (`Universal`)** | Autodetección de consolas compatibles con BlueRetro HW1 | Sí en N64, GameCube, PS1 y PS2 | Todas las de BlueRetro HW1 |
| **Nintendo 64 (`N64`)** | Nintendo 64 (hasta 4 puertos) | Sí (software Hi-Z en `nsi`) | Rumble Pak, Controller Pak (4 bancos), botones C |
| **GameCube (`GameCube`)** | Nintendo GameCube (hasta 4 puertos) | Sí (software Hi-Z en `nsi`) | Vibración, gatillos L/R de 2 etapas (ej. *Super Mario Sunshine*), modo GamePad Alt |
| **PlayStation 1 / 2 (`PS1 / PS2`)** | PlayStation 1 (PSX) y PlayStation 2 | Sí (software Hi-Z en `ps_spi`) | Vibración DualShock, remapeo completo |
| **Otras 18 consolas HW1** | NES, SNES, Genesis/Mega Drive, Saturn, Dreamcast, PC Engine/TG-16, 3DO, Jaguar, CD-i, PC-FX, Virtual Boy, Wii Extension, GBAHD, JVS Arcade, Parallel 1P/2P (5V y 3.3V) | Dreamcast / Wii Ext vía `port_cfg` | Firmware dedicado sin autodetección |

### Mandos Bluetooth compatibles (vía BlueRetro)
Xbox One / Series X|S (BLE — **hasta 4 mandos Xbox BLE simultáneos sin desconexiones**), PlayStation 3 / 4 / 5, Nintendo Switch Pro / Joy-Con, Wii / Wii U Pro y mandos HID Bluetooth genéricos.

---

## Instrucciones de Uso

### 1. Flashear el ESP32 desde la app (primera vez o cambio de consola)
1. Abre **HiZBlue** y toca el ícono de **chip (`Flashear ESP32`)** en la barra superior.
2. Elige cualquiera de los **22 firmwares HW1** disponibles (acceso rápido para **Universal**, **N64**, **GameCube**, **PS1 / PS2** y selector desplegable para las 18 consolas restantes).
3. **Si tu ESP32 es nuevo o está vacío (pestaña `USB (OTG)`):**
   - Conecta el ESP32 al teléfono usando un **cable/adaptador USB OTG de datos** (chips CH340, CP2102 o FTDI) y acepta el permiso USB.
   - Toca **`Flashear [Consola] por USB`**. *(Si tu placa no entra sola en modo bootloader, mantén presionado el botón **BOOT** del ESP32 mientras tocas Flashear.)*
   - Al terminar, el ESP32 reiniciará automáticamente y encenderá el LED azul de BlueRetro.
4. **Si tu ESP32 ya tiene BlueRetro (original o modificado) — pestaña `BLE (OTA)`:**
   - Conéctalo por Bluetooth desde la app y toca **`Instalar [Consola] por BLE`**. No requiere cables.
5. **Formatear / Borrar ESP32:**
   - En la pestaña **`USB (OTG)`**, usa **`Formatear / Borrar ESP32 (Eliminar BlueRetro)`** para borrar los 4 MB de la memoria flash y dejar la placa completamente en blanco.
   - En la pestaña **`BLE (OTA)`**, usa **`Borrar config y mandos (Fábrica BLE)`** para limpiar solo configuraciones y controles emparejados.

### 2. Encender / Apagar puertos (Bluetooth vs. Control Cableado)
1. Toca **`Conectar`** en la pantalla principal y selecciona tu adaptador BlueRetro.
2. En cada puerto (**Puerto 1 a Puerto 4**):
   - **Interruptor ON (`Bluetooth Activo`):** el ESP32 controla ese puerto con mandos Bluetooth.
   - **Interruptor OFF (`Control Cableado · Hi-Z`):** el ESP32 desactiva sus interrupciones y pone los pines en alta impedancia para que conectes un control original por cable sin interferencias.
3. Usa el selector de cada puerto para cambiar en tiempo real el preajuste rápido (**Xbox**, **Switch** o **PS4**). El estado se guarda en memoria flash (NVS).

### 3. Editar Controles (Botones, Joysticks, Rumble Pak y Gatillos GameCube)
Toca el ícono de ajustes (**`Editar Controles`**) en la barra superior o dentro de cualquier puerto **P1–P4**:
- **Pestaña `Joysticks`:**
  - **Accesorios:** selecciona **Rumble Pak (Vibración)**, **Controller Pak (Memoria)**, **Ambos** o **Ninguno**, además del **Banco de Memoria N64 (1–4)** y **Modo de control**.
  - **Zona Muerta (Deadzone 0.0%–25.5%):** si el joystick de tu mando (ej. Xbox) tiene holgura o se queda pegado arriba/abajo, usa el botón **`Anti-drift 15%`** o ajusta el deslizador.
  - **Sensibilidad (Max %)** e **Invertir eje X / Y**.
- **Pestaña `Gatillos GC` (2 etapas para GameCube, ej. *Super Mario Sunshine*):**
  - **2 etapas en el mismo gatillo (Xbox / PS4):** presión suave en `R2/L2` corre y echa agua; presionar al fondo por encima del **Umbral** (ej. `90%`) activa el **Click digital** para plantarse quieto.
  - **Separado (Switch Pro):** `R1/L1` hace presión media analógica (`55%–75%`) y `R2/L2` hace el Click completo.
- **Pestaña `Botones`:**
  - Remapea cualquier botón del mando a cualquier función de la consola, agrega dobles asignaciones o ajusta **Max %**, **Umbral %** y **Turbo**.
- Pulsa **`Guardar en ESP32`** para persistir los cambios en la memoria del adaptador.

### 4. Actualizaciones de la App
- La app busca nuevas versiones automáticamente en GitHub Releases de este repositorio público (`yinxo16/HiZBlue`).
- Las actualizaciones son **opcionales** por defecto (solo son obligatorias si la versión indica explícitamente `"obligatorio actualizar"`).

---

## Protocolo BLE

- **Servicio GATT:** `56830f56-5180-fab0-314b-2fa176799a00`
- **Port Control (`...9a0d`):** `READ | WRITE | WRITE_WITHOUT_RESP | NOTIFY` (CCCD `0x2902`), trama de 4 bytes `[Cmd (0x01/0x02), Puerto (0..3), Estado (0=Hi-Z, 1=BT), Preajuste (0=Xbox, 1=Switch, 2=PS4)]`.
- **Configuración nativa BlueRetro (`...9a01`–`...9a05`):** compatible con el esquema binario de `blueretro.io`.
- **Comandos de sistema y OTA (`...9a07`, `...9a08`):** versión (`0x02`), nombre (`0x07`), reinicio (`0x38`), fábrica (`0x39`), OTA (`0xA5`/`0x5A`/`0xDE`).

## Compilación (Desarrollo)

```bash
flutter pub get
flutter analyze
flutter test test/blueretro_protocol_test.dart test/blueretro_config_test.dart test/update_service_test.dart test/esp32_usb_flasher_test.dart
flutter build apk --release --target-platform android-arm64
```

---

## Acerca del desarrollo

Esta aplicación y las modificaciones sobre el firmware BlueRetro fueron desarrolladas en estilo **vibecoded con Gemini** (Google). Si encuentras algún error o tienes sugerencias, cualquier reporte o contribución es bienvenido.
