# Plan definitivo de implementación — M1 Chat Experience

> Estado: **plan definitivo consolidado en M1-ARCH (2026-12-22), no
> autorizado a ejecutar**. Baseline: `main` @ `8e2af7d`.
> Contratos: `docs/architecture/M1-CHAT-ARCHITECTURE.md`.
> Solo podrá ejecutarse tras autorización explícita humana, como fase
> separada (M1-IMPL). No modifica el roadmap ni el código.

## 1. Archivos exactos a crear

| Archivo | Responsabilidad única |
|---|---|
| `lib/src/features/chat/domain/message.dart` | `Message` (inmutable), `MessageRole`, `MessageStatus` (`accepted`/`failed`), `copyWith` de estado |
| `lib/src/features/chat/domain/conversation.dart` | `Conversation` inmutable: lista ordenada e inmodificable de `Message` |
| `lib/src/features/chat/domain/inference_provider.dart` | Contrato `InferenceProvider` (`isSimulated`, `generateReply`) e `InferenceException` |
| `lib/src/features/chat/application/chat_controller.dart` | `ChangeNotifier`: estado, `send`, `retry`, guarda single-flight, `_disposed`, ids secuenciales |
| `lib/src/features/chat/infrastructure/mock_inference_provider.dart` | `MockInferenceProvider`: respuestas deterministas en español, `delay`, `failuresBeforeSuccess`, sin red |
| `lib/src/features/chat/presentation/chat_screen.dart` | Pantalla principal (`home`): AppBar, banner, lista, espera, error; crea/libera `ChatController` y el `ScrollController` |
| `lib/src/features/chat/presentation/widgets/message_bubble.dart` | Burbuja usuario/asistente; cabecera «Respuesta simulada» según `isSimulated` |
| `lib/src/features/chat/presentation/widgets/composer.dart` | `TextField` + botón de envío; posee y libera su `TextEditingController`; envía solo si hay contenido y no hay envío en curso |
| `lib/src/features/chat/presentation/widgets/connection_banner.dart` | Banner de desconexión (reutiliza `WorkstationStatus`) + aviso «Modo demostración local» |
| `lib/src/features/chat/presentation/widgets/error_banner.dart` | Error genérico + botón «Reintentar» (`onRetry`) |
| `lib/src/features/chat/presentation/widgets/typing_indicator.dart` | «Generando respuesta simulada…» con `Semantics` |
| `lib/src/features/chat/presentation/widgets/empty_state.dart` | Estado vacío: «Aún no hay conversaciones» |
| `lib/src/features/settings/application/theme_controller.dart` | `ChangeNotifier`: `ThemeMode` en memoria, inicial `system` |
| `lib/src/features/settings/presentation/appearance_screen.dart` | Selector Sistema/Claro/Oscuro; recibe `ThemeController` por constructor |
| `test/chat_controller_test.dart` | Lógica del controlador con proveedores falsos controlables |
| `test/mock_inference_provider_test.dart` | Determinismo, rotación por historia, fallos inyectados |
| `test/chat_screen_test.dart` | Widget: vacío, envío, espera, error/reintento, banner, navegación |
| `test/appearance_test.dart` | Widget: selector de tema y aplicación en `MaterialApp` |

## 2. Archivos existentes a modificar

| Archivo | Cambio exacto | Sin tocar |
|---|---|---|
| `lib/main.dart` | `runApp(CastleArqApp())` sin `const` | — |
| `lib/src/app.dart` | `StatefulWidget` que posee y libera `ThemeController`; `ListenableBuilder`; `home: ChatScreen(...)`; temas teal de M0 intactos | Semilla, `theme`/`darkTheme` |
| `test/widget_test.dart` | Home ya es `ChatScreen` (no `HomeScreen`): se reescribe para verificar chat inicial + banner + modo demostración, y la navegación a la pantalla de workstation | Expectativas de desconexión del estado |
| `lib/src/features/home/home_screen.dart` | Ninguno previsto (se vuelve secundaria por navegación) | Estado, botón deshabilitado, `status` |
| `lib/src/features/home/workstation_status.dart` | Ninguno | Enum y presentación |
| `pubspec.yaml`, `pubspec.lock`, `android/`, roadmap | Ninguno | — |

## 3. Orden de implementación (verificable por paso)

1. Dominio: `message.dart`, `conversation.dart`, `inference_provider.dart`.
2. `MockInferenceProvider` + `test/mock_inference_provider_test.dart`.
3. `ChatController` + `test/chat_controller_test.dart` (con proveedor
   falso con `Completer` para espera, concurrencia y respuestas tardías).
4. Widgets de chat + `ChatScreen` + `test/chat_screen_test.dart`.
5. `ThemeController` + `AppearanceScreen` + cableado en `app.dart` y
   `main.dart` + `test/appearance_test.dart`.
6. Actualización de `test/widget_test.dart` (nuevo home y navegación).
7. Verificación completa: `dart format --set-exit-if-changed lib test`,
   `flutter analyze`, `flutter test`, `flutter build apk --debug` y
   validación humana en teléfono físico (incluido modo avión).

Tras cada paso: `flutter analyze` y `flutter test` en verde antes de
continuar; un paso que no compila o no pasa tests se detiene.

## 4. Dependencias

**Ninguna nueva** (decisión 9). Solo SDK de Flutter y `material_ui`
ya presentes. Si surge una necesidad real, se detiene la fase, se
justifica y se pide autorización: no se añade en silencio.

## 5. Estrategia de pruebas (por tipo)

### Unitarias (`chat_controller_test.dart`, `mock_inference_provider_test.dart`)

- Estado inicial: conversación vacía, `isSending == false`,
  `errorMessage == null`, `isDemonstrationMode == true` con el mock.
- Mensajes vacíos y solo espacios: `send` no-op (sin mensaje, sin
  llamada al proveedor, sin notificación).
- Envío válido: mensaje del usuario `accepted` y respuesta del
  asistente; orden cronológico (usuario antes que asistente).
- Respuesta simulada: determinista (misma historia ⇒ mismo texto),
  rotación por número de respuestas previas, en español y rotulada.
- Estado de espera: `isSending == true` durante el `await` y `false`
  al concluir (proveedor falso con `Completer`).
- Prevención de envíos simultáneos: segundo `send` durante el primero
  no añade mensaje ni invoca al proveedor otra vez.
- Error y reintento: con `failuresBeforeSuccess: 1`, el primer envío
  marca el mensaje `failed` y pone `errorMessage`; `retry()` no duplica
  el mensaje (mismo `id`) y obtiene la respuesta.
- Respuestas tardías: `dispose()` durante el `await` ⇒ la respuesta se
  descarta sin mutar estado ni notificar.
- Liberación del controlador: `dispose()` no lanza; `ThemeController`
  y los `TextEditingController`/`ScrollController` se liberan en sus
  `dispose()` (verificado por construcción y por tests de widget sin
  fugas detectables).

### Widgets (`chat_screen_test.dart`, `appearance_test.dart`, `widget_test.dart`)

- Estado vacío visible; banner de desconexión
  («Workstation: Desconectado») y aviso de «Modo demostración local».
- Envío válido muestra el mensaje del usuario y luego la respuesta con
  cabecera «Respuesta simulada»; indicador de espera visible durante
  la llamada; botón de envío deshabilitado con texto vacío o solo
  espacios.
- Error muestra el banner con «Reintentar» y conserva los mensajes;
  reintentar resuelve y no duplica.
- Cambio de tema: seleccionar Claro/Oscuro/Sistema cambia el
  `ThemeMode` aplicado (verificable vía `ThemeController` y el tema
  efectivo); la pantalla de apariencia avisa de que no se guarda.
- Navegación: desde el chat se llega a la pantalla de workstation
  (botón de conexión sigue deshabilitado) y a Apariencia, y volver
  restaura la conversación.
- Ausencia de desbordamientos: widget tests a tamaños representativos
  (p. ej. 320×568 y 412×915, con escalado de texto 2.0 en un caso) sin
  `RenderFlex` overflow; `flutter test` en verde.

### Validaciones humanas (no automatizables)

Instalación en teléfono físico, teclado virtual (compositor visible,
scroll al final), modo avión (el chat simulado funciona sin red),
reinicio de la app (tema vuelve a Sistema, conversación en blanco) y
lectura de pantalla del indicador de espera y del error.

## 6. Criterios de aceptación verificables

1. `flutter analyze` sin issues; `flutter test` en verde (incluido el
   test de M0 actualizado a la nueva pantalla principal).
2. Todos los casos de §5 automatizables presentes y en verde.
3. `grep` de control en `lib/`: sin imports de red (`dart:io`, `http`),
   sin persistencia (`shared_preferences`, archivos), sin nombres de
   modelos ni palabras clave en el compositor.
4. Banner de desconexión y botón de conexión deshabilitado intactos;
   `WorkstationStatus` sin cambios; sin selector de modelo ni control
   decorativo deshabilitado.
5. Temas claro/oscuro/sistema aplicables, solo en memoria.
6. Sin dependencias nuevas, sin cambios en `android/` ni en el roadmap.
7. Validación en teléfono físico registrada con evidencia real.

## 7. Riesgos pendientes y recuperación ante errores

| Riesgo | Mitigación / recuperación |
|---|---|
| El mock se confunde con un modelo real | Rotulado en nombre, docs, tests y UI (banner, cabecera, indicador); `isSimulated` en el contrato |
| Respuesta tardía tras salir de la pantalla | Guarda `_disposed` en el controlador; la respuesta se descarta (prueba unitaria §5) |
| Doble envío por doble toque | Guarda single-flight `isSending` en `send`/`retry` + botón deshabilitado |
| Error del proveedor sin mensaje útil para la UI | Traducción a `errorMessage` genérico en español; el mensaje del usuario queda `failed` y reintentable |
| Error en la pantalla de apariencia | `setThemeMode` con guarda de igualdad; sin persistencia no hay estado corrupto que recuperar |
| Teclado virtual / desbordamientos | `SafeArea`, `resizeToAvoidBottomInset`, tests a 320×568 y 412×915 con escalado 2.0 |
| Regresión de M0 | `HomeScreen` y `WorkstationStatus` intactos; `widget_test.dart` actualizado solo en el home esperado |
| Una dependencia «conveniente» se cuela | Plan §4: detener la fase y pedir autorización |

Recuperación general: ante cualquier fallo de `analyze`/`test`, se
revierte el último paso (cambios pequeños y verificables) y se corrige
antes de avanzar; ante un fallo en dispositivo, se registra la
evidencia real y no se declara completada la funcionalidad sin ella.
