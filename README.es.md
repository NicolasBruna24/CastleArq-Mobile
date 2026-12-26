# CastleArq Mobile

> **Experimental / pre-alpha.** [M2 cerrada](docs/reports/M2-CLOSE.md)
> el 26 de diciembre de 2026. La conexión segura con CastleArq Core se
> validó en Android 16 por Wi-Fi con TLS 1.3.

CastleArq Mobile es el cliente Android de CastleArq. En una LAN privada
puedes vincular una workstation, comprobar su disponibilidad y consultar
los permisos de tu teléfono. **El chat sigue en modo demostración local**
incluso con la workstation conectada. Los mensajes se quedan en el teléfono.
No hay inferencia remota ni acceso desde Internet.

El ecosistema prioriza Intel. Mobile no requiere hardware Intel.

## Capturas

Capturas de M1 en el dispositivo físico validado (Xiaomi
23090RA98G, Android 16 / API 36). Todas las respuestas de chat
que se muestran son **demostraciones locales simuladas**, no
salida de un modelo.

<p align="center">
  <img src="docs/screenshots/chat-empty.png" width="220" alt="Chat vacío en modo demostración local, workstation desconectada">
  <img src="docs/screenshots/chat-simulated-reply.png" width="220" alt="Chat con una respuesta simulada etiquetada">
  <img src="docs/screenshots/chat-light.png" width="220" alt="Chat en tema claro">
</p>
<p align="center">
  <img src="docs/screenshots/chat-dark.png" width="220" alt="Chat en tema oscuro">
  <img src="docs/screenshots/workstation.png" width="220" alt="Pantalla Workstation, desconectada, acción de conexión deshabilitada">
  <img src="docs/screenshots/appearance.png" width="220" alt="Pantalla Apariencia con temas Sistema, Claro y Oscuro">
</p>

## Conexión con la workstation

1. En la misma red local, abre **Workstation** desde el banner del chat.
   El propietario debe habilitar Core LAN v1 y generar una invitación de un uso.
2. Toca **Conectar una workstation** y escanea el QR. Compara la IP, el
   puerto y la huella SHA-256 completa con la consola de Core. Cancela
   si algún dato difiere.
3. Compara el código de ocho cifras y la huella en ambas pantallas antes
   de aprobar el alta en la workstation. El dispositivo empieza sin permisos.
4. El propietario concede `status.read` y `capabilities.read` desde Core.
   Toca **Actualizar estado** para comprobar el acceso.

La app se comunica directamente con Core. CastleArq Desktop es un cliente
independiente. **Desvincular** elimina la credencial local. Para revocar
el acceso, el propietario debe retirar el dispositivo en Core.

## Hitos cerrados

- M0 estableció la base del proyecto el 2026-12-22.
- [M1](docs/reports/M1-CLOSE.md) validó el chat local el 2026-12-24.
  El error y reintento del chat tienen cobertura automatizada.
- [M2](docs/reports/M2-04.md) validó el vínculo con Core 0.11.0 en un
  teléfono Android 16, incluida la recuperación tras reinicios, la pérdida
  de Wi-Fi y la revocación.

## Funcionalidades implementadas

- Pantalla de chat como experiencia principal, en modo demostración
  local claramente identificado: respuestas simuladas en español,
  indicador de espera, banner de error con reintento (solo pruebas
  automatizadas, ver arriba).
- Vinculación por QR con Core LAN v1 sobre TLS 1.3, credencial protegida
  con Android Keystore y consultas autenticadas de estado y permisos.
  Toca el banner de workstation para verificar el acceso u olvidar el vínculo local.
- Pantalla secundaria de Workstation y pantalla de Apariencia.
- Temas de apariencia: Sistema / Claro / Oscuro, solo **en memoria**
  (al reiniciar la app vuelve a Sistema).
- Diseño responsive validado a 320×568 y 412×915, incluido escalado
  de texto hasta 2.0 en pruebas automatizadas.
- Las conversaciones se mantienen en memoria. El chat no envía mensajes a Core.

## Fases futuras

M3 sigue pendiente de autorización. Consulta la [hoja de ruta pública](docs/PUBLIC-ROADMAP.md)
y el [plan de fases](docs/roadmap/ROADMAP.md).

## Arquitectura

Flutter feature-first:

```text
lib/
  main.dart                            Punto de entrada
  src/app.dart                         MaterialApp, posee ThemeController
  src/features/chat/                   Dominio, controlador, proveedor simulado, UI
  src/features/home/                   Pantalla Workstation y estado
  src/features/settings/               Controlador de tema y pantalla de apariencia
  src/features/workstation/            Vinculación, conexión y permisos LAN
test/                                  Pruebas de Flutter y JVM local
```

El chat usa `MockInferenceProvider`. El controlador de vinculación gestiona
el acceso a Core de forma independiente. Consulta el [resumen de arquitectura](docs/architecture/OVERVIEW.md).

## Requisitos y compilación

- Android 10 (API 29) o posterior. El QR requiere cámara trasera.
- Flutter `>=3.50.3` (Dart `^3.14.3`), Android SDK con
  `platform-tools`, JDK 17.
- Verificado con Flutter 3.50.3 / Dart 3.14.3.

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

O `scripts/bootstrap.sh` (doctor, pub get, formato, analyze, tests,
APK debug). Detalles completos: `docs/BUILDING.md`.

## Limitaciones conocidas

- Solo se admite una vinculación. El estado refleja la última comprobación
  autenticada. Si Core se detiene sin cambiar la red, usa **Actualizar estado**.
- Android 10 es el mínimo declarado. La validación física se realizó en un
  único teléfono Android 16 (API 36).
- Los temas y las conversaciones se pierden al reiniciar la app.
- Una copia de un token Bearer vigente permite usar sus permisos. Consulta
  la [política de seguridad](SECURITY.md).

## Licencia

Licenciado bajo la Apache License, Version 2.0. Consulta `LICENSE`
para el texto íntegro. Las dependencias de terceros conservan sus
propias licencias (BSD-3-Clause y Apache 2.0); consulta
`docs/reports/PUBLISHING-AUDIT.md` para el inventario.

## Contribuir

Ver `CONTRIBUTING.md`. Informes de seguridad: ver `SECURITY.md`.

Versión en inglés: `README.md`.
