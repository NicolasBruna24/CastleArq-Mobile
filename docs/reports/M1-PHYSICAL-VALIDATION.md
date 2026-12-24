# M1 — Validación en teléfono físico

Estado: **ejecutada y registrada el 2026-12-24**. M1 queda cerrada
oficialmente con una excepción documentada (§2, error y reintento
físicos). Cada caso distingue evidencia visual (capturas revisadas),
confirmación humana (propietario) y pruebas automatizadas
(`flutter test`); no se inventan capturas, logs ni mediciones.

## 1. Dispositivo y artefacto

| Campo | Valor |
|---|---|
| Fabricante | Xiaomi |
| Modelo | 23090RA98G |
| Sistema operativo | Android 16 (API 36) |
| Fecha de validación | 2026-12-24 |
| Instalación | ADB: Success |
| Archivo | `build/app/outputs/flutter-apk/app-debug.apk` |
| Tamaño | 182472282 bytes |
| SHA-256 | `1047d32f5afa5960728a0e2589f914c60b77c007ff3f561070b333fc5a6c9fd8` |

El SHA-256 del APK local y del instalado coinciden exactamente.

## 2. Casos (resultado y tipo de evidencia)

- [x] Instalación del APK en un teléfono Android físico — vía ADB
      (confirmación humana).
- [x] Pantalla inicial: banner «Workstation: Desconectado» y aviso
      «Modo demostración local»; estado inicial desconectado
      (captura revisada).
- [x] Envío con teclado virtual abierto: compositor visible
      (captura revisada).
- [x] Respuesta simulada recibida y rotulada como simulada; el
      mensaje del usuario queda conservado (captura revisada).
- [x] Modo avión (sin Wi-Fi ni datos): el chat simulado funciona
      sin red (confirmación humana).
- [ ] Error y reintento en dispositivo: **no ejecutable en este
      artefacto** (excepción aceptada, ver §3). La cobertura
      corresponde a las pruebas automatizadas.
- [x] Navegación: Workstation (captura revisada) y Apariencia
      (captura revisada); la conversación se conserva al volver
      (confirmación humana).
- [x] Temas Claro/Oscuro/Sistema aplicables en dispositivo
      (confirmación humana).
- [x] Reinicio de la app: conversación en blanco y tema de nuevo en
      Sistema (sin persistencia) (confirmación humana).
- [x] Accesibilidad mediante TalkBack (confirmación humana).
- [x] Funcionamiento con tamaño de texto grande (confirmación
      humana; no se registra un porcentaje exacto de escalado).
      Complemento automatizado: 320×568 con escalado de texto 2.0.

## 3. Excepción documentada: error y reintento

Inspección de `MockInferenceProvider`: `failuresBeforeSuccess`
tiene valor predeterminado `0` y `generateReply` no inspecciona el
contenido del prompt, por lo que ningún mensaje provoca un error.
La aplicación instancia el proveedor con argumentos por defecto
(`ChatScreen`: `provider ?? MockInferenceProvider()`), así que la
compilación actual no permite provocar errores manualmente desde
la interfaz. Por tanto, la prueba física de error y reintento se
registra como **no ejecutable en dicho artefacto** y se acepta la
cobertura automatizada existente como excepción: banner de error y
conservación de mensajes, reintento exitoso sin duplicar
(`test/chat_controller_test.dart`,
`test/chat_screen_test.dart`,
`test/chat_responsive_test.dart`, todos en verde). No se modificó
el código ni se recompiló exclusivamente para provocar errores.
