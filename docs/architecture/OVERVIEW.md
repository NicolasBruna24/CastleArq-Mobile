# Arquitectura — CastleArq Mobile (M0 + M1)

> Estado: M0 cerrada el 2026-12-22 y M1 cerrada el 2026-12-24.
> El detalle de la experiencia de chat está en
> `docs/architecture/M1-CHAT-ARCHITECTURE.md`; este documento es el
> resumen de principios y estructura.

## Principios

- Cliente delgado: la inferencia ocurre en la workstation (CastleArq Core).
  El móvil no ejecuta llama.cpp, OpenVINO, Vulkan ni SYCL.
- Independencia de motores de inferencia: la app habla con contratos de
  alto nivel (chat, modelos, streaming), nunca con detalles internos.
- Feature-first y sin abstracciones prematuras: se separa presentación,
  dominio y datos solo cuando una feature lo necesite de verdad.
- Dependencias mínimas: nada se añade hasta que una fase lo requiera.

## Estructura actual (M0 + M1)

```text
lib/
  main.dart                           runApp
  src/app.dart                        MaterialApp; posee el ThemeController
  src/features/chat/
    domain/                           Conversation, Message, InferenceProvider
    application/                      ChatController
    infrastructure/                   MockInferenceProvider (respuestas simuladas)
    presentation/                     ChatScreen y widgets (compositor, banners, etc.)
  src/features/home/
    home_screen.dart                  Pantalla secundaria Workstation
    workstation_status.dart           Estado de conexión y su presentación
  src/features/settings/
    application/                      ThemeController (sistema/claro/oscuro, en memoria)
    presentation/                     AppearanceScreen
test/                                 39 pruebas (unitarias, widget, responsive)
android/                             Generado con `flutter create` (Flutter 3.50.3)
```

## Decisiones adoptadas en M1

- Estado con `ChangeNotifier` (`ChatController`, `ThemeController`).
- El proveedor de inferencia se inyecta; la UI y el dominio no conocen
  al proveedor simulado. Las respuestas son simuladas y deterministas.
- Apariencia sistema/claro/oscuro mantenida solo en memoria.
- La navegación se hace con widgets y `Navigator`; no hay router.
- Sin red, sin persistencia, sin autenticación.

## Decisiones candidatas (no adoptadas)

| Área | Candidata | Cuándo evaluarla |
|---|---|---|
| Gestión de estado | Riverpod | Si `ChangeNotifier` deja de ser suficiente |
| Navegación | GoRouter | Si la navegación lo requiere |
| Persistencia | SQLite / Drift | M4 (historial de conversaciones) |
| Credenciales seguras | Almacenamiento seguro del SO | M6 (pareado de dispositivos) |
| Red | HTTP + SSE (streaming) | M2–M3 |

Estas son candidatas, no dependencias. La única dependencia directa es
`material_ui: ^1.14.0` (resuelta a 1.14.0), añadida en M0 porque en
Flutter 3.50.3 `package:flutter/material.dart` está deprecado en el
SDK y la plantilla oficial usa `material_ui`.

## Estado de conexión

`WorkstationStatus` solo conoce `disconnected`. La pantalla muestra
"Workstation: Desconectado", el mensaje de que no existe workstation
vinculada y un botón deshabilitado de "Conectar una workstation" marcado
como funcionalidad pendiente. No hay servicios de red ni credenciales.

## Futuras fases

El orden y el alcance de cada fase están en `docs/roadmap/ROADMAP.md`
y en la versión pública `docs/PUBLIC-ROADMAP.md`. Ninguna fase
posterior a M1 está implementada.
