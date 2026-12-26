# M2-CLOSE — Secure Workstation Connectivity

**M2-CLOSED · 26 de diciembre de 2026.** CastleArq Mobile validó la
conectividad segura con Core 0.11.0 en un teléfono Android 16 por Wi-Fi
real con TLS 1.3. El propietario autorizó el cierre tras el PASS de
[M2-04](M2-04.md). El chat conserva la demostración local, incluso cuando
la workstation figura conectada. No hay inferencia remota ni acceso desde
Internet.

## Alcance y decisiones

La referencia de interoperabilidad es `docs/CORE-LAN-MOBILE-CONTRACT.md`
de CastleArq Core `d73bf4f`. [M2-DISCOVERY](M2-DISCOVERY.md) conserva la
investigación anterior al contrato. El diseño final incorporó la cámara,
el QR y el almacenamiento seguro en M2. Se descartaron para esta fase el
descubrimiento mDNS, la sonda nativa `/health` y el envío de chat a Core.

| Operación autorizada | Función |
|---|---|
| `POST /lan/v1/pairings` | Presentar la invitación de un uso y esperar la aprobación presencial. |
| `POST /lan/v1/connections` | Activar la credencial del dispositivo u obtener un nuevo acceso temporal. |
| `GET /lan/v1/status` | Comprobar identidad, versión y disponibilidad con `status.read`. |
| `GET /lan/v1/capabilities` | Consultar permisos, límites y vencimiento con `capabilities.read`. |

El propietario gestiona permisos y revocación en Core. Un vínculo
guardado permite iniciar la comprobación. Para mostrar «Conectada» se
requieren ambas lecturas válidas con el mismo acceso vigente.

## Evidencia consolidada

| Garantía | Pruebas automatizadas | Verificación física en M2-04 |
|---|---|---|
| HTTPS e identidad | [M2-01](M2-01.md) comprobó en JVM con TLS real la CA exclusiva, huella SHA-256, cadena, fechas, usos, SAN IP, rotación de hoja y rechazo de TLS 1.2 y HTTP claro. | Mobile completó el intercambio por Wi-Fi con TLS 1.3. Se verificó el par TCP y se recuperó la conexión tras reiniciar Core con la misma CA. |
| Alta presencial | [M2-02](M2-02.md) cubrió validación del sobre, caducidad, cancelación y activación con dobles de prueba. ZXing decodificó una imagen sintética en JVM. | El propietario concedió cámara, escaneó el QR, cotejó la identidad y el código de ocho cifras y aprobó el teléfono. |
| Custodia y persistencia | La JVM comprobó AES-256-GCM con claves efímeras y rechazo de alteraciones. Flutter cubrió fallos de almacenamiento y el búfer inmutable. | Android Keystore protegió el registro privado. El APK corregido recuperó el vínculo del primer APK y se autenticó tras un arranque en frío sin nueva invitación. |
| Autenticación y permisos | [M2-03](M2-03.md) cubrió 401, 403, 429, permisos parciales, límites y reintentos acotados. | Se observaron ambas lecturas denegadas y, después de la concesión local y recuperación, ambas autorizadas con límites de 30 por minuto y 2 simultáneas. |
| Renovación y recuperación | Flutter simuló vencimiento natural con temporizadores acelerados, pérdida de red, reanudación y cancelación de operaciones. | Core invalidó el acceso con `DISCONNECT`. Al volver del segundo plano, el mismo proceso obtuvo un acceso nuevo. Al apagar y reactivar Wi-Fi, la interfaz pasó de «No disponible» a «Conectada» automáticamente. |
| Revocación y borrado | Flutter comprobó el estado de revisión ante 401 y la eliminación local explícita. | Core retiró el dispositivo. Mobile pidió revisar la autenticación y conservó el registro hasta la desvinculación. Los archivos desaparecieron. Tras otro reinicio, el registro de Core seguía vacío y no se observaron conexiones nuevas durante diez segundos. |
| Demostración | Una prueba de chat verificó que enviar un mensaje no genera solicitudes LAN. | El propietario verificó la etiqueta de demostración y el aviso de respuestas simuladas. Las conversaciones permanecen en memoria. |

Los estados HTTP físicos se deducen del contrato, de las validaciones del
cliente, de la consola de Core y de la interfaz observada. No se capturaron
tokens ni tráfico descifrado. Las pruebas negativas de certificados se
realizaron en loopback.

## Corrección verificada y resultados

La primera actualización permitió el alta. Al releer el vínculo, el
intento de sobrescribir la respuesta inmutable del motor ocultaba el
resultado válido y mostraba un error de almacenamiento. La reproducción
focalizada falló antes del cambio y pasó después. La prueba permanente
devuelve una respuesta inmutable mediante el códec de Flutter y comprueba
el estado activado y la identidad del dispositivo de prueba.

Con autorización se limitó la corrección a `AndroidPairingPlatform.read`.
Dart decodifica una copia mutable y la sobrescribe en `finally`. Se
conservan las validaciones, el cifrado, el control de acceso al almacén y
la exclusión de copias de seguridad. No se añadieron salidas de datos,
registros de secretos ni persistencia en claro. El motor administra el
búfer original. No se garantiza el borrado inmediato de todas las copias
en memoria ni el respaldo por hardware de la clave.

| Evidencia previa | Resultado acreditado |
|---|---|
| M2-04, después de la corrección | `flutter analyze --no-pub` sin incidencias, 93 pruebas Flutter aprobadas y APK debug compilado, actualizado y verificado en el teléfono. |
| M2-03, clases nativas sin cambios en M2-04 | 22 casos TLS y 9 comprobaciones JVM de cifrado y QR aprobados. Android Lint con 0 errores y 6 avisos revisados, cinco de versiones y uno de recursos. |

SHA-256 del APK corregido comprobado durante el cierre y coincidente con
el instalado en M2-04, `18bb1b5b5a74085a0e31b7eb5b57f560a287d30e66cf0863a380a6714dddfbb3`.
El cierre utilizó la evidencia existente sin repetir suites ni campañas.

## Límites y condiciones para fases futuras

- Android 10 (API 29) es el mínimo declarado. La campaña se limitó a un
  teléfono Android 16 (API 36), una red Wi-Fi y dos APK debug sucesivos.
  No se validaron físicamente todas las versiones compatibles.
- No se esperaron físicamente los 900 segundos de vida máxima del acceso.
  Se verificó la renovación física por invalidación y el vencimiento
  natural mediante simulación. La interfaz refleja la última comprobación
  autenticada. Un cambio en Core puede pasar inadvertido hasta revalidar.
- Una copia de un token Bearer vigente permite actuar dentro de su alcance.
  Antes de habilitar inferencia remota se requiere evaluar mTLS o prueba
  de posesión y disponer de un contrato de Core que autorice esa función.
  M2 no implementa ninguno de esos mecanismos ni expone las rutas nativas.

## Limpieza y trazabilidad

[M2-04](M2-04.md) documenta la revocación, el registro vacío y el borrado
local. Se cerraron HTTPS, Core y el servidor ADB de la campaña. La
verificación final confirmó los puertos libres y la retirada de la
identidad, el llavero, el bus privado y el entorno temporal. Se preservó
el llavero personal. Mobile quedó instalado y desvinculado.

| Hito | Commit local |
|---|---|
| Transporte | `6936182` |
| Emparejamiento y custodia | `c547356` |
| Experiencia de conexión y HEAD inicial del cierre | `5f3ff8911eb3771fecac78959859136b401dbaa8` |
| Corrección y regresión de M2-04 | `f0a6e41c790bc0e8f7a88c418993cca40ed6ec8f` |

Se revisaron los 45 archivos del cambio acumulado de M2. Se retiraron
tres rutas personales de la investigación histórica. Los UUID de prueba
eran sintéticos y las cadenas largas revisadas correspondían a rutas de
código, documentación y hashes. No se detectaron secretos, invitaciones
activas, identificadores privados ni evidencias privadas en la selección.
Pasaron `git diff --check` y la verificación de 53 enlaces locales.

El commit documental que contiene este informe consolida M2-04 y la
referencia histórica M2-DISCOVERY, con las rutas personales retiradas.
Actualiza ambos README, las hojas de ruta, arquitectura, compilación,
seguridad e instrucciones de colaboración. Sin cambios adicionales de
producción, dependencias o versiones. Sin push. M3 y la preparación de
Google Play no se han iniciado. La siguiente fase requiere autorización
expresa.
