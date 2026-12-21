# Arquitectura — CastleArq Mobile (M0)

## Principios

- Cliente delgado: la inferencia ocurre en la workstation (CastleArq Core).
  El móvil no ejecuta llama.cpp, OpenVINO, Vulkan ni SYCL.
- Independencia de motores de inferencia: la app habla con contratos de
  alto nivel (chat, modelos, streaming), nunca con detalles internos.
- Feature-first y sin abstracciones prematuras: se separa presentación,
  dominio y datos solo cuando una feature lo necesite de verdad.
- Dependencias mínimas: nada se añade hasta que una fase lo requiera.

## Estructura actual (M0)

```text
lib/
  main.dart                           runApp
  src/app.dart                        MaterialApp: tema claro/oscuro del sistema
  src/features/home/
    home_screen.dart                  Pantalla inicial (estado desconectado)
    workstation_status.dart           Estado de conexión y su presentación
test/widget_test.dart
android/                             Generado con `flutter create` (Flutter 3.50.3)
```

## Decisiones candidatas (no adoptadas en M0)

| Área | Candidata | Cuándo evaluarla |
|---|---|---|
| Gestión de estado | Riverpod | M1, con la primera feature con estado real |
| Navegación | GoRouter | Cuando exista más de una ruta |
| Persistencia | SQLite / Drift | M4 (historial de conversaciones) |
| Credenciales seguras | Almacenamiento seguro del SO | M6 (pareado de dispositivos) |
| Red | HTTP + SSE (streaming) | M2–M3 |

Estas son candidatas, no dependencias. En M0 la app usa solo Flutter SDK:
`MaterialApp` con `ThemeMode.system` y una pantalla `StatelessWidget`.
Excepción verificada en Flutter 3.50.3: `package:flutter/material.dart`
está deprecado en el SDK y la plantilla oficial usa
`material_ui: ^1.1.0` (resuelto a 1.14.0). Solo esa dependencia se añadió,
por compatibilidad con la versión instalada, sin cambiar el comportamiento
de la pantalla inicial.

## Estado de conexión

`WorkstationStatus` solo conoce `disconnected` en M0. La pantalla muestra
"Workstation: Desconectado", el mensaje de que no existe workstation
vinculada y un botón deshabilitado de "Conectar una workstation" marcado
como funcionalidad pendiente. No hay servicios de red ni credenciales.

## Futuras fases

El orden y el alcance de cada fase están en `docs/roadmap/ROADMAP.md`.
Ninguna fase posterior a M0 está implementada.
