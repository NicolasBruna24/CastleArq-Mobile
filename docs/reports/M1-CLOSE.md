# M1-CLOSE-FINAL — Cierre definitivo de CastleArq Mobile

Fecha de cierre: 2026-12-24. Rama: `main`.
Resultado: **M1 — Chat Experience queda oficialmente cerrada** el
2026-12-24, con una excepción documentada y aceptada (§3). No se
modificó código funcional, diseño ni dependencias en esta
intervención; no se inició M2; no se hizo commit ni push.

## 1. Estado del repositorio inspeccionado

- Último commit: `8e2af7d docs: confirm physical device validation
  and close M0` (M0). Todo el trabajo de M1 está sin commitear:
  4 archivos modificados (`lib/main.dart`, `lib/src/app.dart`,
  `lib/src/features/home/home_screen.dart`, `test/widget_test.dart`)
  y los archivos nuevos de M1 (features `chat` y `settings`, tests
  `appearance`/`chat_controller`/`chat_responsive`/`chat_screen`/
  `mock_inference_provider`, arquitectura, diseño, plan e informes
  M1-ARCH/M1-DESIGN/M1-PHYSICAL-VALIDATION).
- `pubspec.yaml`/`pubspec.lock` sin cambios: sin dependencias nuevas.
- `lib/src/features/home/workstation_status.dart` intacto; el único
  cambio en `home_screen.dart` es envolver el texto de estado en
  `Expanded` (corrección de overflow). `lib/main.dart` pasa de
  `const CastleArqApp()` a `CastleArqApp()` (la app posee un
  `ThemeController` no const).
- Sin cambios en `android/`.

## 2. Validación técnica re-ejecutada (2026-12-24)

| Comando | Resultado |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test` | `Formatted 24 files (0 changed)`, exit 0 |
| `flutter analyze` | `No issues found!` |
| `flutter test` | `+39: All tests passed!` |
| `grep` de control en `lib/` (`dart:io`, `http`, `shared_preferences`, `File(`, `HttpClient`, `Socket`) | Sin coincidencias: sin red ni persistencia |
| `sha256sum` del APK en disco | `1047d32f5afa5960728a0e2589f914c60b77c007ff3f561070b333fc5a6c9fd8`, 182472282 bytes: coincide con el APK instalado |

## 3. Validación física y excepción aceptada

Dispositivo: Xiaomi 23090RA98G, Android 16 (API 36), validación el
2026-12-24, instalación vía ADB (Success), SHA-256 del APK local e
instalado coincidentes. Detalle por caso en
`M1-PHYSICAL-VALIDATION.md` (§1–§2), distinguiendo capturas
revisadas, confirmación humana y pruebas automatizadas.

Confirmado humanamente: modo avión sin Wi-Fi/datos, temas
Claro/Oscuro/Sistema, navegación con conservación de la
conversación, reinicio sin persistencia de conversación ni tema,
TalkBack y tamaño de texto grande (sin porcentaje exacto
registrado).

**Excepción documentada (error y reintento físico):** inspección
de `MockInferenceProvider` — `failuresBeforeSuccess` vale `0` por
defecto y `generateReply` no inspecciona el contenido del prompt;
la app instancia `MockInferenceProvider()` sin argumentos
(`ChatScreen`), por lo que el error solo se provoca por inyección
en tests. La prueba física es no ejecutable en este artefacto y se
acepta la cobertura automatizada existente (`chat_controller_test`,
`chat_screen_test`, `chat_responsive_test`) sin modificar código ni
recompilar para provocar errores.

## 4. Criterios de aceptación del plan (§6)

| # | Criterio | Estado |
|---|---|---|
| 1 | `flutter analyze` sin issues; `flutter test` en verde | Cumplido (re-ejecutado) |
| 2 | Casos automatizables de §5 en verde | Cumplido (39 tests) |
| 3 | `grep` de control: sin red, sin persistencia, sin modelos | Cumplido |
| 4 | Banner de desconexión y botón deshabilitado intactos; `WorkstationStatus` sin cambios | Cumplido |
| 5 | Temas claro/oscuro/sistema, solo en memoria | Cumplido (automatización y dispositivo) |
| 6 | Sin dependencias nuevas; sin cambios en `android/` | Cumplido |
| 7 | Validación en teléfono físico registrada con evidencia real | Cumplido, con la excepción de §3 |

## 5. Declaración de cierre

**M1 — Chat Experience queda oficialmente cerrada** el 2026-12-24.
Los criterios técnicos de §4 y las validaciones humanas de
`M1-PHYSICAL-VALIDATION.md` están completos, salvo la excepción
documentada de error y reintento físico (§3), aceptada expresamente.
Ninguna fase posterior a M1 está implementada. Bloqueantes
residuales: ninguno para el cierre; la excepción de §3 queda
registrada para una futura fase que decida cómo provocar errores
en la interfaz.

## 6. Lista definitiva de archivos para el commit (sin ejecutar)

No se hace commit ni push sin autorización explícita. Mensaje
propuesto:

```text
feat: implement local chat experience (M1)
```

- Modificados: `lib/main.dart`, `lib/src/app.dart`,
  `lib/src/features/home/home_screen.dart`, `test/widget_test.dart`
- Nuevos código/tests: `lib/src/features/chat/**`,
  `lib/src/features/settings/**`, `test/appearance_test.dart`,
  `test/chat_controller_test.dart`, `test/chat_responsive_test.dart`,
  `test/chat_screen_test.dart`, `test/mock_inference_provider_test.dart`
- Nuevos documentos: `docs/architecture/M1-CHAT-ARCHITECTURE.md`,
  `docs/design/M1-CHAT-EXPERIENCE.md`, `docs/plans/M1-IMPLEMENTATION-PLAN.md`,
  `docs/reports/M1-ARCH.md`, `docs/reports/M1-DESIGN.md`,
  `docs/reports/M1-PHYSICAL-VALIDATION.md`, `docs/reports/M1-CLOSE.md`
- Actualizados en el cierre: `docs/roadmap/ROADMAP.md`, `AGENTS.md`

Excluidos: `build/` (APK), `.dart_tool/`, `android/local.properties`,
`pubspec.lock` (sin cambios).
