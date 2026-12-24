# Informe M1-DESIGN — Chat Experience: Design & Architecture Discovery

Fecha: 2026-12-22. Rama: `main`. Tipo de intervención: investigación,
diseño y documentación únicamente. **No se implementó código ni se
avanzó a M1-ARCH / M1-IMPL.**
> Consolidado posteriormente en M1-ARCH (2026-12-22): las decisiones
> pendientes de la §5 quedaron resueltas; véase
> `docs/reports/M1-ARCH.md` y las versiones actualizadas de los tres
> documentos de diseño.

## 1. Estado inicial verificado

| Comprobación | Resultado real |
|---|---|
| Rama / commit | `main` @ `8e2af7d72a2b722b7810af7e28c0d38e7f98b98b` (`docs: confirm physical device validation and close M0`) |
| Árbol de trabajo | Limpio (`git status`: nada para hacer commit) |
| Flutter / Dart | 3.50.3 stable / Dart 3.14.3 (coherente con el baseline autorizado) |
| Dependencias | Solo SDK de Flutter + `material_ui: ^1.14.0` (resuelto 1.14.0) y `flutter_lints ^5.0.0` (dev) |
| Código auditado | `lib/main.dart`, `lib/src/app.dart`, `lib/features/home/*` (2 archivos), `test/widget_test.dart` (1 test) |
| Documentación auditada | `AGENTS.md`, `README.md`, `docs/architecture/OVERVIEW.md`, `docs/roadmap/ROADMAP.md`, `docs/reports/M0-FOUNDATION.md` |
| `flutter analyze` | `No issues found!` (exit 0) |
| `flutter test` | `+1: All tests passed!` (pantalla inicial desconectada) |

**Estado existente** (no modificado): una sola pantalla, desconectada,
sin workstation vinculada, botón de conexión deshabilitado, tema
claro/oscuro del sistema con semilla teal, sin chat, red, inferencia ni
persistencia. Decisiones heredadas respetadas: cliente delgado,
feature-first, sin abstracciones prematuras, dependencias mínimas y
estado inicial desconectado.

## 2. Diseño funcional propuesto

Detallado en `docs/design/M1-CHAT-EXPERIENCE.md`: estado vacío, pantalla
de conversación (mensajes de usuario y asistente rotulados como
simulados), composición, envío, espera, error con reintento, banner de
desconexión reutilizando `WorkstationStatus`, navegación `push` básica y
configuración de apariencia (sistema/claro/oscuro, solo en memoria).
Tabla explícita de controles disponibles vs. deshabilitados/ausentes:
en M1 solo envío de texto (con proveedor simulado) y selector de tema;
sin historial, modelo, adjuntos, cancelación, agentes ni memoria.

## 3. Arquitectura recomendada

Detallada en `docs/architecture/M1-CHAT-ARCHITECTURE.md`: cuatro capas
dentro de la feature `chat` — Presentation (pantalla + widgets),
Application (`ChatController` con `ChangeNotifier`, inyección del
proveedor), Domain (`Message`, `Conversation`, contrato
`InferenceProvider`) e Infrastructure (`MockInferenceProvider`
separado y rotulado, sustituible en M2). `ConnectionState` no se
duplica: se reutiliza `WorkstationStatus` (solo `disconnected`
alcanzable; el resto, reservado para M2). Sin dependencias nuevas, sin
GoRouter ni Riverpod en M1 (candidatas reevaluables en M2). Evolución
M2–M12 mapeada por fase: los cambios se concentran en infraestructura
y contratos de inferencia, sin reescribir dominio ni presentación.

## 4. Documentos generados

- `docs/design/M1-CHAT-EXPERIENCE.md` — diseño funcional y visual,
  wireframes textuales y controles por fase.
- `docs/architecture/M1-CHAT-ARCHITECTURE.md` — capas, contratos,
  estado de conexión y compatibilidad M2–M12.
- `docs/plans/M1-IMPLEMENTATION-PLAN.md` — archivos a crear/modificar,
  orden, pruebas, criterios de aceptación y riesgos.
- `docs/reports/M1-DESIGN.md` — este informe.

## 5. Riesgos y decisiones pendientes

Riesgos principales: confundir el mock con un modelo real (mitigado con
rotulado en código, tests y UI); usabilidad con teclado virtual;
añadir estados de conexión sin red; expectativas de persistencia de
tema. Las decisiones pendientes de este diseño quedaron resueltas en
M1-ARCH (entrada, compositor, `ChangeNotifier`, respuestas
deterministas, errores por inyección, tema solo en memoria y `id`
secuencial asignado por el controlador); véase la §2 de
`docs/reports/M1-ARCH.md`.

## 6. Estado final de Git

Solo se crearon los cuatro documentos de este informe (ver
`git status` tras la intervención). No se modificó código ni
configuración, no se hizo commit ni push, y no se avanzó de fase.
(El estado exacto se confirma en la entrega final de esta intervención.)

## 7. Confirmación

- No se modificó `lib/` ni `test/`.
- No se modificaron dependencias (`pubspec.yaml`/`pubspec.lock` intactos).
- No se modificó la configuración Android ni el roadmap oficial.
- No se implementó conectividad, inferencia, streaming ni persistencia,
  y ningún documento presenta funcionalidades inexistentes como
  disponibles: todo lo no existente está marcado como propuesto,
  reservado o pendiente.
- No se usó `sudo`, ni se instalaron herramientas, ni se tocaron
  CastleArq Core ni CastleArq Desktop.

**Se detiene la intervención y se espera autorización humana** antes de
cualquier M1-ARCH o M1-IMPL.
