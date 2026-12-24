[Español](README.md) | **English**

# BlueRetro Control (Android App + Modified HW1 Firmware)

A **Flutter (Android)** app to control, edit, and flash **BlueRetro HW1 (ESP32)** adapters directly from your phone — no PC required.

> **Credits & License:** This project is based on **BlueRetro**, created by **Jacques Gagnon (`darthcloud`)** (https://github.com/darthcloud/BlueRetro), distributed under the **Apache License 2.0**. This is an independent project and is not officially affiliated with the original author. See [NOTICE.md](NOTICE.md) and [LICENSE-BLUERETRO-APACHE-2.0.txt](LICENSE-BLUERETRO-APACHE-2.0.txt) for full attributions and a list of modifications.

---

## Compatible Consoles

This app is designed for **BlueRetro HW1 (standard 4 MB ESP32)** adapters. It bundles all **22 precompiled HW1 firmwares** ready to flash directly from the app — all including the 4 simultaneous BLE controllers fix, Xbox deadzone fix, per-port BLE control (`...9a0d`), and NVS persistence:

| Embedded Firmware | Supported Consoles | Hi-Z Mode (plug original wired controller without unplugging ESP32) | Special Features |
| :--- | :--- | :---: | :--- |
| **Universal (`Universal`)** | Auto-detection for BlueRetro HW1 compatible consoles | Yes on N64, GameCube, PS1, and PS2 | All BlueRetro HW1 features |
| **Nintendo 64 (`N64`)** | Nintendo 64 (up to 4 ports) | Yes (software Hi-Z in `nsi`) | Rumble Pak, Controller Pak (4 banks), C-buttons |
| **GameCube (`GameCube`)** | Nintendo GameCube (up to 4 ports) | Yes (software Hi-Z in `nsi`) | Rumble, 2-stage L/R triggers (e.g. *Super Mario Sunshine*), GamePad Alt mode |
| **PlayStation 1 / 2 (`PS1 / PS2`)** | PlayStation 1 (PSX) & PlayStation 2 | Yes (software Hi-Z in `ps_spi`) | DualShock rumble, full remapping |
| **Other 18 HW1 Consoles** | NES, SNES, Genesis/Mega Drive, Saturn, Dreamcast, PC Engine/TG-16, 3DO, Jaguar, CD-i, PC-FX, Virtual Boy, Wii Extension, GBAHD, JVS Arcade, Parallel 1P/2P (5V & 3.3V) | Dreamcast / Wii Ext via `port_cfg` | Dedicated firmware without auto-detection |

### Compatible Bluetooth Controllers (via BlueRetro)
Xbox One / Series X|S (BLE — **up to 4 Xbox BLE controllers simultaneously without disconnections**), PlayStation 3 / 4 / 5, Nintendo Switch Pro / Joy-Con, Wii / Wii U Pro, and generic Bluetooth HID controllers.

---

## Usage Instructions

### 1. Flashing the ESP32 from the App (first-time setup or switching consoles)
1. Download and install the latest APK from [GitHub Releases](https://github.com/yinxo16/Blueretro_app/releases).
2. Open **BlueRetro Control** and tap the **chip icon (`Flashear ESP32`)** in the top bar.
3. Choose any of the **22 HW1 firmwares** available (quick chips for **Universal**, **N64**, **GameCube**, and **PS1 / PS2**, plus a dropdown menu for all 22 consoles).
4. **If your ESP32 is brand new or blank (`USB (OTG)` tab):**
   - Connect the ESP32 to your phone using a **USB OTG data cable/adapter** (CH340, CP2102, or FTDI chips) and grant USB permission.
   - Tap **`Flashear [Console] por USB`**. *(If your board does not auto-enter bootloader mode, hold down the **BOOT** button on the ESP32 while tapping Flash.)*
   - Once finished, the ESP32 will reboot automatically and turn on the BlueRetro blue LED.
5. **If your ESP32 already runs BlueRetro (stock or modified) — `BLE (OTA)` tab:**
   - Connect to it over Bluetooth from the app and tap **`Instalar [Console] por BLE`**. No cables needed.
6. **Format / Erase ESP32:**
   - Under **`USB (OTG)`**, use **`Formatear / Borrar ESP32 (Eliminar BlueRetro)`** to wipe the full 4 MB flash memory and leave the board completely blank.
   - Under **`BLE (OTA)`**, use **`Borrar config y mandos (Fábrica BLE)`** to reset only saved settings and paired controllers.

### 2. Toggling Ports ON / OFF (Bluetooth vs. Wired Controller)
1. Tap **`Conectar`** on the home screen and select your BlueRetro adapter.
2. For each port (**Port 1 to Port 4**):
   - **Switch ON (`Bluetooth Activo`):** the ESP32 drives that port with Bluetooth controllers.
   - **Switch OFF (`Control Cableado · Hi-Z`):** the ESP32 disables its interrupts and sets the GPIO pins to floating high-impedance (Hi-Z), freeing the bus so you can plug in an original wired controller with zero signal collision.
3. Use each port's preset selector to switch between **Xbox**, **Switch**, and **PS4** layouts in real time. All port states and presets are persisted in flash (NVS).

### 3. Editing Controllers (Buttons, Joysticks, Rumble Pak & GameCube Triggers)
Tap the settings icon (**`Editar Controles`**) in the top bar or inside any port card (**P1–P4**):
- **`Joysticks` tab:**
  - **Accessories:** select **Rumble Pak (Vibration)**, **Controller Pak (Memory)**, **Both**, or **None**, plus **N64 Memory Bank (1–4)** and **Controller Mode**.
  - **Deadzone (`0.0%–25.5%`):** if your joystick (e.g. Xbox controller) drifts or sticks up/down, tap **`Anti-drift 15%`** or fine-tune with the slider.
  - **Sensitivity (`Max %`)** and **Invert X / Y axis**.
- **`Gatillos GC` tab (2-stage GameCube triggers, e.g. *Super Mario Sunshine*):**
  - **2 stages on the same trigger (Xbox / PS4):** light press on `R2/L2` lets you run and spray water; pressing all the way past the **Threshold** (e.g. `90%`) triggers the **digital Click** to stand still while spraying.
  - **Split triggers (Switch Pro):** `R1/L1` sends half-press analog (`55%–75%`) and `R2/L2` triggers the full Click.
- **`Botones` tab:**
  - Remap any controller button to any console function, add dual bindings, or tweak **Max %**, **Threshold %**, and **Turbo**.
- Tap **`Guardar en ESP32`** to persist changes to the adapter.

### 4. App Updates
- The app automatically checks for updates via GitHub Releases on this public repository (`yinxo16/Blueretro_app`).
- Updates are **optional** by default (they are only marked mandatory if a release explicitly includes `"obligatorio actualizar"`).

---

## BLE Protocol

- **GATT Service:** `56830f56-5180-fab0-314b-2fa176799a00`
- **Port Control (`...9a0d`):** `READ | WRITE | WRITE_WITHOUT_RESP | NOTIFY` (CCCD `0x2902`), 4-byte frame `[Cmd (0x01=GetStatus / 0x02=SetPort), Port (0..3), State (0=Hi-Z, 1=BT), Preset (0=Xbox, 1=Switch, 2=PS4)]`.
- **Native BlueRetro Config (`...9a01`–`...9a05`):** compatible with the binary format used by `blueretro.io`.
- **System & OTA Commands (`...9a07`, `...9a08`):** firmware version (`0x02`), firmware name (`0x07`), reset (`0x38`), factory reset (`0x39`), OTA (`0xA5`/`0x5A`/`0xDE`).

## Building from Source

```bash
flutter pub get
flutter analyze
flutter test test/blueretro_protocol_test.dart test/blueretro_config_test.dart test/update_service_test.dart test/esp32_usb_flasher_test.dart
flutter build apk --release --target-platform android-arm64
```

*(In GitHub Actions, `.github/workflows/build.yml` automatically compiles all 22 modified BlueRetro HW1 firmwares from `firmware/blueretro_hw1.patch` + `firmware/port_ctrl.{c,h}` and bundles them into `assets/firmware/` before building the release APK.)*

---

## Disclaimer & Development Note

Full transparency: this application and the modifications to the BlueRetro firmware were **vibecoded with AI (Gemini by Google)**. Constructive criticism, bug reports, suggestions, and pull requests are always welcome!
