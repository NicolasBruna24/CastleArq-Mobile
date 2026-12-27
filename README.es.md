# CastleArq Mobile

> **Experimental / pre-alpha.** [M3 cerrada](docs/reports/M3-CLOSE.md)
> el 27 de diciembre de 2026. Se validó el chat real en un teléfono
> Android 16 (API 36) por Wi-Fi en una LAN privada.

CastleArq Mobile es el cliente Android de CastleArq. Empieza en
**Demostración local**, con respuestas simuladas en el teléfono.
Si eliges **Chat real**, Mobile envía cada mensaje a CastleArq Core
por LAN v2. El modelo se ejecuta en la workstation y mantiene el
contexto mientras la sesión siga vigente. La distribución pública de
Core compatible con este flujo está pendiente.

El ecosistema prioriza Intel. Mobile no requiere hardware Intel.

## Capturas

En M3, el tercer turno pasó de respuesta provisional a confirmada.
El panel de la segunda captura ya muestra el límite ajustado para la
siguiente prueba.

<p align="center">
  <img src="docs/reports/M3-03/turno-provisional.png" width="220" alt="Chat real con el mensaje pendiente y la respuesta provisional mientras llega texto">
  <img src="docs/reports/M3-03/turno-confirmado.png" width="220" alt="Respuesta confirmada por Core y tres turnos completados">
</p>

Las capturas históricas de M1 muestran la **demostración local** y la
apariencia en el mismo dispositivo.

<p align="center">
  <img src="docs/screenshots/chat-empty.png" width="220" alt="Chat vacío en modo demostración local, workstation desconectada">
  <img src="docs/screenshots/chat-simulated-reply.png" width="220" alt="Chat con una respuesta simulada etiquetada">
  <img src="docs/screenshots/chat-light.png" width="220" alt="Chat en tema claro">
</p>
<p align="center">
  <img src="docs/screenshots/chat-dark.png" width="220" alt="Chat en tema oscuro">
  <img src="docs/screenshots/workstation.png" width="220" alt="Pantalla Workstation, desconectada, acción de conexión deshabilitada">
  <img src="docs/screenshots/appearance.png" width="220" alt="Pantalla Apariencia con temas Sistema, Claro y Oscuro">
</p>

## Conexión con la workstation

1. Con el teléfono y la workstation en la misma red Wi-Fi privada, abre
   **Workstation**. Pide al propietario una invitación de un uso de LAN v2.
   LAN v1 solo admite vinculación, autenticación y consultas de estado y
   permisos. Para pasar a v2 hay que desvincular y repetir el alta.
2. Toca **Conectar una workstation** y escanea el QR. Compara la IP, el
   puerto y la huella SHA-256 completa de la CA con la consola de Core.
3. Antes de aprobar, coteja en ambas pantallas el código de ocho cifras,
   la huella de la CA y, en v2, la de la clave pública del teléfono.
   Cancela si algún dato difiere.
4. El dispositivo empieza sin permisos. El propietario concede
   `status.read` y `capabilities.read` para las comprobaciones básicas.
   Para conversar también debe conceder los permisos de inferencia,
   habilitarla y publicar un modelo admitido para el teléfono.
   Toca **Actualizar estado**.

La app se comunica directamente con Core. CastleArq Desktop es un cliente
independiente. **Desvincular** elimina la credencial local. Para revocar
el acceso, el propietario debe retirar el dispositivo en Core.

## Conversar con un modelo

En **Modo de chat**, elige **Chat real**. Revisa los límites del modelo
publicado y toca **Abrir sesión**. Cuando esté lista, puedes ajustar
el máximo de tokens por respuesta. Cada turno muestra el texto según
llega y solo se incorpora a la conversación cuando queda confirmado.

Usa **Detener** para cancelar. Si la detención queda pendiente, pulsa
**Comprobar estado**. Tras un corte de Wi-Fi, recupera la conexión y
comprueba la sesión antes de enviar otro mensaje. Mobile no reenvía
mensajes ni inventa respuestas perdidas. Usa **Cerrar sesión** para
liberar el motor antes de cambiar de modelo o volver a la demostración.
Si el cierre queda sin confirmar, revisa el estado en Core.

## Hitos cerrados

- M0 estableció la base del proyecto el 2026-12-22.
- [M1](docs/reports/M1-CLOSE.md) validó el chat local el 2026-12-24.
  El error y reintento del chat tienen cobertura automatizada.
- [M2](docs/reports/M2-04.md) validó el vínculo con Core 0.11.0 en un
  teléfono Android 16, incluida la recuperación tras reinicios, la pérdida
  de Wi-Fi y la revocación.
- [M3](docs/reports/M3-CLOSE.md) validó tres turnos en una misma sesión,
  respuestas incrementales, cancelación, recuperación de Wi-Fi y liberación del motor.

## Funcionalidades implementadas

- Demostración con respuestas simuladas en español e indicador de espera.
  Un fallo del chat real nunca activa la simulación.
- Vinculación por QR con LAN v1 y v2 sobre TLS 1.3. Cada alta v2 usa
  una clave individual en Android Keystore y un certificado de cliente
  para mTLS 1.3 desde la activación.
- Catálogo autorizado de Core, sesiones, respuestas incrementales,
  cancelación y recuperación ante interrupciones.
- Pantalla secundaria de Workstation y pantalla de Apariencia.
- Temas de apariencia: Sistema / Claro / Oscuro, solo **en memoria**
  (al reiniciar la app vuelve a Sistema).
- Diseño responsive validado a 320×568 y 412×915, incluido escalado
  de texto hasta 2.0 en pruebas automatizadas.
- Las conversaciones se mantienen separadas en memoria.

## Fases futuras

La persistencia del historial sigue pendiente. Consulta la
[hoja de ruta pública](docs/PUBLIC-ROADMAP.md) y el [plan de fases](docs/roadmap/ROADMAP.md).

## Arquitectura

Flutter feature-first:

```text
lib/
  main.dart                            Punto de entrada
  src/app.dart                         MaterialApp, posee ThemeController
  src/features/chat/                   Dominio, controlador, proveedores de chat e interfaz
  src/features/home/                   Pantalla Workstation y estado
  src/features/settings/               Controlador de tema y pantalla de apariencia
  src/features/workstation/            Vinculación, conexión y permisos LAN
test/                                  Pruebas de Flutter y JVM local
```

`ChatController` usa `MockInferenceProvider` en la demostración y
`PairingController.remote` en el chat real. Consulta el
[resumen de arquitectura](docs/architecture/OVERVIEW.md).

## Requisitos y compilación

- Android 10 (API 29) es el mínimo declarado. El QR requiere cámara trasera.
- Flutter `>=3.50.3` (Dart `^3.14.3`), Android SDK con
  `platform-tools`, JDK 17.
- Verificado con Flutter 3.50.3 / Dart 3.14.3.

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

O `scripts/bootstrap.sh` (doctor, pub get, formato, analyze, tests,
APK debug). Detalles completos: `docs/BUILDING.md`.

## Limitaciones conocidas

- Solo se admite una vinculación. El estado refleja la última comprobación
  autenticada. Si Core se detiene sin cambiar la red, usa **Actualizar estado**.
- El [perfil probado](docs/reports/M3-03.md) fue Android 16, Core 0.11.0,
  Intel Arc Pro B70, Qwen 3.8 27B Q4_K_M, llama.cpp build 10666,
  Vulkan y 16 384 tokens de contexto. Solo se admiten perfiles autorizados
  por Core. Faltan pruebas en API 29 y en otras configuraciones.
- Abrir una sesión llevó unos 38 s y el primer fragmento tardó unos 34 s
  desde el envío. Queda por medir la causa de la latencia.
- Renovar el acceso invalida las sesiones anteriores. Los temas y las
  conversaciones se pierden al reiniciar la app.
- No hay acceso desde Internet ni encendido o apagado remoto. La publicación
  en Google Play sigue pendiente. Consulta la [política de seguridad](SECURITY.md).

## Licencia

La aplicación se distribuye bajo Apache License 2.0. Consulta [LICENSE](LICENSE).
Las dependencias conservan sus licencias. [M3-01](docs/reports/M3-01.md)
documenta el uso de Bouncy Castle y su aviso MIT.

## Contribuir

Ver `CONTRIBUTING.md`. Informes de seguridad: ver `SECURITY.md`.

Versión en inglés: `README.md`.
