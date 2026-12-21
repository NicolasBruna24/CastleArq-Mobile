# CastleArq Mobile

Cliente móvil de CastleArq, el ecosistema de inteligencia artificial local
con filosofía Intel-first y Linux-first. CastleArq Mobile permitirá acceder
desde el teléfono a la infraestructura personal de IA que reside en la
workstation del usuario (CastleArq Core), sin ejecutar inferencia en el
dispositivo.

## Estado actual

- Fase: **M0 — Foundation & Environment Discovery**, completada
  técnicamente el 2026-12-20 (Flutter 3.50.3, Dart 3.14.3, JDK 17,
  Android SDK 36/37, APK debug generado y validado) y validada
  humanamente en un teléfono Android físico: instalación, ejecución y
  renderizado de la pantalla inicial confirmados por el usuario
  (ver `docs/reports/M0-FOUNDATION.md` §8). Quedan pendientes de
  confirmación el funcionamiento en modo avión y el reinicio de la
  aplicación, por lo que M0 no se da por cerrada al 100% hasta
  confirmarlas. El primer commit local se realizó en M0-CLOSE, sin
  push; no se avanzó a M1.
- La pantalla inicial existe y representa correctamente el estado
  **desconectado**: todavía no existe una workstation vinculada y el botón
  de conexión está deshabilitado como funcionalidad pendiente.
- No hay chat, red, autenticación, inferencia ni persistencia implementadas.
  Ver `docs/reports/M0-FOUNDATION.md` para evidencia y bloqueos.

## Requisitos

- Flutter stable (con Dart) y Android SDK con `platform-tools` (ADB).
- JDK 17 (17.0.21.1 en `$JAVA_HOME`, seleccionado
  en la configuración de Flutter). Verificar con `flutter doctor -v`.
- Android SDK instalado y `ANDROID_HOME` / `ANDROID_SDK_ROOT` definidos.
  Instrucciones verificables en `docs/reports/M0-FOUNDATION.md`.

## Ejecución

Con Flutter disponible:

```sh
scripts/bootstrap.sh   # doctor, pub get, format, analyze, test, build APK
```

O manualmente:

```sh
flutter pub get
flutter run
flutter build apk --debug
```

## Estructura

```text
lib/
  main.dart                    Entrada de la aplicación
  src/app.dart                 MaterialApp, tema claro/oscuro del sistema
  src/features/home/           Pantalla inicial y estado de workstation
test/widget_test.dart          Prueba de widget de la pantalla inicial
android/                       Estructura Android generada con Flutter 3.50.3
                               (Gradle 9.5.0, AGP 9.3.1, Kotlin 2.4.20)
docs/                          Arquitectura, roadmap e informes de fase
```

Arquitectura: `docs/architecture/OVERVIEW.md`. Roadmap: `docs/roadmap/ROADMAP.md`.
