# Arquitectura — CastleArq Mobile

[M2 cerrada el 2026-12-26](../reports/M2-CLOSE.md). La aplicación combina
el [chat local de M1](M1-CHAT-ARCHITECTURE.md) con una conexión autenticada
al perfil LAN v1 de Core 0.11.0, validada en Android 16.

## Principios

- El chat usa un proveedor simulado. Mobile no ejecuta modelos ni envía
  mensajes a Core. La conexión LAN tiene un ciclo de vida propio.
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
    domain/                           Conversation, Message, InferenceProvider
    application/                      ChatController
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
- `ChatScreen` inyecta el proveedor en `ChatController`. El dominio solo
  conoce la interfaz. Las respuestas son simuladas y deterministas.
- Apariencia sistema/claro/oscuro mantenida solo en memoria.
- La navegación se hace con widgets y `Navigator`; no hay router.
- El chat mantiene las conversaciones en memoria y fuera de la red.

## Decisiones candidatas (no adoptadas)

| Área | Candidata | Cuándo evaluarla |
|---|---|---|
| Gestión de estado | Riverpod | Si `ChangeNotifier` deja de ser suficiente |
| Navegación | GoRouter | Si la navegación lo requiere |
| Persistencia | SQLite / Drift | M4 (historial de conversaciones) |
| Streaming | Pendiente de contrato | M3 |

La única dependencia Dart directa fuera del SDK es
`material_ui: ^1.14.0` (resuelta a 1.14.0), añadida en M0 porque en
Flutter 3.50.3 `package:flutter/material.dart` está deprecado en el
SDK y la plantilla oficial usa `material_ui`.

## Conectividad segura en M2

`ChatScreen` conserva un `PairingController`. El banner y la pantalla
Workstation observan la misma etapa. `ChatController` sigue usando
`MockInferenceProvider` sin acceso a la credencial de la workstation.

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
5. **Recuperación.** Un 403 indica falta de permiso. Un 401 al leer
   permite una renovación y una nueva comprobación. Si la autenticación
   falla se conserva el vínculo para revisión. Un 429 impone la espera de
   60 segundos. La desvinculación elimina la clave y el registro locales.
   El propietario administra permisos y revocación en Core.

El [cierre de M2](../reports/M2-CLOSE.md) detalla las cuatro operaciones
LAN, las pruebas y el riesgo residual de los tokens Bearer. Antes de
habilitar inferencia remota habrá que evaluar mTLS o prueba de posesión
y contar con un contrato de Core que autorice esa función.
