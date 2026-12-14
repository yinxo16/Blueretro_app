# Créditos, Atribuciones y Aviso de Modificaciones (NOTICE)

Este proyecto es una aplicación y compilación **independiente** basada en **BlueRetro**. No está afiliado, patrocinado ni respaldado oficialmente por el creador original de BlueRetro.

---

## 1. BlueRetro (Firmware ESP32)

- **Creador original:** Jacques Gagnon (`darthcloud`)
- **Repositorio original:** https://github.com/darthcloud/BlueRetro
- **Copyright:** `Copyright (c) 2019-2025, Jacques Gagnon`
- **Licencia de software:** Apache License 2.0 (ver texto completo en [LICENSE-BLUERETRO-APACHE-2.0.txt](LICENSE-BLUERETRO-APACHE-2.0.txt))

### Resumen de modificaciones realizadas al firmware BlueRetro (Sección 4(b) de Apache 2.0)

Los archivos binarios (`.bin`) HW1 embebidos en esta aplicación fueron compilados a partir del código fuente de BlueRetro con las siguientes modificaciones:

1. **Control de puertos por BLE (`main/adapter/port_ctrl.c`, `main/adapter/port_ctrl.h`, `main/bluetooth/att_cfg.c`):**
   - Se añadió la característica GATT `56830f56-5180-fab0-314b-2fa176799a0d` (`READ | WRITE | WRITE_WITHOUT_RESP | NOTIFY`, CCCD `0x2902`) con protocolo de 4 bytes para activar/desactivar puertos (P1–P4) y seleccionar preajustes de mapeo (Xbox, Switch, PS4) en tiempo real.
   - Persistencia del estado de los puertos en memoria flash NVS.
2. **Modo de Alta Impedancia por software / Hi-Z (`main/wired/nsi.c`, `main/wired/ps_spi.c`, `main/wired/wired_bare.c`, `main/system/gpio.c`, `main/system/manager.c`):**
   - Al desactivar un puerto, se deshabilitan las interrupciones del periférico (RMT/SPI/GPIO) y se colocan los pines GPIO correspondientes en entrada flotante (Hi-Z), liberando el bus físico para conectar controles originales por cable sin colisiones.
3. **Corrección de UUID en Scan Response BLE (`main/bluetooth/hci.c`):**
   - Se corrigió el orden de bytes del UUID del servicio primario en el paquete de Scan Response para permitir el filtrado de escaneo BLE estándar en Android e iOS.
4. **Ajuste de Zona Muerta para joysticks (`main/adapter/adapter.c`):**
   - Se ajustó la escala de `perc_deadzone` a pasos de `0.1%` (`0.0%` a `25.5%`, predeterminado `13.5%`) para evitar drift/holgura en mandos como Xbox One / Series X|S.
5. **Ubicación en IRAM para Core 1 (`main/linker.lf`):**
   - Se mantuvieron las rutinas de configuración de puertos de `nsi` y `ps_spi` en IRAM (`noflash`) para ejecución segura desde el Core 1 bare-metal.

---

## 2. Librerías de Terceros en la App Android (Flutter)

- **`usb_serial`** — Copyright (c) 2019 Ron Bessems (`altera2015`, https://github.com/altera2015/usbserial). Licencia **BSD 3-Clause** (incluida en `packages/usb_serial/LICENSE`). Adaptado localmente en `packages/usb_serial/` para compatibilidad con Gradle 9.5, AGP 9.1 y Android 14+ (`RECEIVER_NOT_EXPORTED`).
- **`UsbSerial` (Android)** — Felipe Herranz (`felHR85`, https://github.com/felHR85/UsbSerial). Licencia **MIT**.
- **Paquetes Flutter/Dart:** `flutter_blue_plus`, `provider`, `permission_handler`, `shared_preferences`, `package_info_plus`, `url_launcher` (licencias permisivas BSD-3-Clause / MIT).
