# Informe M1-ARCH — Chat Experience: Architecture Consolidation

Fecha: 2026-12-22. Rama: `main`. HEAD: `8e2af7d`.
Tipo de intervención: **exclusivamente documental**. No se modificó
`lib/` ni `test/`, no se tocaron `pubspec.yaml`/`pubspec.lock`,
`android/` ni el roadmap oficial, no se añadió dependencia, no se
implementó conectividad ni inferencia, no se usó `sudo` y no se hizo
commit ni push. **No se avanzó a M1-IMPL.**

## 1. Auditoría de diseño (Tarea 1)

Se revisaron íntegramente los cuatro documentos de M1-DESIGN y el
código existente (`main.dart`, `app.dart`, `home_screen.dart`,
`workstation_status.dart`, `test/widget_test.dart`, `pubspec.yaml`,
`docs/architecture/OVERVIEW.md`). Contradicciones y ambigüedades
detectadas, con su resolución consolidada:

| # | Contradicción / ambigüedad | Resolución (M1-ARCH) |
|---|---|---|
| C1 | Entrada al chat sin decidir: `push` desde `HomeScreen` (diseño §3.1, plan §5) frente a chat principal (decisión 1) | `ChatScreen` es el `home`; `HomeScreen` es secundaria por `push` |
| C2 | `ThemeController` asumido sin justificación ni ciclo de vida; `CastleArqApp` es `StatelessWidget` con constructor `const` | Justificado y mínimo (§4.7); lo posee el `State` de `CastleArqApp` y se pasa por constructor |
| C3 | `MessageStatus.sending` duplicaba el estado `isSending` del controlador | Eliminado: `accepted`/`failed` por mensaje; `isSending` solo en el controlador |
| C4 | `Conversation` con `id`/`createdAt` sin uso (una sola conversación en memoria) | Instantánea inmutable de mensajes; `id`/`createdAt` reservados para M4 |
| C5 | Mecanismo de `id` de mensajes pendiente | Entero secuencial desde 1, asignado solo por `ChatController` |
| C6 | Disparador de error del mock sin decidir (UI vs. tests) y riesgo de palabras clave | Inyección por constructor: `failuresBeforeSuccess`; sin palabras clave ni disparador en la UI |
| C7 | `isSimulated` «derivado del proveedor» sin contrato que lo definiera | `bool get isSimulated` en `InferenceProvider`; el controlador lo expone como `isDemonstrationMode` |
| C8 | `history` se decía ignorado «salvo para no ser vacío» | Solo alimenta la rotación determinista; el prompt no se inspecciona |
| C9 | Compositor «habilitado con texto no vacío» frente a workstation desconectada | Habilitado solo si `isDemonstrationMode && !isSending && texto con contenido` |
| C10 | Persistencia de apariencia marcada pendiente en tres documentos | Resuelto: solo en memoria; al reiniciar, vuelve a `system` |
| C11 | Plan §5 preveía «acceso desde `HomeScreen`», invertido tras la decisión 1 | Se invierte: acceso desde el chat a la workstation |
| C12 | «Nueva conversación» deshabilitada «o ausente» | Ausente: ningún control decorativo |
| C13 | `retry()` sin guardas definidas (duplicaba, historial, error previo) | Guardas y transiciones definidas (§4.5); reutiliza el mismo `id` |
| C14 | Respuestas tardías y liberación del controlador sin especificar | Guarda `_disposed` tras cada `await`; `dispose()` pareado en `ChatScreen`/`Composer` |
| C15 | Incertidumbre de duplicar el estado de conexión en el chat | Se reutiliza `WorkstationStatus` por parámetro (defecto `disconnected`); sin controlador de workstation |
| C16 | «Generando respuesta…» sugería generación real | «Generando respuesta simulada…» en todo el diseño |
| C17 | `widget_test.dart` esperaba `HomeScreen` como home; el plan lo dejaba opcional | Modificación obligatoria en M1-IMPL: nuevo home + navegación |
| C18 | Plan §6 repetía pruebas ya cubiertas sin distinguir tipos ni tamaños de pantalla | Estrategia por tipos (unitaria/widget/humana) con tamaños 320×568 y 412×915 y escalado 2.0 |

No se detectaron otras contradicciones: las cuatro capas, el mock
sustituible, la semilla teal, la ausencia de dependencias y la
reutilización de `WorkstationStatus` eran coherentes entre sí y con el
código de M0.

## 2. Decisiones consolidadas

Las 11 decisiones autorizadas se incorporaron a los tres documentos de
diseño (diseño funcional, arquitectura y plan) y quedan fijadas en
`docs/architecture/M1-CHAT-ARCHITECTURE.md` §1:

1. Chat principal; 2. Workstation secundaria; 3. Compositor solo en
   modo demostración identificado; 4. `ChangeNotifier`; 5. Inyección
   explícita del proveedor; 6. Respuestas simuladas deterministas en
   español; 7. Errores por inyección, sin palabras clave en el
   compositor; 8. Apariencia solo en memoria; 9. Ninguna dependencia
   adicional; 10. Teal heredada de M0, provisional; 11. Reutilizar
   `WorkstationStatus` sin duplicar estados.

Ninguna decisión de diseño queda abierta en M1.

## 3. Contratos definitivos

Definidos en `docs/architecture/M1-CHAT-ARCHITECTURE.md` §3:

- **`Message`** (inmutable): `id` secuencial asignado por el
  controlador, `role`, `text`, `sentAt`, `status` (`accepted`/`failed`);
  `copyWith` solo para el estado.
- **`Conversation`** (inmutable): instantánea ordenada de mensajes, sin
  `id`/`createdAt`.
- **`InferenceProvider`**: `isSimulated` + `generateReply(prompt,
  history)`; fallos esperados vía `InferenceException`.
- **`MockInferenceProvider`**: `delay` (500 ms por defecto) y
  `failuresBeforeSuccess` por inyección; 3 textos fijos en español
  elegidos por rotación según el historial; sin red ni inspección del
  prompt.
- **`ChatController`** (`ChangeNotifier`): `conversation`, `isSending`,
  `errorMessage` genérico, `isDemonstrationMode`; `send`/`retry`
  single-flight; guardas contra envíos simultáneos y respuestas
  tardías tras `dispose()`; transiciones de estados documentadas.
- **`WorkstationStatus`**: sin cambios; solo `disconnected` alcanzable.
- **`ThemeController`** (justificado): `ThemeMode` en memoria, inicial
  `system`; poseído por `CastleArqApp`, liberado en su `dispose()`.

Transparencia garantizada por diseño (§4 del documento de
arquitectura): sin red ni modelos, workstation desconectada, banner y
cabeceras de demostración permanentes, compositor condicionado al modo
demostración y ninguna persistencia de conversaciones ni preferencias.

## 4. Estrategia de pruebas (Tarea 4)

Definida por tipo en `docs/plans/M1-IMPLEMENTATION-PLAN.md` §5:

- **Unitarias** (`chat_controller_test.dart`,
  `mock_inference_provider_test.dart`): estado inicial, vacíos y solo
  espacios, envío válido, orden, respuesta determinista, espera,
  prevención de simultaneidad, error y reintento sin duplicar,
  respuestas tardías y liberación.
- **Widgets** (`chat_screen_test.dart`, `appearance_test.dart`,
  `widget_test.dart` actualizado): vacío, envío, espera, error,
  banner de desconexión, identificación de demostración, cambio de
  tema y navegación; sin desbordamientos a 320×568 y 412×915
  (incluido escalado de texto 2.0).
- **Humanas** (teléfono físico): teclado virtual, modo avión,
  reinicio (tema y conversación en blanco, como se declara) y lector
  de pantalla.

## 5. Plan definitivo de implementación (Tarea 5)

Fijado en `docs/plans/M1-IMPLEMENTATION-PLAN.md`: 18 archivos a crear
(14 de código + 4 de pruebas), 3 existentes a modificar (`main.dart`,
`app.dart`, `test/widget_test.dart`) y 2 explícitamente sin tocar
(`home_screen.dart`, `workstation_status.dart`), en 7 pasos
verificables con `flutter analyze`/`flutter test` tras cada uno.
Criterios de aceptación, riesgos y recuperación ante errores (revertir
el último paso, sin estado corrupto que recuperar al no haber
persistencia) quedan documentados allí.

## 6. Documentos actualizados

- `docs/design/M1-CHAT-EXPERIENCE.md` — entrada, compositor, espera,
  apariencia y decisiones §7 resueltas.
- `docs/architecture/M1-CHAT-ARCHITECTURE.md` — reescrito como
  arquitectura consolidada (decisiones, estructura, contratos,
  transparencia, cableado, exclusiones).
- `docs/plans/M1-IMPLEMENTATION-PLAN.md` — reescrito como plan
  definitivo (archivos exactos, orden, pruebas, aceptación, riesgos).
- `docs/reports/M1-DESIGN.md` — anotado como consolidado en M1-ARCH.
- `docs/reports/M1-ARCH.md` — este informe.

## 7. Estado final de Git y confirmación

Verificado tras la intervención con `git status`: solo se modificaron
los cuatro documentos anteriores y se creó este informe; `lib/`,
`test/`, `pubspec.yaml`/`pubspec.lock`, `android/` y el roadmap están
intactos, el HEAD sigue en `8e2af7d` y no se hizo commit ni push.

**Se detiene la intervención y se espera autorización humana** antes
de cualquier M1-IMPL.
