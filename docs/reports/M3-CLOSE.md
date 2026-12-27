# M3-CLOSE · Real Remote Inference

**M3-CLOSED · 27 de diciembre de 2026.** CastleArq Mobile 0.1.0+1
completó una conversación de tres turnos con un modelo ejecutado en la
workstation. El cierre funcional cubre **un teléfono Android 16 (API 36)**
y el perfil descrito abajo. La ejecución en Android 10 (API 29) y la
distribución pública siguen pendientes.

## Objetivo y recorrido

El objetivo original de M3 era mostrar respuestas incrementales y permitir
su cancelación. Sobre la [conectividad de M2](M2-CLOSE.md) se incorporaron
la identidad individual del teléfono, el acceso al modelo autorizado por
Core y el ciclo de vida de una sesión remota. La demostración local sigue
siendo el modo inicial. Los mensajes de demostración se quedan en el
teléfono y un fallo remoto nunca produce una respuesta simulada.

| Intervención | Resultado | Commit local |
|---|---|---|
| [M3-01](M3-01.md) | Alta v2 con clave EC P-256 en Android Keystore, CSR y certificado de cliente. Desde la activación se exige mTLS 1.3 y el token correspondiente. | `03c7eba` |
| [M3-01-PHYSICAL](M3-01-PHYSICAL.md) | Android 16 confirmó el alta, la recuperación tras reinicios y pérdida de red, la renovación tras invalidación, la revocación y la regresión v1. | Incluido en `03c7eba` |
| [M3-02](M3-02.md) | Catálogo, apertura y consulta de sesión, generación incremental, cancelación y cierre con seis operaciones LAN v2. | `9d05329` |
| [M3-03](M3-03.md) | Integración en la pantalla de chat y validación física de conversación, cancelación, recuperación, cierre y demostración. | `63af738` |

## Qué garantiza el flujo

- LAN v1 permite alta, conexión y consultas de estado y capacidades.
  Para conversar se requiere un alta v2. El propietario habilita la
  inferencia, concede los permisos y publica un modelo admitido para el
  dispositivo. «Conectada» solo acredita las lecturas del vínculo.
- En «Chat real» se elige una oferta de Core. Los turnos sucesivos usan
  la misma sesión y hay una sola generación en curso. El límite por
  respuesta es independiente de la ventana de contexto. Mobile conserva
  en memoria las conversaciones de cada modo por separado.
- El mensaje pendiente y el [texto provisional](M3-03/turno-provisional.png)
  quedan fuera del historial hasta validar la secuencia SSE, la confirmación
  de Core y el final HTTP. Entonces se incorpora la
  [pareja confirmada](M3-03/turno-confirmado.png) una sola vez.
- «Detener» usa un segundo intercambio autenticado. Un 202 significa
  detención pendiente. Ni ese estado ni cerrar el lector prueban que el
  motor esté libre. El cliente comprueba el resultado con Core y distingue
  un cierre confirmado de una liberación incierta.
- Tras una interrupción se conserva lo confirmado y se intenta conciliar
  con el mismo acceso. Mobile descarta el borrador sin reenviar el mensaje
  ni reconstruir una respuesta perdida. Renovar el acceso invalida las
  sesiones asociadas. Una nueva sesión comienza sin el contexto anterior.

## Evidencia automatizada

El cierre utiliza los resultados finales de M3-03. Las cifras de las
fases anteriores están incluidas en las regresiones cuando corresponde.
No se repitieron las suites ni la campaña física.

| Comprobación | Resultado registrado |
|---|---|
| Flutter | Análisis sin incidencias y 184 pruebas aprobadas, incluidas 12 de chat real integrado. Un caso adicional con el despachador de Core y motor de prueba pasó por separado. |
| JVM y transporte | 7 comprobaciones AES-GCM, 3 de ZXing y 22 casos TLS reales en loopback aprobados. |
| Identidad | CSR, SPKI, validación de hoja con 12 rechazos, selección de alias, mTLS incremental, limpieza e interoperabilidad con Core en memoria aprobados. |
| Android | APK debug compilado con minSdk 29 y targetSdk 36. Lint con 0 errores y 8 advertencias. [M3-01-PHYSICAL](M3-01-PHYSICAL.md) detalla el aviso de EST en bcpkix. Mobile usa Bouncy Castle 1.86 solo para la CSR. |

El SHA-256 del APK local coincidió de nuevo con el registrado para el
instalado en M3-03,
`2bb764aca00dc7bad427c60416df7a8c083a1b23473a18fd77a07bdca0bfb33a`.
Git ignora el APK.

## Perfil y resultados físicos

Redmi 23090RA98G con Android 16 arm64, Wi-Fi privada y Core 0.11.0
en `376e3eb9245654dc2d649c31927a19a570373193`. La workstation usó
**Intel Arc Pro B70**, Vulkan, llama.cpp build 10666 y Qwen 3.8 27B
Q4_K_M con **16 384 tokens de contexto**. Se comprobó la identidad PCI,
la carga de 66 de 66 capas en GPU durante la admisión y el uso de la misma
GPU por el proceso de inferencia remota. El perfil no acredita otros
dispositivos, modelos o motores.

| Prueba | Observación |
|---|---|
| Conversación | La sesión abrió en 37,465 s. Con 128 tokens por respuesta el modelo recordó la etiqueta de prueba y completó tres turnos en la misma sesión. |
| Streaming | Desde el envío hasta el primer fragmento transcurrieron 33,642 a 34,278 s. La confirmación completa tardó entre 33,753 y 35,130 s. |
| Cancelación | Durante la repetición se observó el estado pendiente a los 309 ms y la confirmación a los 13,031 s, incluida la espera humana antes de consultar. El proceso y la escucha del motor ya habían desaparecido. |
| Pérdida de Wi-Fi | El corte durante un turno, antes del primer fragmento, dejó resultado incierto. Tras restaurar Wi-Fi y conciliar, Mobile indicó pérdida de sesión. No se observó reenvío ni duplicación. |
| Cierre | Tras la pérdida se abrió y cerró una sesión y se repitió con otra nueva. En ambos cierres desaparecieron el proceso y la escucha. El observador no captó el contador inicial de la segunda. La demostración volvió a responder localmente. |

Las aperturas observadas tardaron aproximadamente **38 s** y el primer
fragmento **34 s** desde el envío. Son tiempos de extremo a extremo.
La causa de la latencia sigue pendiente de medición.

## Apagado y limpieza

El apagado de la PC interrumpió la primera campaña antes de verificar
la confirmación final de detención y de probar el corte de Wi-Fi.
La reanudación conservó la evidencia de los tres turnos y repitió la
cancelación hasta observar su confirmación. El corte se ensayó aparte.

| Ámbito | Evidencia y límite |
|---|---|
| Primera identidad en Core | Tras reiniciar se comprobó la desaparición del directorio temporal en tmpfs, los procesos y las escuchas. La CA y su registro dejaron de estar disponibles. No se ejecutó un `REVOKE` acreditable ni se pudo consultar un listado vacío de esa primera identidad. Se perdió también la referencia inicial de metadatos del llavero. |
| Primer vínculo en el Redmi | El apagado no borró la credencial del teléfono. El vínculo rechazó la nueva CA. Tras la desvinculación explícita se observó «Credencial eliminada de este teléfono» y se pudo realizar otra alta. |
| Segunda identidad | Se deshabilitó la inferencia, se revocó el único dispositivo y `LIST` confirmó el registro vacío. Se desvinculó el teléfono. Se observaron cero entradas en `no_backup`, la aplicación desconectada y el mismo APK operativo con Wi-Fi restaurado. |
| Recursos | HTTPS se detuvo y Core salió con código 0. Quedaron libres 8000, 8080 y 18443. Terminaron el motor, el observador, el ADB privado, D-Bus y GNOME Keyring aislados. Se retiraron los temporales y coincidieron los metadatos del llavero personal respecto del inicio de la reanudación. |

La revisión del código respalda la eliminación local del primer vínculo.
`PairingController._erase` solo muestra éxito después de que termine
la operación `delete` de `CredentialChannel`. Esa ruta comprueba la ausencia del archivo y
del alias AES. `ClientIdentity.clear` elimina los alias EC propios que
enumera y comprueba la ausencia de cada uno. La generación siguiente
vuelve a exigir que falten el registro y el alias AES. Es evidencia de
limpieza dentro del ámbito de la aplicación. No hubo un inventario
independiente de Keystore que rastreara el primer alias ni una auditoría
de posibles copias externas. El listado de la segunda CA solo acredita
su propio registro. El cierre no recreó la primera identidad ni accedió
al llavero personal.

## Límites y publicación

- Android 10 (API 29) es el mínimo declarado. Su validación sigue
  pendiente antes de publicar. El resultado físico se limita a API 36.
- La inferencia depende de los perfiles admitidos y autorizados por Core.
  La distribución pública compatible de Core y la publicación de Mobile
  en Google Play están pendientes.
- Sin historial persistente, acceso desde Internet, encendido ni apagado
  remoto. M4 y las optimizaciones de Core quedan fuera del cierre.

## Revisión selectiva y Git

El cierre comenzó en `main`, HEAD
`9d05329611738d9be9fde4a27ee8863502d7d882`, con siete commits locales
por delante de `origin/main` y el índice vacío. Se cotejaron las fuentes,
las pruebas y el informe de M3-03. La inspección visual de ambas capturas
y de sus bloques PNG no reveló información personal, direcciones privadas,
credenciales, notificaciones privadas ni identificadores sensibles. Se
conservaron ambas. La selección no incluyó claves, certificados, tokens,
rutas personales, binarios de compilación ni cambios ajenos.

1. `63af738e39b2d31d6f415312417ff91d0048fc9d` confirmó los 13 archivos
   de M3-03, siete de implementación, tres de pruebas, el informe y dos
   capturas. El árbol quedó limpio.
2. El HEAD de cierre es el commit que incorpora este informe,
   `docs(mobile): close real remote inference milestone`. Agrupa los
   dos README, AGENTS, CONTRIBUTING, SECURITY, BUILDING, las dos hojas
   de ruta, el resumen de arquitectura y este documento. El historial
   queda nueve commits por delante de la referencia local `origin/main`,
   sin push y con el índice vacío.

Se verificaron 109 referencias locales en 29 documentos Markdown sin
enlaces rotos, incluidas las imágenes. Se compararon el perfil y los
límites de ambos README, las 13 fases de las dos hojas de ruta y la fecha
de cierre. La revisión selectiva usa `git diff --check`,
`git diff --cached --check` y `git show --check` para cada commit.

La revisión documental conserva las decisiones históricas en los informes
de cada fase. No se modificaron fuentes de producción, dependencias ni
versiones durante el cierre. La siguiente intervención requiere
autorización expresa.
