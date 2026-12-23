# Informe M0 — Foundation & Environment Discovery (recuperación)

Fecha: 2026-12-20. Cierre oficial: 2026-12-22. Rama: `main`.
Resultado: **M0 CERRADA OFICIALMENTE**. Completada técnicamente el
2026-12-20 (Flutter 3.50.3, Dart 3.14.3, JDK 17, Android SDK 36/37, APK
debug generado y validado) y validada humanamente en un teléfono Android
físico: instalación, ejecución y renderizado de la pantalla inicial
(§8) y, posteriormente, funcionamiento en modo avión sin Wi-Fi ni datos
móviles y mantenimiento del estado inicial de workstation desconectada
tras cerrar y volver a abrir la aplicación (§9). No se avanzó a M1.

Este informe sustituye al estado parcial anterior (entorno sin Flutter,
Dart, Android SDK ni ADB). Ese bloqueo ya no aplica: el entorno preparado
incluye Flutter 3.50.3, Dart 3.14.3, JDK 17, Android SDK y ADB, y la
estructura Android se regeneró con las herramientas oficiales de Flutter.

## 1. Auditoría del entorno (evidencia real)

| Elemento | Resultado |
|---|---|
| Sistema operativo | Ubuntu 26.10 (Stonking Stingray), kernel `7.3.0-15-generic`, x86_64 |
| Repositorio Git | Inicializado en `main`, sin commits. `git status --short` muestra todos los archivos como no rastreados (`??`), sin modificaciones pendientes más allá de lo descrito en §3. |
| Flutter | 3.50.3 stable, canal `stable`, en `~/Development/flutter`. Framework `493b58a7f9`, motor `9512202666`. |
| Dart | 3.14.3 (stable) |
| Java / JDK | JDK 17.0.21.1 en `$JAVA_HOME` (seleccionado en la configuración de Flutter, según `flutter doctor -v`). También existe OpenJDK 25.0.5.1 como predeterminado del sistema; no se usó para el build. |
| Android SDK | `~/Android/Sdk`: plataformas `android-37.0` (preexistente) y `android-36` (instalada automáticamente por el build, `compileSdk` 36), build-tools 36.0.0, NDK 28.2.13676358 (instalado automáticamente por el build). Licencias aceptadas. |
| ADB | 1.0.41 (`platform-tools`). `adb devices`: sin dispositivos conectados. |
| Restricción de sandbox | El SDK de Flutter vive fuera de los directorios escribibles del sandbox; dentro de él `flutter`/`dart` fallan con `Read-only file system` al escribir `bin/cache/engine.stamp`. Todas las validaciones se ejecutaron fuera del sandbox con autorización específica, con `JAVA_HOME=<ruta del JDK 17>`, `ANDROID_HOME` y `ANDROID_SDK_ROOT` apuntando a `~/Android/Sdk`. No se usó `sudo` ni se modificaron configuraciones globales. |

## 2. Auditoría del código y de la estructura Android

El código Dart previo (`lib/`, `test/`, `pubspec.yaml`) era coherente y se
conservó íntegro salvo las correcciones de §3. El esqueleto `android/`
escrito a mano era incompleto e incompatible con Flutter 3.50.3:

- Sin `gradlew`, `gradle-wrapper.jar`, iconos `mipmap`, manifiestos
  `debug`/`profile` ni `android/.gitignore`.
- `settings.gradle.kts` sin `includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")`:
  el build fallaba con `Plugin [id: 'dev.flutter.flutter-plugin-loader', version: '1.0.0'] was not found`.
- `build.gradle.kts` raíz y `app/build.gradle.kts` en el formato anterior
  (AGP 8.11.1, Kotlin 2.1.20, Gradle 8.12, `kotlin-android`/`kotlinOptions`).
- `AndroidManifest.xml` con `configChanges` que incluye `nightMode`, no
  permitido por AGP 9.3: `AAPT: error: '...|nightMode' is incompatible with attribute configChanges`.

Compatibilidad verificada en el SDK instalado (`gradle_utils.dart` de
Flutter 3.50.3): plantilla oficial Gradle 9.5.0, AGP 9.3.1, Kotlin 2.4.20,
`compileSdk` 36, `minSdk` 24, `targetSdk` 36, NDK 28.2.13676358, Java 17
mínimo. La combinación anterior (Gradle 8.12 / AGP 8.11.1 / Kotlin 2.1.20)
era internamente consistente, pero insuficiente por el punto de
`settings.gradle.kts`.

## 3. Cambios realizados (M0)

1. `flutter create --platforms=android --org dev.nicobrunaf --project-name castlearq_mobile .`
   (exit 0): creó solo lo faltante (`gradlew`, wrapper, iconos `mipmap`,
   manifiestos `debug`/`profile`, `.metadata`, `.idea/`) y preservó
   `lib/`, `test/`, `pubspec.yaml` y los archivos Gradle existentes.
   Respaldo previo en `/tmp/castlearq-m0-backup` (fuera del repo).
2. Configuración Gradle oficial: se generó un proyecto scratch con
   `flutter create` en `/tmp/castlearq-template` y se copiaron solo
   `android/settings.gradle.kts`, `android/build.gradle.kts`,
   `android/gradle.properties`,
   `android/gradle/wrapper/gradle-wrapper.properties` y
   `android/app/build.gradle.kts` (Gradle 9.5.0, AGP 9.3.1, Kotlin 2.4.20,
   bloque `kotlin { compilerOptions }`). Sin tocar Dart, manifiesto ni
   recursos en esta pasada.
3. `AndroidManifest.xml`: adoptado de la plantilla oficial, conservando
   `android:label="CastleArq Mobile"`; se eliminó `nightMode` de
   `configChanges` y se añadió `android:taskAffinity=""` y el bloque
   `<queries>` para `PROCESS_TEXT` de la plantilla.
4. Dart: en Flutter 3.50.3 `package:flutter/material.dart` está deprecado
   en el SDK (`deprecated_member_use`, 3 `info`, analyze exit 1). Se migraron
   los 3 imports a `package:material_ui/material_ui.dart` y se añadió
   `material_ui: ^1.1.0` a `pubspec.yaml` (resuelto a 1.14.0; dependencias
   transitivas `cupertino_ui`, `intl`, `flutter_localizations`). Es la
   única dependencia nueva y se justifica por la deprecación del SDK.
   `dart format` reindentó `lib/src/app.dart` y
   `lib/src/features/home/workstation_status.dart` (solo formato).
5. `flutter pub get` actualizó `analysis_options.yaml` añadiendo
   `android/**` al `exclude` del analizador. Se generó `pubspec.lock`.
6. Documentación: este informe, `README.md`, `docs/architecture/OVERVIEW.md`
   y `docs/roadmap/ROADMAP.md` actualizados con la evidencia real.

No se eliminó código existente, no se tocaron otros repositorios y no se
implementó ninguna funcionalidad de M1+.

## 4. Validación (pasada final, 2026-12-20)

Todos los comandos se ejecutaron con el entorno de §1 (JDK 17,
`ANDROID_HOME`/`ANDROID_SDK_ROOT` definidos) y terminaron con exit 0:

| # | Comando | Resultado | Exit |
|---|---|---|---|
| 1 | `flutter doctor -v` | Android toolchain (SDK 36.0.0, plataforma android-37.0, Java 17.0.21.1, licencias aceptadas); Flutter, Chrome y red OK. Únicamente Linux desktop (faltan `clang++`, `ninja`, GTK 3.0): no bloqueante para M0 según el encargo. `Doctor found issues in 1 category.` | 0 |
| 2 | `flutter pub get` | Dependencias resueltas, sin errores. | 0 |
| 3 | `dart format --output=none --set-exit-if-changed lib test` | `Formatted 5 files (0 changed)` | 0 |
| 4 | `flutter analyze` | `No issues found!` | 0 |
| 5 | `flutter test` | `+1: All tests passed!` (pantalla inicial desconectada) | 0 |
| 6 | `flutter build apk --debug` | `Built build/app/outputs/flutter-apk/app-debug.apk` | 0 |

Fallos reales encontrados durante la recuperación y su corrección:
`dart format` exit 1 (2 archivos) y `flutter analyze` exit 1 (3 `info` de
deprecación) → §3.4; build exit 1 por `flutter-plugin-loader` → §3.2;
build exit 1 por `nightMode` en `configChanges` → §3.3.

APK generado:

- Ruta: `build/app/outputs/flutter-apk/app-debug.apk` (ignorada por git vía `build/`)
- Tamaño: 157937370 bytes (151 M)
- SHA-256: `3cbe50136a1740b07e540767e689aafd56786e7262bee9a339f015bebeaf7cd6`
- Firmado con la clave de depuración (build debug), no apto para distribución.

## 5. Criterios de aceptación

| # | Criterio | Estado |
|---|---|---|
| 1 | Estructura Android válida y reproducible | Cumplido: regenerada con `flutter create` 3.50.3, Gradle 9.5.0 / AGP 9.3.1 / Kotlin 2.4.20 |
| 2 | Código correctamente formateado | Cumplido (exit 0, 0 archivos cambiados) |
| 3 | Análisis estático sin errores | Cumplido (`No issues found!`) |
| 4 | Pruebas superadas | Cumplido (1/1) |
| 5 | APK debug generado | Cumplido; ruta, tamaño y SHA-256 en §4 |
| 6 | Documentación actualizada | Cumplido (este informe, README, arquitectura, roadmap) |
| 7 | Bloqueos pendientes identificados | Cumplido (§6) |

## 6. Bloqueos y limitaciones pendientes

- **Validación en teléfono físico**: en esta pasada `adb devices` no
  mostraba dispositivos; solo se compiló y se probó con widget test.
  La instalación y la pantalla inicial fueron luego confirmadas por el
  usuario (§8); quedaron pendientes modo avión y reinicio (§8.2),
  confirmados posteriormente y con M0 cerrada oficialmente en §9.
- Linux desktop no disponible (sin `clang++`, `ninja`, GTK 3.0): fuera
  del alcance de M0 (Android). No se instalaron herramientas globales.
- `flutter_lints` se mantiene en `^5.0.0` (resuelto 5.0.0); la plantilla
  3.50.3 usa `^6.0.0`. No se actualizó porque el análisis ya es limpio con
  la versión fijada; queda como decisión para una fase posterior.
- La compilación dentro del sandbox del agente no es posible (caché del
  SDK de solo lectura); las validaciones requieren ejecución fuera del
  sandbox. `scripts/bootstrap.sh` asume Flutter en `PATH` y un entorno
  escribible; no se modificó.
- Sin commits: el repo sigue en `main` sin commits, a la espera de
  autorización explícita.

## 7. M0-FINAL — Foundation Hardening (2026-12-20)

Intervención autorizada y acotada a M0: alineación de requisitos,
reproducibilidad del Gradle Wrapper y verificación desde una copia
limpia. No se avanzó a M1, no se modificaron otros repositorios y no
se incorporó funcionalidad nueva. Entorno de ejecución idéntico al de
§1 (Flutter 3.50.3, Dart 3.14.3, `JAVA_HOME` JDK 17.0.21.1,
`ANDROID_HOME`/`ANDROID_SDK_ROOT` en `~/Android/Sdk`),
fuera del sandbox por la caché del SDK de solo lectura.

### 7.1 Requisitos mínimos declarados y justificación de `material_ui`

`pubspec.yaml` actualizado a la base validada instalada:

| Requisito | Declarado | Instalado / resuelto en `pubspec.lock` |
|---|---|---|
| Dart | `^3.14.3` | SDK `>=3.14.3 <4.0.0`; instalado 3.14.3 |
| Flutter | `>=3.50.3` | SDK `>=3.50.3`; instalado 3.50.3 stable |
| `material_ui` | `^1.14.0` | 1.14.0 |

No se actualizaron otras dependencias: `flutter_lints` se mantiene en
`^5.0.0` (resuelto 5.0.0). La justificación de `material_ui` es la de
§3.4: en Flutter 3.50.3 `package:flutter/material.dart` está deprecado
en el SDK y los tres imports ya migrados usan
`package:material_ui/material_ui.dart`; fijar `^1.14.0` no añade una
dependencia nueva, sino que declara como mínimo la versión ya
resuelta y auditada (con sus transitivas `cupertino_ui` 1.1.8 e
`intl` 0.20.3). Consecuencia verificada: subir el SDK a `^3.14.3`
cambió la versión de lenguaje aplicada por el formateador y la
primera comprobación de `dart format` dio exit 1 (2 archivos); se
aplicó `dart format` sobre `lib` y `test` (solo formato) y la
comprobación posterior dio exit 0.

### 7.2 Política de versionado del Gradle Wrapper y evidencia

En `android/.gitignore` se eliminaron únicamente las tres reglas que
excluían el wrapper:

- `gradle-wrapper.jar`
- `/gradlew`
- `/gradlew.bat`

Se preservaron todas las demás exclusiones: `/.gradle`, `/captures/`,
`/local.properties`, `GeneratedPluginRegistrant.java`, `.cxx/`,
`key.properties`, `**/*.keystore` y `**/*.jks`. No se usó
`git add -f`. Tras el cambio, `git check-ignore -v` ya no marca los
tres archivos y `git ls-files --others --exclude-standard` los lista
como candidatos a Git, sin incluir `local.properties` ni keystores.

Evidencia de procedencia, versión e integridad (antes de tocar
`.gitignore`): los tres archivos son byte a byte idénticos al
artefacto `gradle_wrapper` de la caché del SDK instalado
(`~/Development/flutter/bin/cache/artifacts/gradle_wrapper/`,
`diff`/`cmp` sin diferencias):

| Archivo | SHA-256 (proyecto = SDK) | Tamaño |
|---|---|---|
| `android/gradlew` | `ec56c02543666d92d9ac5ae7fcc48f88ce4de0deb8b7f9b39928ca46f68c1b2b` | 4971 |
| `android/gradlew.bat` | `c13c6e91b9a517783976de213d46398c661ea9e17651376d7301e839eaedcc62` | 2404 |
| `android/gradle/wrapper/gradle-wrapper.jar` | `16caeaf66d57a0d1d2087fef6a97efa62de8da69afa5b908f40db35afc4342da` | 53636 |

El `MANIFEST.MF` del jar indica `Implementation-Version: 2.10` y sus
entradas datan de 2015-12-21: es el lanzador bootstrap estándar que
distribuye Flutter; la versión efectiva de Gradle la define
`gradle-wrapper.properties` (`gradle-9.5.0-all.zip`), que coincide
con `templateDefaultGradleVersion = '9.5.0'` y con el mínimo 9.5.0
exigido para AGP 9.3 en `gradle_utils.dart` del SDK 3.50.3 (el
proyecto usa AGP 9.3.1 y Kotlin 2.4.20). En la copia limpia (§7.3),
`./gradlew --version --offline` dio exit 0 e imprimió
`Gradle 9.5.0` con `Launcher JVM: 17.0.21.1`.

### 7.3 Compilación desde una copia limpia

Copia temporal aislada en `/tmp/castlearq-m0-clean-final`, construida
exclusivamente con `git ls-files --others --exclude-standard` (38
archivos, incluidos los tres componentes del wrapper). No se copiaron
`build/`, `.dart_tool/`, `android/local.properties`, `android/.gradle`
ni cachés del proyecto; solo se reutilizaron las cachés globales
legítimas de Flutter, Pub y Gradle. Todos los comandos en la copia
terminaron con exit 0:

| Comando | Resultado | Exit |
|---|---|---|
| `flutter pub get` | Dependencias resueltas | 0 |
| `dart format --output=none --set-exit-if-changed lib test` | `Formatted 5 files (0 changed)` | 0 |
| `flutter analyze` | `No issues found!` | 0 |
| `flutter test` | `+1: All tests passed!` | 0 |
| `flutter build apk --debug` | `Built build/app/outputs/flutter-apk/app-debug.apk` | 0 |

El build regeneró `android/local.properties` por sí mismo (Flutter
tool). APK de la copia limpia: 157937358 bytes, SHA-256
`d8b1903f81fb0c4cc8c048b40409e9f8bc3f751a70a434f62d0912452762f8c9`.
Distinto del SHA-256 anterior, como se previó: no se ha establecido
una compilación determinista.

### 7.4 Validaciones finales (repositorio principal)

Pasada completa tras los cambios de §7.1–7.2:

| # | Comando | Resultado | Exit |
|---|---|---|---|
| 1 | `flutter pub get` | Dependencias resueltas | 0 |
| 2 | `dart format --output=none --set-exit-if-changed lib test` | `Formatted 5 files (0 changed)` | 0 |
| 3 | `flutter analyze` | `No issues found!` | 0 |
| 4 | `flutter test` | `+1: All tests passed!` | 0 |
| 5 | `flutter build apk --debug` | `Built build/app/outputs/flutter-apk/app-debug.apk` | 0 |
| 6 | `flutter clean` + `flutter build apk --debug` | Reconstrucción completa, `Built build/app/outputs/flutter-apk/app-debug.apk` | 0 |
| 7 | `git status --short` | Solo entradas `??` (repo sin commits); sin modificaciones de archivos rastreados | 0 |
| 8 | `git ls-files --others --exclude-standard` | 38 candidatos, incluidos `android/gradlew`, `android/gradlew.bat` y `android/gradle/wrapper/gradle-wrapper.jar`; sin `local.properties`, `key.properties`, `*.keystore` ni `*.jks` | 0 |

El paso 5 inicial fue incremental (APK con marca de tiempo anterior);
por eso se repitió el build tras `flutter clean` (paso 6). APK final
del repositorio principal:

- Ruta: `build/app/outputs/flutter-apk/app-debug.apk` (ignorada por git vía `build/`)
- Tamaño: 157937374 bytes (151 M)
- SHA-256: `12e93808d6eee282f96323ab58408614259f36a73b43c516b949f662efc97b73`
- Firmado con la clave de depuración (build debug), no apto para distribución.

Tras esta actualización, que solo modifica este informe, se
reejecutaron `git status --short` y
`git ls-files --others --exclude-standard` para confirmar que el
conjunto de candidatos y la exclusión de credenciales/locales se
mantuvo; ningún código ni configuración cambió después de la pasada
de §7.4.

### 7.5 Limitaciones pendientes

- **Instalación y validación en teléfono físico**: confirmadas por el
  usuario para la pantalla inicial (§8); pendientes en ese momento modo
  avión y reinicio (§8.2), confirmados posteriormente en §9.
- Sin commits ni push en esta intervención. El primer commit local
  quedó autorizado para M0-CLOSE (§8.5).
- Compilación no determinista: los APK de la copia limpia y del
  repo principal difieren en tamaño y SHA-256 (§7.3–7.4).
- Las validaciones requieren ejecución fuera del sandbox (caché del
  SDK de solo lectura, §1); no se usó `sudo` ni se instalaron
  herramientas globales.
- Se mantiene `flutter_lints ^5.0.0` y el resto de dependencias sin
  actualizar, fuera del alcance autorizado de M0-FINAL; Linux desktop
  sigue sin toolchain (sin `clang++`, `ninja`, GTK 3.0).

## 8. M0-CLOSE — Cierre y validación humana (2026-12-20)

Intervención de cierre autorizada. No se avanzó a M1, no se hizo push,
no se modificaron CastleArq Core ni CastleArq Desktop y no se incorporó
funcionalidad ni dependencia nueva.

### 8.1 Validación humana aportada

El usuario confirmó que CastleArq Mobile se instaló y ejecutó
correctamente en un teléfono Android físico. La captura aportada
confirma:

- Renderizado correcto de la pantalla inicial.
- Nombre CastleArq Mobile visible.
- Estado de workstation desconectada.
- Botón de conexión deshabilitado.
- Mensajes informativos visibles.
- Ausencia de problemas visuales evidentes.

Esta validación fue realizada por el usuario fuera del entorno del
agente: en el entorno del agente `adb devices` seguía sin mostrar
dispositivos, por lo que no se atribuye la instalación al ADB de este
entorno.

### 8.2 Comprobaciones pendientes (no confirmadas)

Estado al cierre de M0-CLOSE (2026-12-20). Estas comprobaciones fueron
confirmadas posteriormente por el usuario; el cierre oficial y la
evidencia quedan registrados en §9 y esta sección se conserva como
historial de lo que entonces estaba pendiente.

No se ha aportado confirmación de estas comprobaciones y no se
declaran como realizadas:

| Comprobación | Estado |
|---|---|
| Funcionamiento en modo avión | Pendiente de confirmación |
| Reinicio de la aplicación | Pendiente de confirmación |

M0 no se marca como cerrada al 100% hasta confirmarlas. Cuando se
confirmen, se actualizará este informe y la fase podrá darse por
completada; hasta entonces se mantiene el estado «cerrada salvo estas
dos comprobaciones humanas pendientes».

### 8.3 Validación técnica repetida en M0-CLOSE

Sin cambios de código ni de dependencias. Con
`JAVA_HOME=<ruta del JDK 17>` y
`ANDROID_HOME`/`ANDROID_SDK_ROOT` en `~/Android/Sdk`
(Flutter 3.50.3, Dart 3.14.3), todos con exit 0:

| Comando | Resultado |
|---|---|
| `flutter pub get` | Dependencias resueltas |
| `dart format --output=none --set-exit-if-changed lib test` | `Formatted 5 files (0 changed)` |
| `flutter analyze` | `No issues found!` |
| `flutter test` | `+1: All tests passed!` |

El APK de §7.4 sigue presente en disco (ignorado por git):
`build/app/outputs/flutter-apk/app-debug.apk`, 157937374 bytes,
SHA-256 `12e93808d6eee282f96323ab58408614259f36a73b43c516b949f662efc97b73`.

### 8.4 Revisión de candidatos al primer commit

`git ls-files --others --exclude-standard` lista **38 candidatos**:
`.gitignore`, `.metadata`, `AGENTS.md`, `README.md`,
`analysis_options.yaml`, `android/` (incluido `gradlew`,
`gradlew.bat` y `gradle/wrapper/gradle-wrapper.jar`),
`docs/`, `lib/`, `pubspec.lock`, `pubspec.yaml`, `scripts/bootstrap.sh`
y `test/widget_test.dart`.

Verificado antes del commit:

- Ignorados por `git check-ignore -v`: `build/` (APK), `.dart_tool/`,
  `.idea/`, `*.iml`, `android/local.properties`.
- `android/.gitignore` excluye `local.properties`, `key.properties`,
  `**/*.keystore` y `**/*.jks`; no hay keystores ni `key.properties`
  entre los candidatos.
- Búsqueda de patrones de credenciales (`api_key`, `secret`,
  `password`, `token`, claves privadas, `ghp_`, `sk-…`) sobre los 38
  candidatos: única coincidencia es la instrucción genérica de
  `AGENTS.md` sin ningún valor real. `pubspec.lock` no contiene
  secretos.
- No se incluyen cachés, APK ni configuraciones locales.

### 8.5 Primer commit local

Autorizado expresamente por la instrucción M0-CLOSE. Rama `main`,
sin push. Mensaje:

```text
feat: establish CastleArq Mobile foundation (M0)
```

El hash del commit se registra en el informe final de cierre
entregado con esta intervención (no en este archivo, para no dejar el
árbol sucio tras el commit), junto con la comprobación de que el
árbol de trabajo queda limpio.

## 9. Cierre oficial de M0 — Validación física completada (2026-12-22)

Intervención exclusivamente documental, autorizada expresamente. No se
modificó código ni dependencias, no se avanzó a M1, no se hizo push y
no se tocaron CastleArq Core ni CastleArq Desktop.

### 9.1 Confirmación aportada por el usuario

El usuario confirma que CastleArq Mobile funciona correctamente en un
teléfono Android físico en las dos comprobaciones que quedaban
pendientes tras M0-CLOSE (§8.2):

| Comprobación | Resultado confirmado |
|---|---|
| Funcionamiento en modo avión | Correcto, sin Wi-Fi ni datos móviles |
| Cierre y reapertura de la aplicación | Correcto; se mantiene el estado inicial de workstation desconectada |

Junto con la validación de §8.1 (instalación, ejecución, renderizado
de la pantalla inicial, estado desconectado y botón de conexión
deshabilitado), quedan cubiertas todas las comprobaciones humanas de
M0. Esta confirmación fue aportada por el usuario fuera del entorno
del agente; no se le atribuye una ejecución mediante el ADB de este
entorno.

### 9.2 Declaración de cierre

**M0 — Foundation & Environment Discovery queda oficialmente
cerrada** el 2026-12-22. Los criterios técnicos de §5 y las
validaciones humanas de §8.1 y §9.1 están completos. Ninguna fase
posterior a M0 está implementada.

### 9.3 Segundo commit local

Autorizado expresamente por la instrucción de cierre. Rama `main`,
sin push y exclusivamente documental (este informe, `README.md`,
`docs/roadmap/ROADMAP.md` y `AGENTS.md`). Mensaje:

```text
docs: confirm physical device validation and close M0
```

El hash del commit se registra en el informe final de cierre
entregado con esta intervención (no en este archivo, para no dejar el
árbol sucio tras el commit), junto con la comprobación de que el
árbol de trabajo queda limpio.
