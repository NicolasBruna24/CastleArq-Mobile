# CastleArq Mobile

> **Experimental / pre-alpha.** M0 y M1 están cerradas. La conectividad
> local está en desarrollo hasta [M2-03](docs/reports/M2-03.md).

CastleArq Mobile es el cliente móvil del ecosistema CastleArq. Su
objetivo es permitir que el usuario acceda desde el teléfono a la
infraestructura personal de IA que reside en su workstation, sin
ejecutar inferencia en el dispositivo.

El ecosistema es Intel-first, pero esta aplicación **no** requiere
hardware Intel y **no** ejecuta actualmente inferencias reales. El chat
simula las respuestas localmente. El uso de red se limita a vincular y
comprobar una workstation en la LAN privada.

**Estado:** experimental / pre-alpha. El repositorio se está
preparando para su primera publicación como proyecto experimental de
código abierto. Hasta que el repositorio se cree, no se incluyen
enlaces públicos a él.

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

## Relación con el resto de CastleArq

- **CastleArq Core**: el servicio del lado de la workstation donde la
  inferencia se ejecutará en fases futuras. Aún no conectado.
- **CastleArq Desktop**: el cliente de escritorio del ecosistema.
  Este repositorio es independiente de él.
- **CastleArq Mobile** (este repositorio): el cliente Android. En M1
  solo simula la experiencia de chat localmente.

## Estado actual (M0 + M1 cerradas)

- **M0 — Foundation & Environment Discovery**: cerrada el 2026-12-22.
- **M1 — Chat Experience**: cerrada el 2026-12-24. Validada en un
  teléfono Android físico (Xiaomi 23090RA98G, Android 16 / API 36).
  Una excepción documentada: la prueba física de error y reintento
  no era ejecutable con la compilación actual (el proveedor simulado
  no falla por defecto), por lo que ese comportamiento está cubierto
  solo por pruebas automatizadas. Ver `docs/reports/M1-CLOSE.md`.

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

## Funcionalidades planificadas (no implementadas)

Las fases futuras son provisionales y requieren autorización expresa
antes de iniciarse. Ver `docs/PUBLIC-ROADMAP.md` y
`docs/roadmap/ROADMAP.md`:

- M2-04 — Validación física de la conectividad local
- M3 — Streaming y cancelación
- M4 — Persistencia de conversaciones
- M5 — Integración con CastleArq Core
- M6 — Autenticación y pareado de dispositivos
- M7 — Acceso remoto seguro
- M8 — Entrada multimodal
- M9 — Gestión de energía de la workstation
- M10 — Agentes y herramientas
- M11 — Generación multimedia
- M12 — Memoria personal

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

Cliente delgado: la inferencia pertenece a la workstation, nunca al
teléfono. El estado del chat vive en memoria. El proveedor de inferencia se
inyecta, de modo que un proveedor real futuro podrá sustituir al
simulado sin tocar el dominio ni la presentación. Detalles:
`docs/architecture/OVERVIEW.md` y
`docs/architecture/M1-CHAT-ARCHITECTURE.md`.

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

- Solo demostración: las respuestas son textos simulados fijos, no
  salida de un modelo.
- Una vinculación local a la vez. Está pendiente validar físicamente el APK de M2.
- Los temas no se guardan entre reinicios.
- Solo Android está presente en este repositorio; no se afirma
  compatibilidad con otras plataformas.
- La compatibilidad solo se validó físicamente en un dispositivo
  (Android 16 / API 36); no se afirma compatibilidad más amplia.
- Las capturas de este repositorio son capturas reales de un
  dispositivo validado; solo muestran el modo de demostración
  local.

## Licencia

Licenciado bajo la Apache License, Version 2.0. Consulta `LICENSE`
para el texto íntegro. Las dependencias de terceros conservan sus
propias licencias (BSD-3-Clause y Apache 2.0); consulta
`docs/reports/PUBLISHING-AUDIT.md` para el inventario.

## Contribuir

Ver `CONTRIBUTING.md`. Informes de seguridad: ver `SECURITY.md`.

Versión en inglés: `README.md`.
