# M2 — Discovery: conectividad local con la workstation (CastleArq Core)

> **Referencia histórica del 24 de diciembre de 2026.** Este estudio
> precede al contrato LAN v1 de Core 0.11.0. [M2-CLOSE](M2-CLOSE.md)
> documenta la solución validada. M2 incorporó QR y custodia de credenciales,
> y limitó las consultas a estado y capacidades autenticados. Las propuestas
> de mDNS, sondeo de `/health` y chat remoto quedaron fuera de M2.
> Se sustituyeron tres rutas personales por nombres de directorio.

> Estado: investigación y diseño, **sin código funcional**. Fecha: 2026-12-24.
> Alcance autorizado: solo lectura sobre los repositorios hermanos; sin
> instalar dependencias, sin arrancar servidores, sin abrir puertos, sin
> acceder a credenciales privadas, sin commits ni push, sin modificar el
> roadmap oficial ni otros repositorios.
>
> **Conclusión principal:** en esa fecha no existía ninguna vía segura y reutilizable
> para que Android se conecte a CastleArq Core por LAN. La API nativa está
> deliberadamente limitada a loopback sin autenticación ni TLS, y el canal
> IPC v1 es privado, Linux-only y sobre Unix socket. M2 no puede ser
> «añadir un cliente HTTP al móvil»: requiere primero una decisión del
> propietario sobre el mecanismo de acceso LAN y, probablemente, trabajo
> previo en Core. Este informe separa lo verificado de lo pendiente.

## 1. Componentes inspeccionados y estado real

| Componente | Ruta inspeccionada | Estado observado |
|---|---|---|
| Mobile (este repo) | `lib/`, `docs/`, `pubspec.yaml` | M0 cerrada 2026-12-22, M1 cerrada 2026-12-24 (39 pruebas). Estado inicial desconectado, sin red, sin persistencia, sin autenticación. Árbol limpio en el momento de la inspección. |
| CastleArq Core 0.10.0 | `CastleArq-Core-0.10.0/` | Checkout de referencia. Mismo remoto git que Core-IPC (`NicolasBruna24/CastleArq`). |
| CastleArq Core + IPC | `CastleArq-Core-IPC/` | Core con añadidos IPC y modificaciones en `api.py`, `chat.py`, `main.py`, `runner.py`, `model_hub_http.py`, `model_store.py`, etc. **Árbol con modificaciones sin confirmar** (`git status` no vacío): lo inspeccionado puede diferir de HEAD. |
| CastleArq Desktop | `CastleArq-Desktop/` | Cliente Qt/PySide6. **Árbol también con modificaciones sin confirmar** (`chat_client.py`, `chat_stream.py`, `app.py`, …). |
| Otros directorios hermanos | `CastleArq-AgentWorkspace`, `CastleArq-Core-Maintenance` | Solo alcanzados por búsquedas globales de términos; no se auditaron como fuentes de verdad. No se extraen conclusiones de ellos. |

Limitación metodológica: como dos de los tres repositorios hermanos tienen
cambios no confirmados, los hallazgos describen el **árbol de trabajo
inspeccionado**, no necesariamente una versión publicada o etiquetada.
Antes de implementar M2 debe confirmarse qué checkout/commit es la base
oficial de Core y de Desktop.

## 2. Capacidades reutilizables verificadas

### 2.1 Contratos HTTP de Core (nativos, loopback)

`docs/http-api.md` de Core-IPC y `castlearq/api.py` definen la API nativa
sobre `ThreadingHTTPServer` (solo stdlib):

| Ruta | Uso relevante para Mobile |
|---|---|
| `GET /health` | Estado y versión de Core. Candidato natural para sondas de conexión. |
| `GET /v1/models` | Catálogo lógico de modelos. |
| `GET /v1/artifacts` | Inventario, IDs físicos (`artifact_id`, `content_id`) y capacidades (p. ej. `chat_vulkan`). |
| `POST /v1/chat/sessions` | Abre sesión admitida; devuelve `session_id`, capacidades y límites de contexto. |
| `GET /v1/chat/sessions/{id}` | Estado de la sesión y nº de turnos confirmados. |
| `POST /v1/chat/sessions/{id}/turns` | Envío no-streaming de un turno (`prompt`, `max_tokens` opcional, `operation_id` UUID v4). |
| `POST /v1/chat/sessions/{id}/turns/stream` | SSE experimental para sesiones GGUF observadas admitidas; texto provisional hasta `commit`; EOF sin `commit` = turno no confirmado. |
| `POST /v1/chat/sessions/{id}/cancel` | Cancelación por `operation_id` (202 pendiente / 200 `cancelled`). |
| `DELETE /v1/chat/sessions/{id}` | Cierre de sesión (204, luego 404). |
| `POST /v1/run`, `POST /v1/openvino/infer` | Inferencia puntual GGUF/OpenVINO. |
| `/v1/model-hub/*` | Búsqueda, plan y adquisición de GGUF de Hugging Face. **Fuera del alcance M2** (descargas/remotas, no chat local). |

La semántica de errores está documentada por códigos (`400 REQUEST_INVALID`,
`403 ADMISSION_INSUFFICIENT_EVIDENCE` / `MODEL_INCOMPATIBLE`, `409 LOCK_BUSY`,
`422`, `503`, etc.) y Core no persiste conversaciones entre procesos.

### 2.2 Clientes Desktop como referencia de comportamiento

- `src/castlearq_desktop/core/chat_client.py`: cliente síncrono con
  transporte inyectable (urllib), URL base fija loopback
  (`default_chat_base_url()`), traducción total de errores y **SSE
  restringido** a `unix+http://localhost` o `http://127.0.0.1`
  (línea 434). Es la referencia de validación estricta, no un cliente
  reutilizable desde Dart.
- `src/castlearq_desktop/core/chat_stream.py`: decodificador SSE estricto
  (`start` / `delta` provisional / `commit` / `error`, validando
  `operation_id`, `seq` y `turn_count`). Modelo de comportamiento para M3;
  M2 no debe implementar streaming.
- `readiness_client.py`, `catalog_client.py`, `artifacts_client.py`,
  `model_hub_client.py`: sondas contra `http://127.0.0.1:8000` fijas.
  Patrones reutilizables conceptualmente (sonda + clasificación), no
  directamente.
- `http_client.py`: placeholder de Fase 1; todos los métodos lanzan
  `NotImplementedError`. No aporta capacidad.

### 2.3 IPC v1 (Core ↔ Desktop, mismo host Linux)

`castlearq/ipc/` (Core) y `src/castlearq_desktop/core/ipc/` (Desktop):
canal privado sobre **Unix socket** `/tmp/ca-[0-9a-f]{32}/core.sock`,
con handshake de control HMAC-SHA256 de un solo uso
(HELLO/READY/CONFIRM/ACTIVE/STOP), comprobación de credenciales del par
con `SO_PEERCRED`/SCM_CREDENTIALS, políticas de rutas y presupuestos
monótonos (`policy.py`). Es un mecanismo sólido para Desktop local, pero:

- No es accesible desde Android (sin socket Unix remoto, sin transporte TCP).
- No aporta descubrimiento, emparejamiento ni identidad de dispositivo
  móvil. «Revoked» en este contexto significa revocación de la sesión de
  control IPC del proceso hijo, no revocación de credenciales de cliente.

### 2.4 Adaptador OpenAI-compatible (experimental)

`castlearq serve --openai-compatible` sustituye a la API nativa en el
mismo listener loopback. Exige `CASTLEARQ_OPENAI_API_KEY` (32–256
caracteres, `Authorization: Bearer …`) en `GET /v1/models` y
`POST /v1/chat/completions`, con historial gestionado por el cliente.
Está **acreditado solo para un perfil concreto** (Qwen 3.8 27B Q4_K_M,
llama.cpp 10666, Vulkan0/Intel Arc Pro B70, contexto 16384). El propio
documento declara que «HTTPS and remote deployment scenarios are outside
this loopback contract». No es, por tanto, una vía LAN segura sin cambios
en Core, y su dependencia de un único perfil acreditado lo hace frágil
como base de M2.

### 2.5 Mobile: punto de inserción existente

- `lib/src/features/chat/domain/inference_provider.dart`: contrato de
  alto nivel `InferenceProvider` (`isSimulated`, `generateReply(prompt,
  history)`). Solo texto, sin streaming ni cancelación.
- `MockInferenceProvider` (infrastructure): simulado, determinista, sin red.
- `lib/src/features/home/workstation_status.dart`: `WorkstationStatus`
  solo conoce `disconnected`; `connecting`/`connected`/`error` están
  **reservados** para M2 según `M1-CHAT-ARCHITECTURE.md` §3.6.
- `pubspec.yaml`: dependencias directas únicamente Flutter SDK y
  `material_ui: ^1.14.0`. Sin paquetes de red, almacenamiento seguro ni
  descubrimiento.

## 3. Huecos técnicos (gaps) verificados

Búsquedas en los tres repositorios (términos: discover/pairing/QR/
zeroconf/mDNS/Bonjour, Authorization/Bearer/token/TLS/certificate/
revoke, secure storage/keyring/keychain) **no encontraron**:

1. **Descubrimiento de workstation**: no hay mDNS/Zeroconf, broadcast,
   ni servicio de anuncio. «Discovery» en Core se refiere a descubrimiento
   de modelos/artefactos, no de hosts.
2. **Pareado de dispositivos**: no hay QR, código de emparejamiento,
   intercambio de claves ni registro de dispositivos.
3. **Autenticación LAN**: la API nativa no autentica; el único Bearer
   existente es el token local del adaptador OpenAI experimental.
4. **TLS**: ningún listener TLS en Core ni en Desktop. Todo es HTTP claro.
5. **Almacenamiento seguro de credenciales**: ni en Mobile ni en Desktop
   hay uso de keystore/keychain/flutter_secure_storage. En Desktop, la
   configuración vive en `QSettings` (sin secretos verificados).
6. **Estados de conexión más allá de `disconnected`** en Mobile, ni
   sondas de salud, reintentos con backoff ni timeouts definidos.
7. **Exposición LAN de Core**: `api.py::_validate_loopback_host` (línea
   4017) y `build_server` (línea 4134) **rechazan explícitamente hosts
   no-loopback**; `main.py` documenta `--host` como «loopback only». La
   exposición LAN requeriría un cambio deliberado y auditado en Core.
8. **Identidad de la workstation**: `/health` devuelve estado y versión,
   no un identificador estable utilizable para pareado/confianza.
9. **Revocación de dispositivos**: inexistente fuera de la sesión IPC y
   de la cancelación de turnos.
10. **Contrato de sesión para cliente no-Desktop**: las rutas de chat
    existen, pero exigen selección exacta de artefacto y, en modos
    observados, configuración del servidor (hashes, dispositivo, contexto).
    No hay un «modo simple» documentado para un cliente móvil genérico.

## 4. Riesgos de seguridad

- **Exponer la API nativa sin cambios sería inseguro**: HTTP claro, sin
  autenticación, con rutas de inferencia, gestión de artefactos y
  adquisición de modelos. Cualquier host de la LAN podría usarla o
  saturarla. Esto es inaceptable aunque la red sea «local».
- **Token Bearer plano por HTTP** (adaptador OpenAI): el token viajaría
  en claro y un solo token compartido no permite revocación por
  dispositivo ni distinguir clientes.
- **Descubrimiento sin autenticación** permite suplantación de
  workstation (rogue host anunciándose como CastleArq). El descubrimiento
  debe separar *hallar* de *confiar*: la confianza exige verificación
  (p. ej. huella/código mostrado en la workstation).
- **Credenciales en almacenamiento inseguro**: guardar tokens en
  preferencias o archivos planos expone el acceso. Se requiere
  almacenamiento seguro del SO (M6, candidato ya anotado en OVERVIEW).
- **Alcance excesivo**: un token de chat no debe conceder acceso a
  Model Hub (descargas externas) ni a rutas de administración. Hay que
  definir scopes por rol.
- **Privacidad del chat**: prompts e historial viajan por la LAN; sin TLS
  son legibles por observadores de red. En M2 esto debe declararse
  explícitamente si se elige HTTP, o resolverse con TLS antes de
  considerar el modo «real» aceptable.
- **Fuga de estado**: la sesión de Core no persiste conversaciones; si el
  móvil guarda historial en claro, el riesgo se traslada a M4.

## 5. Alternativas arquitectónicas

| # | Alternativa | Ventajas | Inconvenientes / bloqueos |
|---|---|---|---|
| A | **HTTP+SSE LAN sin cambios en Core** (solo cliente) | Más rápido en papel | **Inviable**: Core rechaza hosts no-loopback. No es una opción sin tocar Core. |
| B | **Abrir Core a LAN con Bearer + HTTP** (mínimo cambio) | Reutiliza API nativa; sin TLS ni pareado | Sin cifrado; token compartido; sin revocación por dispositivo. Inaceptable como estado final, cuestionable incluso como intermedio. |
| C | **Nuevo listener LAN autenticado en Core con TLS** (certificado de workstation, tokens por dispositivo con scopes y revocación) + descubrimiento mDNS | Segura en LAN; reutiliza rutas nativas; identidad verificable | Es trabajo en Core (otro repo, autorización aparte); requiere diseño de pareado y almacenamiento seguro en Mobile (M6). |
| D | **Proxy/gateway intermedio** entre móvil y Core loopback | Aísla Core; centraliza auth/TLS | **Descartado por reglas del proyecto**: no crear Gateway. Además añade un componente sin precedente. |
| E | **Reutilizar IPC v1 sobre TCP** | Reutiliza HMAC/policy | El diseño es Unix-only, con `SO_PEERCRED` y rutas `/tmp/ca-…`; adaptarlo a TCP es reescribir el mecanismo y reauditarlo. No recomendado. |
| F | **Adaptador OpenAI con Bearer sobre LAN** | Contrato conocido | Experimental, un solo perfil acreditado, HTTP claro, token compartido. No apto como base M2. |

## 6. Arquitectura recomendada

**Recomendación: C, por fases, sin tocar Core hasta una autorización
explícita y un diseño previo en ese repositorio.**

1. **Core (trabajo previo, fuera de Mobile)**: añadir un listener LAN
   opt-in y deshabilitado por defecto, separado del loopback, que sirva
   solo las rutas de lectura/chat necesarias, con TLS y autenticación por
   token de dispositivo (scopes, expiración, revocación). El listener
   loopback existente no se modifica en su garantía de seguridad.
2. **Descubrimiento**: mDNS/Zeroconf anunciando host, puerto y
   fingerprint del certificado; el móvil descubre candidatos pero **no
   confía** hasta verificar la huella contra lo mostrado en la
   workstation (pareado manual). El pareado completo (QR/código) queda
   para M6; M2 puede limitarse a entrada manual de host/puerto con
   verificación de identidad básica si el propietario lo autoriza.
3. **Mobile M2**: `WorkstationStatus` gana `connecting`/`connected`/
   `error` (ya reservados); sonda `GET /health` con timeout y reintento
   acotado; `InferenceProvider` HTTP que implemente el contrato actual
   sin cambiar dominio ni `ChatController` (tal como prevé
   M1-CHAT-ARCHITECTURE.md §6). Sin streaming ni cancelación (M3).
4. **Credenciales**: almacenamiento seguro del SO; M2 no debe persistir
   tokens en claro ni en memoria compartida. Si el pareado/token no está
   resuelto, M2 se limita a descubrimiento + sonda + estados, sin chat
   real.
5. **Sin Internet**: ninguna vía de acceso remoto (M7). La LAN es el
   límite explícito de M2.

Justificación: es la única alternativa que (i) no debilita la garantía
loopback actual de Core, (ii) reutiliza las rutas y la semántica de
errores ya verificadas, (iii) permite identidad y revocación por
dispositivo, y (iv) no introduce componentes prohibidos (Gateway) ni
dependencias no precedidas de diseño.

## 7. Alcance propuesto para M2 (pendiente de autorización)

**Incluido (solo tras resolver el punto 1 de §9):**

- Estados de conexión reales en `WorkstationStatus` y su presentación.
- Descubrimiento manual o mDNS de workstations LAN + sonda `/health`
  con timeout y manejo de errores genéricos para la UI.
- `InferenceProvider` HTTP (no simulado) sobre la API nativa, sin
  streaming/cancelación, reutilizando el flujo de `ChatController`.
- Pruebas unitarias/widget con transporte inyectable (sin red real en CI).

**Excluido explícitamente:** pareado/QR y almacenamiento seguro de
tokens (M6), streaming y cancelación (M3), persistencia (M4), acceso
remoto (M7), Model Hub, control de energía, multimodalidad, cambios en
Core/Desktop sin autorización separada.

## 8. Criterios de aceptación propuestos

1. Con una workstation LAN preparada según el diseño aprobado, el móvil
   la descubre o la introduce manualmente y pasa a `connected` tras una
   sonda `/health` exitosa; ante fallo, `error` con mensaje genérico y
   compositor deshabilitado.
2. Un envío de chat usa la API nativa real y devuelve la respuesta
   confirmada; el modo demostración sigue disponible y claramente
   identificado cuando no hay conexión.
3. Sin cambios en dominio (`Message`, `Conversation`,
   `InferenceProvider` salvo lo mínimo justificado) ni en presentación
   más allá de lo necesario para los nuevos estados.
4. Ningún secreto en el repositorio, tests ni logs; ninguna
   dependencia nueva sin justificación registrada.
5. `flutter analyze` y `flutter test` en verde, con resultados reales
   registrados en el informe de cierre de M2.
6. Validación humana en teléfono físico en red local real, documentada
   (incluido modo avión/desconexión).

## 9. Decisiones pendientes del propietario

1. **¿Se autoriza trabajo en Core** para un listener LAN autenticado con
   TLS, y en qué repositorio/commit se basa? Sin esto, M2 no puede
   incluir chat real.
2. **Mecanismo de confianza inicial**: mDNS + verificación de huella,
   entrada manual, o pareado QR (este último sugiere adelantar parte de
   M6). ¿Qué se acepta como mínimo para M2?
3. **Modelo de credenciales**: token por dispositivo con scopes y
   revocación, expiración, y qué rutas quedan fuera de alcance.
4. **TLS**: ¿certificado autofirmado con verificación por huella, o se
   exige una PKI local? ¿Se acepta HTTP en un intermedio experimental
   (no recomendado)?
5. **Perfil de Core soportado**: ¿M2 apunta solo a perfiles observados
   GGUF ya acreditados o también a rutas más simples (`/v1/run`)?
6. **Base oficial de Desktop/Core-IPC**: ¿qué commit/checkout es la
   referencia, dada la presencia de cambios sin confirmar?

## 10. Limitaciones de esta investigación

- Solo lectura: no se ejecutaron servidores, clientes ni pruebas de
  red; no se verificó en vivo ninguna ruta HTTP.
- Dos repositorios hermanos con árboles sucios; las conclusiones
  describen el estado inspeccionado el 2026-12-24.
- No se consultaron credenciales, configuraciones personales ni
  documentación externa no presente en los repositorios.
- Los hallazgos sobre «no existe» son negativos acotados a las búsquedas
  realizadas sobre los repositorios indicados; no prueban la inexistencia
  absoluta en ramas no inspeccionadas.
