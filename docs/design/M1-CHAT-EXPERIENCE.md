# Diseño funcional y visual — M1 Chat Experience

> Estado: **consolidado en M1-ARCH (2026-12-22), no implementado**.
> Baseline: `main` @ `8e2af7d` (M0 cerrada). Informe:
> `docs/reports/M1-ARCH.md`; contratos:
> `docs/architecture/M1-CHAT-ARCHITECTURE.md`.
> Este documento no modifica código, dependencias ni el roadmap oficial.
> Distinción usada: **[EXISTENTE]** = verificado en M0; **[AUTORIZADO]** =
> decisión consolidada en M1-ARCH; **[RESERVADO]** = M2 o posterior.

## 1. Alcance y principios

M1 diseña y prepara la experiencia de chat. **No hay conectividad ni
inferencia real en M1** [EXISTENTE]: no existe workstation vinculada, no
hay red, autenticación ni persistencia. Por tanto:

- **[AUTORIZADO]** El chat de M1 funciona con un proveedor simulado
  claramente rotulado como tal (véase
  `docs/architecture/M1-CHAT-ARCHITECTURE.md` §4). Ninguna respuesta
  simulada se presenta como salida de un modelo, de CastleArq Core ni de
  un motor de inferencia. El compositor solo está habilitado dentro de
  este modo demostración, siempre identificado en pantalla.
- **[AUTORIZADO]** El estado de conexión sigue siendo *desconectado*
  (único estado alcanzable). No se simulan conexiones, reintentos de red
  ni disponibilidad de modelos.
- **[AUTORIZADO]** Local-first / privacy-first se expresa en la UI como
  transparencia: qué se ha enviado, a quién (a nadie real: al proveedor
  simulado local), y qué está deshabilitado y por qué.
- Principios de producto aplicables: modularidad, transparencia
  operativa, accesibilidad, simplicidad, separación de responsabilidades
  y ausencia de funcionalidades engañosas.

## 2. Inventario heredado de M0 [EXISTENTE]

| Elemento | Estado en M0 |
|---|---|
| `lib/src/app.dart` | `MaterialApp`, semilla `Colors.teal`, `ThemeMode.system`, `home: HomeScreen` |
| `HomeScreen` | Pantalla inicial desconectada, botón «Conectar una workstation» deshabilitado |
| `WorkstationStatus` | Solo `disconnected`, con presentación (etiqueta, mensaje, color gris) |
| Temas | Claro/oscuro del sistema únicamente; sin selector de apariencia |
| Navegación | Una sola pantalla; sin rutas |
| Estado | `StatelessWidget`; sin gestión de estado |
| Dependencias | Solo SDK de Flutter + `material_ui: ^1.14.0` (resuelto 1.14.0) |
| Pruebas | 1 widget test de la pantalla inicial |

## 3. Pantallas y estados [PROPUESTO]

### 3.1 Entrada [AUTORIZADO en M1-ARCH]

El chat es la experiencia principal: `ChatScreen` es el `home` de
`MaterialApp`. La gestión de workstation es secundaria: `HomeScreen`
(inalterada) se abre con `Navigator.push` desde una acción del `AppBar`
del chat (sin GoRouter). Volver restaura la conversación sin pérdida
(la pantalla sigue en la pila). La apariencia se abre igualmente con
`push` desde el `AppBar` del chat.

### 3.2 Pantalla inicial sin conversaciones (estado vacío)

- Título «Chat» y banner de estado (véase §3.6).
- Ilustración textual sin recursos gráficos: icono Material y texto
  «Aún no hay conversaciones» + explicación breve de que en M1 la
  conversación vive solo durante la sesión y las respuestas son simuladas.
- El campo de composición está presente (véase §3.4), de forma que el
  primer mensaje crea la conversación sin una acción previa de «nueva
  conversación».
- No existe botón «Nueva conversación» (ni deshabilitado): el
  historial es de M4 y un control decorativo induciría a error.

### 3.3 Pantalla de conversación

- Lista vertical de mensajes en orden cronológico, con desplazamiento
  automático al último mensaje al enviar y al recibir.
- Mensajes del usuario: alineados a la derecha, fondo
  `ColorScheme.primaryContainer`, texto `onPrimaryContainer`.
- Mensajes del asistente: alineados a la izquierda, fondo
  `surfaceContainerHighest`, texto `onSurface`. Cada respuesta del
  proveedor simulado lleva etiqueta visible «Respuesta simulada» (no
  un modelo), derivada de `ChatController.isDemonstrationMode`.
- Metadatos mínimos: hora de envío (formato de 24 h, sin dependencia
  de localización nueva). Sin avatares ni fotos (sin recursos externos).
- Sin acciones por mensaje en M1 (copiar, regenerar, editar): son
  **[RESERVADO]** para fases posteriores; no se muestran controles
  decorativos deshabilitados.

### 3.4 Campo de composición

- `TextField` multilínea (mín. 1, máx. 4 líneas visibles), con
  `SafeArea` inferior para convivir con el teclado virtual.
- Botón de envío (`FilledButton.icon`, icono de flecha/envío) habilitado
  **solo** si `isDemonstrationMode && !isSending && texto con contenido`
  (vacío o solo espacios = deshabilitado). En M1 la primera condición es
  siempre `true`; el diseño deja que M2 desactive el compositor cuando
  el proveedor real no esté conectado.
- Envío también con el teclado físico (Enter) y con el botón del teclado
  virtual. Tras enviar: se limpia el campo, se mantiene el foco y se
  deshabilita el envío hasta que concluya la respuesta (envío de un
  solo vuelo: un segundo envío mientras hay uno en curso es no-op).
- Sin adjuntos, sin grabación de voz, sin selección de modelo: todo
  **[RESERVADO]** (M8, M5/M2 respectivamente).

### 3.5 Estado de espera

- Al enviar: el mensaje del usuario aparece de inmediato, el botón de
  envío se deshabilita y aparece un indicador de espera junto a la zona
  del asistente («Generando respuesta simulada…» con indicador visual
  discreto).
- El indicador es anunciable por lectores de pantalla (`Semantics`)
  y no se usa como sustituto de texto.
- La cancelación no existe en M1: el botón de detener queda fuera
  hasta M3 (streaming y cancelación) **[RESERVADO]**. Si se sale de la
  pantalla durante la espera, la respuesta tardía se descarta.

### 3.6 Estado de error

- Si el proveedor falla, el mensaje del usuario se conserva y aparece
  un banner de error con el motivo genérico («No se pudo obtener una
  respuesta. Inténtalo de nuevo.») y un botón «Reintentar» que reenvía
  el último mensaje del usuario sin duplicarlo.
- Sin códigos de error de red ni detalles técnicos expuestos: en M1 no
  hay red, y en M2+ se definirá un catálogo de errores de dominio.
- El error no borra la conversación ni marca el mensaje como enviado
  con éxito.

### 3.7 Estado de conexión con la workstation

- Banner persistente superior (bajo el `AppBar`) que reutiliza la
  presentación existente de `WorkstationStatus` [EXISTENTE]:
  «Workstation: Desconectado — Todavía no existe una workstation
  vinculada».
- En M1 el banner añade la aclaración «Chat de demostración local: las
  respuestas son simuladas y no se envían a ningún dispositivo».
- El banner no es interactivo: el botón de conexión sigue deshabilitado
  hasta M2/M6. No se muestra ningún indicador verde/«conectado».

### 3.8 Navegación básica

- `AppBar` con botón de retroceso (cuando se llega por `push`) y título
  «Chat». Sin `Drawer`, sin pestañas ni rutas secundarias en M1.
- Configuración de apariencia accesible desde un icono de ajustes en
  el `AppBar` (o desde la pantalla inicial) hacia una pantalla simple
  (§3.9). Volver restaura la conversación sin pérdida (estado en vivo).

### 3.9 Configuración de apariencia

- Pantalla «Apariencia» con tres opciones exclusivas: **Sistema**,
  **Claro**, **Oscuro** (segmented control o radio list).
- La elección cambia el tema de inmediato (ver §4). **[AUTORIZADO]**
  En M1 la elección vive solo en memoria (`ThemeController`): al
  reiniciar la app vuelve a «Sistema». La persistencia de preferencias
  queda **[RESERVADO]** para una fase posterior.

## 4. Identidad visual [PROPUESTO]

- **Material 3** mediante `material_ui` ya presente; sin assets, sin
  fuentes personalizadas (tipografía por defecto del sistema vía
  `textTheme` de `ThemeData`), sin gradientes ni ilustraciones.
- **Semilla de color**: se conserva `Colors.teal` de M0 como
  `ColorScheme.fromSeed`, generando automáticamente claro y oscuro.
  Los roles semánticos se usan sin colores hardcodeados en widgets:
  `primary`/`primaryContainer` (usuario, acciones), `surface*`
  (fondo, mensajes del asistente), `error`/`errorContainer` (errores),
  `on*` para texto según fondo. El gris de `WorkstationStatus.disconnected`
  se mantiene para el indicador de desconexión.
- **Jerarquía visual**: `AppBar` → banner de estado → lista de mensajes
  (elemento dominante) → composición anclada abajo. En el estado vacío,
  el mensaje principal ocupa el centro con espaciado amplio.
- **Espaciado**: rejilla de 8 dp; márgenes horizontales 16 dp (24 dp en
  la pantalla inicial heredada), separación vertical 8/16/24 dp,
  radio de burbuja 16 dp con extremo reducido (8 dp) en la esquina
  del remitente. Ancho de contenido máximo 640 dp centrado en pantallas
  anchas; en el teléfono, ancho completo con márgenes.
- **Tipografía**: `titleLarge`/`titleMedium` para títulos,
  `bodyLarge`/`bodyMedium` para mensajes, `bodySmall` para metadatos y
  avisos. Sin tamaños fijos en widgets: todo pasa por `textTheme` para
  respetar el escalado del sistema.
- **Componentes reutilizables** (dentro de la feature `chat`): burbuja
  de mensaje, banner de conexión, banner de error, indicador de espera,
  campo de composición, estado vacío. Ninguno conoce al proveedor ni
  persiste datos.
- **Adaptación**: `LayoutBuilder`/ancho máximo para pantallas grandes;
  `SafeArea` y `resizeToAvoidBottomInset` para el teclado virtual;
  la lista hace scroll y el compositor permanece visible; sin
  disposiciones que dependan de orientación.
- **Accesibilidad**: objetivos táctiles ≥ 48 dp, contraste según el
  `ColorScheme` generado (sin colores de texto sobre fondo sin rol
  `on*`), etiquetas `Semantics` en indicador de espera, errores y
  banner, soporte de escalado de texto, sin información codificada
  solo por color (el estado de conexión siempre incluye texto).

## 5. Wireframes textuales [PROPUESTO]

### 5.1 Pantalla inicial sin conversaciones

```text
┌─────────────────────────────────┐
│ ← Chat                    ⚙     │
├─────────────────────────────────┤
│ ⚪ Workstation: Desconectado    │
│ Chat de demostración local…     │
├─────────────────────────────────┤
│                                 │
│         [ icono de chat ]       │
│   Aún no hay conversaciones     │
│   Escribe un mensaje para       │
│   comenzar. Las respuestas      │
│   de esta fase son simuladas.   │
│                                 │
├─────────────────────────────────┤
│ [ Escribe un mensaje… ]  [ ➤ ]  │
└─────────────────────────────────┘
```

### 5.2 Conversación en curso

```text
┌─────────────────────────────────┐
│ ← Chat                    ⚙     │
├─────────────────────────────────┤
│ ⚪ Workstation: Desconectado    │
├─────────────────────────────────┤
│                      ┌────────┐ │
│                      │ Hola   │ │
│                      └────────┘ │
│ ┌────────────────────────┐      │
│ │ Respuesta simulada     │      │
│ │ (texto del proveedor)  │      │
│ └────────────────────────┘ 12:04│
│ ●●● Generando respuesta…        │
├─────────────────────────────────┤
│ [ … ]                    [ ➤ ]  │  ← envío deshabilitado
└─────────────────────────────────┘
```

### 5.3 Error y apariencia

```text
┌─────────────────────────────────┐
│ ← Chat                    ⚙     │
├─────────────────────────────────┤
│ ⚠ No se pudo obtener una        │
│   respuesta.   [ Reintentar ]   │
├─────────────────────────────────┤
│ … mensajes conservados …        │
└─────────────────────────────────┘

┌─────────────────────────────────┐
│ ← Apariencia                    │
├─────────────────────────────────┤
│ Tema                            │
│ (●) Sistema                     │
│ ( ) Claro                       │
│ ( ) Oscuro                      │
│ La elección no se guarda        │
│ tras reiniciar (M1).            │
└─────────────────────────────────┘
```

## 6. Controles: disponibles vs. deshabilitados en M1 [AUTORIZADO]

| Control | M1 | Motivo / fase |
|---|---|---|
| Enviar mensaje de texto | Disponible solo en modo demostración identificado | — |
| Esperar respuesta / reintentar | Disponible | M3 añadirá streaming y cancelación |
| Selector de tema (sistema/claro/oscuro) | Disponible, solo en memoria | Persistencia: **[RESERVADO]** |
| Nueva conversación / historial | Ausente (sin control decorativo) | M4 |
| Conectar workstation / pareado | Deshabilitado (como en M0) | M2 / M6 |
| Selector de modelo | Ausente (no se inventa ningún modelo) | M2/M5 |
| Adjuntos, voz, imágenes | Ausentes | M8 |
| Cancelar generación, regenerar | Ausentes | M3 / posterior |
| Agentes, herramientas, memoria | Ausentes | M10 / M12 |

## 7. Decisiones resueltas en M1-ARCH

1. Entrada: el chat es el `home`; la workstation es secundaria (§3.1).
2. Compositor: habilitado solo en modo demostración identificado (§3.4).
3. Gestión de estado: `ChangeNotifier` (sin Riverpod ni GoRouter).
4. Respuestas simuladas: deterministas en español, por rotación según
   la historia; errores por inyección (`failuresBeforeSuccess`), sin
   palabras clave en el compositor.
5. Apariencia: solo en memoria; al reiniciar, vuelve a «Sistema».
6. Identidad visual: teal heredada de M0, provisionalmente.
7. Conexión: se reutiliza `WorkstationStatus` sin duplicar estados.
   No quedan decisiones de diseño abiertas en M1; las restantes son
   de implementación, cubiertas por el plan definitivo.

## 8. Fuera de alcance

Conectividad, autenticación, streaming, persistencia, integración con
CastleArq Core, multimodalidad, administración de energía, agentes,
generación multimedia y memoria personal. Ninguna se simula como real.
