# M3-01-PHYSICAL · Validación integrada de mTLS

**PASS funcional en Android 16, API 36 · 27 de diciembre de 2026.**
El APK de [M3-01](M3-01.md) completó el alta presencial v2, la activación
por mTLS 1.3, las lecturas y la recuperación con Core real. Pasó la
regresión breve de v1. **API 29 sigue pendiente** antes de publicar.
El resultado se limita al perfil probado. No se inició M3-02.

## Base, artefacto y revisión focalizada

| Componente | Evidencia |
|---|---|
| Mobile 0.1.0+1 | Rama `main`, HEAD inicial y final `5c82144115792c804285d5d3f2807f5547e29df2`, cinco commits por delante de `origin/main`. Los cambios M3-01 estaban pendientes de commit. |
| Core 0.11.0 | Rama `feature/ipc-v1`, HEAD `376e3eb9245654dc2d649c31927a19a570373193`. Lectura y ejecución sin modificar el checkout. |
| APK integrado | `build/app/outputs/flutter-apk/app-debug.apk`, SHA-256 `5b496835f7077d88d3b1f4bdb793204aa397aa5317b7ce65581e05b90086fbd6`. |
| Teléfono | Un único 23090RA98G físico, Android 16, API 36, arm64-v8a. ADB 37.0.3 por USB con servidor privado en socket Unix. Wi-Fi directa en la misma subred privada /24. |
| Instalación anterior | SHA-256 `18bb1b5b5a74085a0e31b7eb5b57f560a287d30e66cf0863a380a6714dddfbb3`, coincide con [M2-04](M2-04.md). Sin registro de vínculo antes de la actualización. |

Se consultaron M3-01, [M2-CLOSE](M2-CLOSE.md), M2-04 y los documentos
`CORE-LAN-MOBILE-V2-CONTRACT.md` y `CORE-LAN-INFERENCE-04.md` de Core.
Se revisaron los 19 archivos modificados y 7 nuevos de M3-01. Las búsquedas
de secretos, credenciales literales, direcciones y rutas personales no
detectaron datos reales en el cambio. Los valores largos revisados
corresponden a un hash de artefacto y a un import de prueba.
`git diff --check` y `git diff --cached --check` pasaron. La huella conjunta
del contenido de esos 26 archivos coincidió antes y después de la campaña.

El APK coincide con el hash registrado en M3-01. Ninguna fuente modificada
de producción era posterior al artefacto. El SHA-256 de
`assets/flutter_assets/kernel_blob.bin` coincidió con el intermedio Flutter
debug. Se verificaron las llamadas nativas en el DEX de aplicación mediante
`dexdump -d`. Se preservan la lectura de registros v1 sin alias EC, el
despacho por versión y `MockInferenceProvider`. La instalación inicial
estaba desvinculada, por lo que la lectura de un registro histórico v1
sigue respaldada por las pruebas de M3-01. La regresión física usó alta nueva.
No se repitieron suites completas ni se recompiló el APK.

### Dos avisos adicionales de Android Lint

Se contrastó el resultado previo de 0 errores y 8 avisos con los 6 avisos de M2.

- `NewerVersionAvailable` anuncia bcpkix 1.87. Se conserva la versión 1.86
  autorizada junto con bcutil y bcprov 1.86. Sin dependencias nuevas de proyecto.
- `TrustAllX509TrustManager` apunta a `org.bouncycastle.est.jcajce.JcaJceUtils$1`
  en bcpkix. `javap -c` confirmó que su método `checkServerTrusted` retorna
  sin validar. Se revisaron las referencias en fuentes y en el DEX de Mobile.
  El código de aplicación no referencia EST. Las llamadas a BC construyen
  y firman la CSR. `LanTls` crea un almacén en memoria con la CA cotejada,
  inicializa `TrustManagerFactory` con ese almacén y pasa sus gestores al
  contexto TLS. Las rutas de Mobile no instancian, seleccionan ni utilizan
  el gestor de EST. Sin supresiones ni cambios de proveedor.

## Autorización y aislamiento

Antes de instalar o activar la escucha se comunicaron ambos HEAD y estados,
hash, teléfono, coincidencia de firmante, comando de actualización, interfaz,
dirección, puerto, inicio de Core y limpieza. El propietario autorizó
expresamente la actualización con `-r`, la campaña v2 y v1 y el reinicio.

- `pm path`, `dumpsys package`, `aapt dump badging` y
  `apksigner verify --print-certs` confirmaron paquete y mismo SHA-256 del
  certificado firmante. `adb -L localfilesystem:<socket> -d install -r <apk>`
  devolvió `Success`. Se conservó la fecha de primera instalación y el
  hash del APK instalado coincidió con el candidato. `am start -W` devolvió
  `Status: ok` y `COLD`. Sin desinstalación ni borrado de datos.
- Faltaban h11 y SecretStorage. Se recreó con `uv` el entorno temporal
  de extras LAN declarados por Core, con las versiones usadas en M2-04
  de cryptography, h11, SecretStorage y jeepney. El aislamiento bloqueó
  inicialmente DNS, netlink y USB. Los controles se completaron con acceso
  al anfitrión. No se instaló software global.
- Se reutilizaron `tools.lan04`, `lan04_android` y `lan04_station` desde
  un controlador desechable. Antes de aprovisionar, se comprobaron HOME
  y XDG privados, directorio en tmpfs 0700, D-Bus privado sin activación
  y PID del GNOME Keyring aislado como propietario de Secret Service.
  `lan provision` y `lan fingerprint` en procesos distintos confirmaron
  la misma raíz, directorio 0700 y CA 0600.
- Se ejecutó en PTY privado el equivalente a
  `python -B -m castlearq.main lan serve --identity-dir <temporal> --interface <wifi> --host <ipv4> --port <puerto>`
  con `ENABLE`. Se verificó ausencia de escucha previa y un único socket
  HTTPS de Core en el destino validado en ambos arranques. Se observó
  un desfase de dos segundos y se esperó la vigencia sin cambiar relojes.
  Sin Core unificado, inferencia, modelos, llama-server, túneles, cambios
  de firewall ni de router.

## Resultados físicos

| Prueba | Resultado observado |
|---|---|
| Alta v2 presencial | QR en memoria mostrado por GTK. Tras el escaneo con Mobile, Core admitió la CSR y el par TCP coincidió con la dirección WLAN del teléfono. El propietario confirmó en la ventana privada el cotejo de código, CA y SPKI. |
| Clave y certificado | El APK usa Android Keystore EC P-256 con SHA-256 y NONE autorizados, y CSR PKCS #10 con SHA256withECDSA. Core verificó la solicitud y Mobile aceptó la hoja antes de guardar y activar. El éxito requiere correspondencia con la clave del alias. |
| Activación v2 | `LIST` mostró v2 conectado sin permisos. Mobile indicó «Vínculo LAN v2», «Permisos insuficientes» y dos «Sin permiso». Archivo privado 0600 de 1542 bytes. |
| Permisos | `SET <id> status.read capabilities.read` invalidó el acceso. Tras volver desde Inicio en el mismo proceso, Core indicó conexión con ambas concesiones. Mobile mostró «Conectada» y «Autorizado» en ambas lecturas. |
| Arranque en frío | `am force-stop` solo de Mobile y `am start -W` produjeron `COLD` con PID nuevo. Mobile recuperó «Conectada» sin QR. El registro protegido siguió presente. |
| Reinicio de Core | El proceso terminó normalmente y se abrió otro con la misma CA. V2 persistió desconectado con sus dos permisos. Al reanudar Mobile, el mismo proceso recuperó «Conectada» y Core confirmó el acceso. |
| Wi-Fi | La ruta WLAN dejó de estar disponible y Mobile mostró «No disponible». Al regresar la ruta volvió a «Conectada» sin reintento desde el controlador. Core confirmó conexión v2. |
| Renovación | `DISCONNECT <id>` dejó v2 desconectado. La reanudación `HOT` con el mismo PID recuperó el acceso y las lecturas. Se probó invalidación explícita. No se esperó el vencimiento natural de 900 segundos. |
| Revocación | `REVOKE <id>` vació el registro de Core. Tras revalidar, Mobile mostró «Autenticación requerida». Conservó el registro local en revisión, 0600 de 1539 bytes. |
| Baja local v2 | Tras la confirmación en el teléfono se observó «Credencial eliminada de este teléfono», «Desconectado» y ausencia del archivo. El código de baja comprueba la eliminación de los alias EC propios enumerados, de la clave AES y del archivo antes de confirmar. |
| Regresión v1 | Segunda invitación y cotejo presencial de código y CA, sin CSR. Core confirmó v1 conectado sin permisos y Mobile distinguió «Vínculo LAN v1». Registro 0600 de 875 bytes. Tras conceder las dos lecturas y reanudar, ambas aparecieron autorizadas. Se revocó y desvinculó. |
| Demostración | Se observaron «Modo demostración local» y «Respuestas simuladas» incluso con v2 conectada. La pantalla de v1 conservó la indicación de demostración. Sin envío de chat a Core. |

### Evidencia y límites

La activación y las lecturas v2 acreditan autenticación de cliente por
controles que ambos extremos ejecutan obligatoriamente. Mobile exige
TLS 1.3 y comprueba la hoja local antes de escribir HTTP. En Core,
`listener.py` obtiene el DER de la hoja del socket y calcula su SHA-256.
`http.py` rechaza reanudación v2, exige hoja salvo en el alta y pasa la
huella a las operaciones de conexión y lectura. `Device.matches` exige
la versión y la huella exacta para ambos tokens. La activación registrada
y las dos lecturas autorizadas con el mismo acceso requieren esas
comprobaciones. En v1 Core rechaza la presencia de hoja de cliente.

Se cotejaron estados de consola, sockets, cambios de proceso, etiquetas de
Mobile filtradas en memoria y metadatos del registro. No se capturaron
tráfico descifrado, claves privadas, tokens ni imágenes de pantalla.
Los códigos HTTP y el uso de la ruta Keystore/Conscrypt se deducen del
artefacto y de las condiciones de éxito. No se instrumentó el proveedor,
no se enumeraron claves desde otra app ni se acreditó respaldo TEE o
StrongBox. La retirada de alias se fundamenta en las poscondiciones de
la baja del APK y la desaparición del registro.

## Incidencias, limpieza y Git

No se observó un defecto de producción. El teléfono rechazó
`input keyevent KEYCODE_HOME` por falta de permiso de inyección. Se usó
la actividad estándar de Inicio con `am start`, sin cambiar permisos.
El auxiliar de ruta esperaba éxito de `ip route get` incluso durante el
corte. Una comprobación USB separada confirmó la ausencia y el retorno
de WLAN junto con los estados correspondientes de Mobile.

Se revocaron los vínculos temporales individualmente. El cierre ejecutó
`CANCEL`, `REVOKE ALL CONFIRM` y `LIST` en la identidad aislada y confirmó
registro vacío. Core terminó normalmente. Se retiraron la identidad,
el bus y GNOME Keyring privados, ADB temporal, su clave, los auxiliares,
la copia de comparación del APK y el entorno desechable. `ss` confirmó
libres los puertos 18443, 5037, 8000 y 8080. No quedaron procesos de
campaña. Coincidieron nombres, inodos, tamaños y tiempos de modificación
del llavero personal antes y después. El control fue de aislamiento y
metadatos, sin acceso al contenido de secretos personales.

Mobile quedó instalado y en ejecución, desconectado, sin registro ni
archivos auxiliares de escritura atómica. El APK mantiene minSdk 29 y
targetSdk 36. Solo se encontró un AVD API 37. Sin instalación de emuladores
ni validación de API 29. El PASS de Android 16 no acredita todas las
versiones de Android.

Git final de Mobile con 19 modificaciones y 8 archivos sin seguimiento,
incluido este único informe nuevo de la campaña. Sin cambios preparados,
commit ni push. Core conserva su HEAD y las ocho entradas previas sin
seguimiento, sin cambios en archivos seguidos. Desktop quedó intacto.
La confirmación de M3-01 y el inicio de M3-02 requieren autorización expresa.
