# Arquitectura — CastleArq Mobile

[M3 cerrada el 2026-12-27](../reports/M3-CLOSE.md) para el perfil físico
Android 16. La interfaz del [chat de M1](M1-CHAT-ARCHITECTURE.md) ofrece
demostración local y chat real. [LAN v1](../reports/M2-CLOSE.md) conserva
las cuatro operaciones de conectividad. LAN v2 añade identidad individual
e inferencia remota.

## Principios

- Mobile arranca en demostración local. Solo la selección explícita del
  modo real permite enviar mensajes a Core. El modelo y el contexto
  remoto residen en la workstation.
- El transporte, los contratos y el almacenamiento pertenecen a
  infraestructura. El controlador coordina las operaciones y la
  presentación muestra su estado.
- Cada dependencia requiere una justificación concreta.

## Estructura actual

```text
lib/
  main.dart                           runApp
  src/app.dart                        MaterialApp; posee el ThemeController
  src/features/chat/
    domain/                           Conversation, Message, InferenceProvider, SessionInferenceProvider
    application/                      ChatController y RemoteInferenceProvider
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
- La demostración utiliza `MockInferenceProvider` con respuestas simuladas
  y deterministas. M3 reutiliza el controlador y la pantalla del chat.
- Apariencia sistema/claro/oscuro mantenida solo en memoria.
- La navegación se hace con widgets y `Navigator`; no hay router.
- Las conversaciones se mantienen en memoria. La demostración funciona sin red.

## Decisiones candidatas (no adoptadas)

| Área | Candidata | Cuándo evaluarla |
|---|---|---|
| Gestión de estado | Riverpod | Si `ChangeNotifier` deja de ser suficiente |
| Navegación | GoRouter | Si la navegación lo requiere |
| Persistencia | SQLite / Drift | M4 (historial de conversaciones) |

La única dependencia Dart directa fuera del SDK es
`material_ui: ^1.14.0` (resuelta a 1.14.0), añadida en M0 porque en
Flutter 3.50.3 `package:flutter/material.dart` está deprecado en el
SDK y la plantilla oficial usa `material_ui`.

## Conectividad de M2 e identidad de M3

`ChatScreen` conserva un `PairingController`. El banner y Workstation
observan la misma etapa. El controlador de vinculación gestiona la
credencial y expone `remote` para el chat real.

1. **Confianza inicial.** CameraX y ZXing leen un QR de un uso. El usuario
   coteja dirección, puerto y huella completa con la consola. Android
   valida la CA y su SHA-256. El propietario compara los ocho dígitos
   y la huella antes de aprobar en Core.
2. **Transporte.** `LanClient` valida los esquemas. El canal nativo limita
   el destino a la subred privada activa. Cada petición usa TLS 1.3,
   HTTP/1.1 y una única raíz de confianza. Se verifican la cadena,
   la vigencia, los usos y el SAN de la IP. Una nueva hoja puede ser
   válida bajo la misma CA. Un cambio de raíz detiene la conexión.
3. **Registro.** Tras el alta se cifra el registro provisional con
   AES-256-GCM y una clave de Android Keystore. Se activa al obtener
   acceso mediante la credencial de dispositivo. Solo persiste el registro
   protegido en el directorio privado excluido de copias. El acceso breve
   permanece en memoria. Al leer el canal, Dart trabaja en una copia
   mutable y la limpia en `finally`.
4. **Disponibilidad.** Una vinculación activada permite revalidar al
   arrancar. `Availability` exige estado `ready` y capacidades coherentes
   con el mismo acceso. «Conectada» refleja la última comprobación.
   El controlador revalida en primer plano al recuperar la red o volver
   a la app. No hay sondeo continuo ni avisos remotos de revocación.
5. **Recuperación.** La revalidación de las lecturas admite una renovación
   acotada. Un 429 obliga a respetar la espera de Core. Si falla la
   autenticación, el vínculo queda en revisión. La desvinculación elimina
   las claves propias y el registro local. El propietario revoca en Core.

En [LAN v2](../reports/M3-01.md) el alta añade una clave EC P-256 de firma
en Android Keystore. Bouncy Castle 1.86 se usa para la CSR PKCS #10. Se
coteja también el SHA-256 de la clave pública del dispositivo. Mobile verifica
que la hoja emitida por Core corresponde a esa clave. Desde la activación,
cada intercambio exige mTLS 1.3 con la hoja exacta y el token correspondiente.
El acceso v2 no se degrada a v1. Cambiar de versión exige una nueva alta.

## Conversación remota de M3

`ChatController` conserva por separado la demostración y los turnos reales
confirmados. `RemoteInferenceProvider` implementa `SessionInferenceProvider`
y gestiona una sesión con un único turno en curso. Las
[seis operaciones de inferencia](../reports/M3-02.md) usan LAN v2.

1. **Descubrir y abrir.** `RemotePanel` muestra las ofertas que Core publica
   para el dispositivo. El cliente abre la oferta seleccionada con los nueve
   permisos requeridos y aplica los límites de la sesión. El presupuesto
   por respuesta empieza en 32 tokens o el máximo admitido si es menor.
   Core calcula el uso de contexto con el historial. Mobile envía solo el
   mensaje nuevo y los parámetros del turno. El historial remoto visible
   se reinicia cuando se confirma una nueva apertura.
2. **Generar y confirmar.** Android entrega fragmentos con acuse local.
   Dart separa el encuadre HTTP de los eventos SSE y verifica identidad
   del turno, secuencia, contador y evento terminal. El borrador actualiza
   su burbuja por separado. Solo tras la confirmación y el fin válido de
   HTTP se añade una vez la pareja de mensaje y respuesta.
3. **Detener y cerrar.** Un segundo intercambio mTLS permite cancelar
   durante la espera o la generación. Un 202 deja la operación pendiente.
   La respuesta de control o la consulta posterior debe confirmar la
   cancelación y el cierre. El cierre explícito requiere un 204 sin cuerpo.
   Si se pierde el acuse, se comprueba el estado. Cerrar el lector o perder
   la sesión no acredita que el motor esté libre.
4. **Recuperar.** Tras un corte se descarta el borrador y se consulta la
   sesión con el mismo acceso cuando es posible. Ante un estado incompatible
   o una respuesta confirmada sin texto verificable se informa de pérdida
   de contexto. No se reenvía el mensaje ni se reconstruye la respuesta.
   Renovar el acceso invalida las sesiones asociadas. Al suspender la app
   se intenta cancelar o cerrar. Al volver se revalida el vínculo. Core
   aplica vencimiento e inactividad sin depender de que Android avise al salir.

La [campaña integrada](../reports/M3-03.md) documenta la apertura, los
tres turnos, la cancelación, la interrupción y la liberación física.
El alcance no incluye persistencia del historial ni acceso desde Internet.
