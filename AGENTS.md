# AGENTS.md — CastleArq Mobile

Instrucciones para agentes de desarrollo que trabajen en este repositorio.

## Reglas generales

- Inspeccionar antes de modificar: leer el código, la documentación y el
  estado real del entorno antes de editar o ejecutar comandos.
- No inventar contratos: no asumir APIs, esquemas, dependencias, versiones
  ni capacidades de hardware que no estén verificadas en el repositorio o
  en la documentación oficial consultada. Si falta evidencia, documentarla
  como bloqueo o pregunta abierta.
- Mantener cambios pequeños y verificables: un cambio por fase/objetivo,
  con el alcance explícito y revisable.
- Ejecutar pruebas después de modificar código: `flutter analyze` y
  `flutter test` como mínimo; registrar resultados reales, incluidos los
  fallos. No declarar una funcionalidad completada sin evidencia.
- No introducir secretos: sin claves, tokens, credenciales ni endpoints
  reales en el repositorio, los tests ni la documentación.
- No modificar otros repositorios: todos los cambios permanecen dentro de
  `CastleArq-Mobile`. No tocar CastleArq Core, Desktop ni crear Gateway.
- No implementar funcionalidades fuera de la fase autorizada. La fase
  actual está en el informe de `docs/reports/`. No avanzar de fase sin
  autorización explícita.
- Documentar bloqueos y limitaciones en el informe de la fase, con los
  comandos ejecutados y sus resultados reales.
- No simular conexiones, respuestas de modelos ni integraciones reales.
  Un estado no implementado debe presentarse como pendiente.
- No instalar herramientas globales ni usar `sudo` sin autorización
  explícita. No ejecutar comandos destructivos ni hacer commits/push sin
  autorización.
- No inventar resultados: si un comando no pudo ejecutarse (p. ej. falta
  Flutter), registrarlo como no ejecutado y explicar por qué.

## Estado del proyecto

- Fase M0: cerrada oficialmente el 2026-12-22; ver
  `docs/reports/M0-FOUNDATION.md` (§9).
- Fase M1 cerrada el 2026-12-24. Ver `docs/reports/M1-CLOSE.md` (§5).
- Fase M2 cerrada el 2026-12-26. Ver `docs/reports/M2-CLOSE.md`.
  La conectividad LAN está validada. El chat conserva la demostración
  local. No iniciar M3 ni otra fase sin autorización expresa.
- Arquitectura: `docs/architecture/OVERVIEW.md`.
- Roadmap: `docs/roadmap/ROADMAP.md`.

## Convenciones

- Organización feature-first bajo `lib/src/features/<feature>/`.
- Dependencias mínimas: solo añadir paquetes con justificación concreta y
  registrada. En M0/M1 solo se usan los SDK de Flutter, `flutter_lints`
  y `material_ui` (justificada en `docs/reports/M0-FOUNDATION.md` §3.4).
- En M2 se usan CameraX y ZXing para QR. Ver `docs/reports/M2-02.md`.
- Sin vínculo, iniciar desconectado. Con una credencial activada, comprobar
  estado y capacidades con el mismo acceso antes de mostrar «Conectada».
