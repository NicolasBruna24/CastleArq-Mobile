# Arquitectura — CastleArq Mobile (hasta M2-03)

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

## Estructura actual (hasta M2-03)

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
  src/features/workstation/
    application/                      PairingController y comprobación de permisos
    infrastructure/                   Transporte, contratos y almacenamiento
test/                                 Pruebas Flutter y JVM
android/                              API 29+, canales nativos, TLS, cámara y Keystore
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
| Streaming | Pendiente de contrato | M3 |

La única dependencia Dart directa fuera del SDK es
`material_ui: ^1.14.0` (resuelta a 1.14.0), añadida en M0 porque en
Flutter 3.50.3 `package:flutter/material.dart` está deprecado en el
SDK y la plantilla oficial usa `material_ui`.

## Estado de conexión en M2-03

La pantalla principal conserva un `PairingController` durante la sesión.
El banner de chat y la vista Workstation representan la misma etapa.
La vinculación persistida permite iniciar una comprobación. La app solo
muestra conexión completa tras verificar el estado y las capacidades
con un mismo acceso de Core. Un 403 deja visibles los permisos efectivos.

El canal Android avisa de cambios de red en primer plano. Cada intercambio
verifica TLS e identidad de forma independiente. El dispositivo conserva
una credencial cifrada y guarda el acceso temporal solo en memoria. El
chat sigue usando `MockInferenceProvider` y no consulta esta credencial.

Ver [M2-01](../reports/M2-01.md), [M2-02](../reports/M2-02.md) y
[M2-03](../reports/M2-03.md). La validación física de M2 sigue pendiente.
