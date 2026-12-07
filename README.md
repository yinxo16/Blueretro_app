# BlueRetro Controller (Flutter — Android & iOS)

Aplicación multiplataforma para gestionar en tiempo real el adaptador **BlueRetro** modificado con control de puertos por BLE (Hi-Z / Bluetooth) y preajustes de mapeo.

## Protocolo BLE Compatible

- **Servicio GATT:** `56830f56-5180-fab0-314b-2fa176799a00`
- **Característica Port Control:** `56830f56-5180-fab0-314b-2fa176799a0d` (`READ | WRITE | WRITE_WITHOUT_RESP | NOTIFY`, CCCD `0x2902`)
- **Característica Comandos de Sistema:** `56830f56-5180-fab0-314b-2fa176799a07` (versión de FW `0x02`, nombre `0x07`, reinicio ESP32 `0x38`)
- **Trama de 4 bytes:** `[Cmd (0x01/0x02), Puerto (0..3), Estado (0=Cable Hi-Z, 1=BT), Preajuste (0=Xbox, 1=Switch, 2=PS4)]`

## Ejecución en PC / macOS

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

> En iOS, abre `ios/Runner.xcworkspace` en Xcode tras ejecutar `flutter pub get` y `pod install` en `ios/` para asignar tu equipo de firma.
