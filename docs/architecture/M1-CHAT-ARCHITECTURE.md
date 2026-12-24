# Arquitectura consolidada — M1 Chat Experience

> Estado: **consolidado en M1-ARCH (2026-12-22), no implementado**.
> Baseline: `main` @ `8e2af7d`. Informe: `docs/reports/M1-ARCH.md`.
> Las decisiones de la sección 1 están autorizadas por el humano y
> sustituyen a todas las propuestas pendientes de M1-DESIGN.
> Convención: **[EXISTENTE]** = en M0; **[AUTORIZADO]** = decisión de
> M1-ARCH; **[RESERVADO]** = M2 o posterior, sin contrato ni estado en M1.

## 1. Decisiones autorizadas (M1-ARCH)

1. El chat es la experiencia principal de CastleArq Mobile.
2. La gestión de workstation es una experiencia secundaria.
3. El compositor está habilitado exclusivamente dentro de un modo
   demostración claramente identificado.
4. `ChangeNotifier` es el mecanismo inicial de gestión de estado.
5. Inyección explícita del proveedor de inferencia.
6. Respuestas simuladas deterministas en español.
7. Errores simulados configurables mediante inyección para pruebas, sin
   palabras clave secretas en el compositor.
8. Apariencia sistema / claro / oscuro, mantenida únicamente en memoria.
9. Ninguna dependencia adicional.
10. Identidad visual teal heredada de M0, mantenida provisionalmente.
11. Reutilizar `WorkstationStatus` sin duplicar estados de conexión.

## 2. Estructura definitiva

```text
lib/
  main.dart                                    [EXISTENTE→MODIFICAR] runApp(CastleArqApp())
  src/
    app.dart                                   [EXISTENTE→MODIFICAR] StatefulWidget, posee ThemeController
    features/
      home/
        home_screen.dart                      [EXISTENTE] ahora secundaria (workstation), sin cambios de estado
        workstation_status.dart               [EXISTENTE] SIN CAMBIOS en M1
      chat/
        domain/
          message.dart                        Message, MessageRole, MessageStatus (inmutable, sin Flutter)
          conversation.dart                   Conversation (instantánea inmutable, solo en memoria)
          inference_provider.dart             InferenceProvider + InferenceException
        application/
          chat_controller.dart                ChangeNotifier: estado, send, retry, errores
        infrastructure/
          mock_inference_provider.dart        MockInferenceProvider (rotulado, sin red)
        presentation/
          chat_screen.dart                    Pantalla principal (home); posee y libera ChatController
          widgets/
            message_bubble.dart
            composer.dart                     Posee su TextEditingController
            connection_banner.dart            Recibe WorkstationStatus + aviso de demostración
            error_banner.dart
            typing_indicator.dart
            empty_state.dart
      settings/
        application/
          theme_controller.dart               ChangeNotifier: ThemeMode en memoria
        presentation/
          appearance_screen.dart              Recibe ThemeController por constructor
  test/
    widget_test.dart                           [MODIFICAR] home es ChatScreen; navegación a workstation
    chat_controller_test.dart                 [NUEVO]
    mock_inference_provider_test.dart         [NUEVO]
    chat_screen_test.dart                     [NUEVO]
    appearance_test.dart                      [NUEVO]
```

Sin capa `data/`, sin repositorios, sin rutas declarativas (sin
GoRouter): no hay persistencia ni red en M1. Sin `ThemeController`
global ni singletons: toda dependencia entra por constructor.

## 3. Contratos definitivos

### 3.1 `Message` (domain, inmutable)

| Campo | Tipo | Regla |
|---|---|---|
| `id` | `int` | Secuencial monótono desde 1, asignado **solo** por `ChatController` (contador interno). Sin paquetes de UUID, sin aleatoriedad |
| `role` | `MessageRole` (`user` \| `assistant`) | Inmutable |
| `text` | `String` | No vacío ni solo espacios (validado por el controlador) |
| `sentAt` | `DateTime` | Momento de creación local |
| `status` | `MessageStatus` (`accepted` \| `failed`) | `accepted` = aceptado localmente; `failed` = sin respuesta. No existe `sending` por mensaje: el envío en curso es estado del controlador (`isSending`), no del mensaje |

`Message` es inmutable (`final`, sin setters). Cambiar el estado se hace
con `copyWith({MessageStatus? status})`, sustituyendo el mensaje en la
conversación. No tiene adjuntos, metadatos de modelo ni flag de
«simulado»: la naturaleza simulada se deriva de
`ChatController.isDemonstrationMode` en la presentación.

### 3.2 `Conversation` (domain, inmutable)

Instantánea de la conversación: `final List<Message> messages` (copia
inmodificable, orden cronológico). No tiene `id` ni `createdAt`: en M1
existe exactamente una conversación en memoria, y esos campos serían
estado muerto. El controlador la sustituye por una nueva instantánea en
cada mutación (`copyWithAdded`, `copyWithStatus`), nunca la muta.
Historial, títulos y persistencia son de M4.

### 3.3 `InferenceProvider` (domain)

```text
abstract class InferenceProvider {
  bool get isSimulated;  // Mock: true. Proveedor real futuro: false
  Future<String> generateReply({
    required String prompt,
    required List<Message> history,
  });
}
```

- Solo texto de entrada/salida: sin streaming, sin cancelación, sin
  parámetros de modelo. `history` es la conversación previa al mensaje
  que se envía (sin duplicar ese mensaje).
- Las implementaciones lanzan `InferenceException` (definida en el
  mismo archivo de dominio) ante fallos esperados. El controlador
  traduce cualquier `Exception` a un error de dominio genérico, para que
  la UI nunca dependa de detalles de la implementación.
- `isSimulated` es parte del contrato (no una inferencia por tipo de
  clase): el controlador lo expone como `isDemonstrationMode`.

### 3.4 `MockInferenceProvider` (infrastructure)

```text
MockInferenceProvider({
  Duration delay = const Duration(milliseconds: 500),
  int failuresBeforeSuccess = 0,
})
```

- `isSimulated => true`. No hace red, no lee archivos ni claves, no
  inspecciona el contenido del prompt (sin palabras clave, secretas o
  visibles, en el compositor).
- Respuesta determinista en español: lista fija de 3 textos que empiezan
  por «Respuesta simulada:», elegida por
  `history.where((m) => m.role == assistant).length % 3`. Misma
  historia ⇒ misma respuesta; el prompt no influye por diseño.
- Las primeras `failuresBeforeSuccess` llamadas lanzan
  `InferenceException` y las restantes responden tras `delay`. Así los
  errores se reproducen por inyección en pruebas (incluido reintento
  exitoso tras un fallo) sin tocar la UI ni el compositor.
- Sustituible: `ChatController` solo conoce `InferenceProvider`; en M2
  se inyecta un proveedor de conectividad local sin tocar dominio ni
  presentación.

### 3.5 `ChatController` (application, `ChangeNotifier`)

**Propiedad y ciclo de vida.** Lo crea y lo libera ( `dispose()` ) el
estado de `ChatScreen`. Recibe el proveedor por constructor (obligatorio
y explícito). Nunca se instancia globalmente.

**Estado observable.** `Conversation conversation` (instantánea),
`bool isSending`, `String? errorMessage` (mensaje genérico en español
para la UI, nunca la excepción), `bool get isDemonstrationMode`
(reenvía `provider.isSimulated`).

**Operaciones.**

- `Future<void> send(String rawText)`: recorta espacios; si el texto
  queda vacío o `isSending` es `true`, no-op sin notificar. Añade el
  mensaje del usuario (`accepted`), pone `isSending = true` y limpia
  `errorMessage`; invoca al proveedor con el texto recortado y el
  historial previo; ante éxito añade el mensaje del asistente y
  `isSending = false`; ante excepción marca el mensaje del usuario
  como `failed`, pone `errorMessage` genérico y `isSending = false`.
- `Future<void> retry()`: no-op si `isSending`, si no hay
  `errorMessage` o si el último mensaje del usuario no está `failed`.
  Reenvía el texto del mensaje fallido **sin duplicarlo** (mismo `id`),
  con el historial anterior a él. En éxito lo marca `accepted` y añade
  la respuesta; en fallo mantiene `failed` y el error.
- `dispose()`: marca `_disposed`; tras cualquier `await`, si está
  dispuesto, descarta la respuesta y no muta ni notifica (respuestas
  tardías tras salir de la pantalla). Tras `dispose()` no se llaman
  `send`/`retry` (la pantalla que lo posee ya no existe).

**Envíos concurrentes.** Prohibidos por diseño: `send` y `retry` son
de un solo vuelo (*single-flight*) mediante la guarda `isSending`. No
hay cola ni cancelación en M1 (cancelación: M3, reservada).

**Transiciones válidas.**

```text
idle --send(texto válido)--> sending --éxito--> idle (respuesta añadida)
idle --send(texto vacío/espacios)--> idle (no-op)
idle --send(mientras sending)--> sin cambio (no-op)
sending --excepción--> idle + errorMessage + mensaje failed
idle+error --retry()--> sending --éxito--> idle (mismo id, accepted)
idle+error --retry()--> sending --excepción--> idle + errorMessage
```

### 3.6 `WorkstationStatus` (EXISTENTE, sin cambios)

Única fuente de verdad de conexión. En M1 solo `disconnected` es
alcanzable; `connecting` / `connected` / `error` quedan **[RESERVADO]**
para M2 y no se añaden al enum. Ni `ChatController` ni
`ChatScreen` crean estados propios de conexión: `ChatScreen` recibe
`status` por constructor (por defecto `disconnected`, como `HomeScreen`)
y `ConnectionBanner` reutiliza su extensión de presentación
(etiqueta, mensaje, color gris) más el aviso de demostración. No se
introduce un controlador de workstation: no hay estado que cambie.

### 3.7 `ThemeController` (application de `settings`, justificado)

Justificación: `CastleArqApp` debe reaccionar a cambios de tema y
`AppearanceScreen` debe modificarlos; un `ChangeNotifier` con un solo
campo es el mecanismo autorizado (decisión 4) y evita un `setState`
transversal ni un paquete de estado. Mínimo viable:

- Campo `_themeMode`, inicial `ThemeMode.system` (como en M0).
- `void setThemeMode(ThemeMode)` con guarda de igualdad (sin notificar
  si no cambia).
- Poseído por el `State` de `CastleArqApp` y liberado en su `dispose()`.
  `AppearanceScreen` lo recibe por constructor y solo llama a
  `setThemeMode`. Sin carga ni persistencia: al reiniciar, vuelve a
  `system` (decisión 8, comunicado en la UI).

## 4. Transparencia del modo demostración

1. **Sin red ni modelos:** el único proveedor de M1 es
   `MockInferenceProvider`, que solo usa `Future.delayed`. Ningún
   archivo de M1 importa paquetes de red ni ejecuta inferencia.
2. **Workstation desconectada:** `WorkstationStatus.disconnected`
   siempre; el banner lo muestra en chat y en la pantalla secundaria.
3. **Identificación visible:** (a) banner permanente «Modo
   demostración local — Respuestas simuladas, sin modelo ni
   conexión»; (b) cabecera «Respuesta simulada» en cada burbuja del
   asistente; (c) indicador de espera «Generando respuesta simulada…».
   Ningún texto menciona un modelo, un motor ni CastleArq Core como
   disponibles.
4. **Compositor condicionado:** habilitado solo si
   `isDemonstrationMode && !isSending && texto con contenido`. En M1 la
   primera condición es siempre `true`; el diseño deja que M2 desactive
   el compositor cuando el proveedor real no esté conectado, sin tocar
   la presentación.
5. **Sin persistencia:** conversación y tema viven solo en memoria.
6. **Errores reproducibles por inyección:** `failuresBeforeSuccess`
   (véase §3.4), nunca por palabras clave en el compositor.

## 5. Navegación y cableado definitivo

- `main.dart`: `runApp(CastleArqApp())` (sin `const`: el `State` crea
  el `ThemeController`).
- `CastleArqApp` (`StatefulWidget`): posee `ThemeController`; construye
  `MaterialApp` con `theme`/`darkTheme` desde la semilla `Colors.teal`
  de M0 (decisión 10) y `themeMode: themeController.themeMode` dentro
  de un `ListenableBuilder`. `home: ChatScreen(...)` — el chat es la
  experiencia principal (decisión 1).
- `ChatScreen` (`StatefulWidget`): AppBar «Chat» con acción de
  workstation (→ `push` de `HomeScreen`, experiencia secundaria,
  decisión 2) y acción de ajustes (→ `push` de
  `AppearanceScreen(themeController)`). Volver restaura el chat sin
  perder la conversación (la pantalla sigue en la pila). Crea su
  `ChatController` en `initState` con el proveedor inyectado por
  constructor (`provider ?? MockInferenceProvider()`) y lo libera en
  `dispose()`. `Composer` posee su propio `TextEditingController`
  (liberado en su `dispose()`).
- `HomeScreen` conserva su estado, su botón de conexión deshabilitado y
  su parámetro `status`; en M1 no gana navegación saliente.

## 6. Compatibilidad futura (sin implementar)

| Fase | Cambia | Queda intacto |
|---|---|---|
| M2 | Proveedor HTTP que implementa `InferenceProvider` (`isSimulated => false`); `WorkstationStatus` gana valores alcanzables; compositor condicionado a conexión | Dominio, `ChatController` (inyección), burbujas, temas |
| M3 | `InferenceProvider` gana variante de stream y cancelación; controlador expone parciales | `Message`, presentación |
| M4 | `Conversation` gana `id`/título y repositorio; historial | Flujo de envío y temas |
| M5–M12 | Proveedor real, credenciales, transporte, adjuntos, trazas, memoria… | Contratos de alto nivel |

Ninguna fase futura requiere reescribir `Message` ni la presentación;
los cambios se concentran en infraestructura y contratos de inferencia.

## 7. Excluido de M1 (sin contrato, sin estado)

Streaming y cancelación, persistencia de conversaciones o
preferencias, conectividad, autenticación/pareado, acceso remoto,
multimodalidad, gestión de energía, agentes/herramientas, generación
multimedia y memoria personal. Tampoco: selector de modelo, «nueva
conversación» (ausente, no deshabilitada), acciones por mensaje,
indicadores de error de red ni valores de `WorkstationStatus` no
alcanzables.
