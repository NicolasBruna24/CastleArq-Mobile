# Roadmap — CastleArq Mobile

M0 a M3 están cerradas. Las fases posteriores son provisionales.

| Fase | Nombre | Estado |
|---|---|---|
| M0 | Foundation & Environment Discovery | Cerrada oficialmente el 2026-12-22: completada técnicamente y validada humanamente en un teléfono Android físico, incluido el funcionamiento en modo avión sin Wi-Fi ni datos móviles y el mantenimiento del estado inicial de workstation desconectada tras reiniciar la aplicación |
| M1 | Chat Experience | Cerrada oficialmente el 2026-12-24: completada técnicamente (39 pruebas, análisis sin issues) y validada humanamente en un teléfono Android físico (Xiaomi 23090RA98G, Android 16 / API 36), incluido modo avión, temas, reinicio sin persistencia, TalkBack y tamaño de texto grande; excepción documentada: error y reintento solo cubiertos por pruebas automatizadas, no ejecutables en el artefacto físico (ver `docs/reports/M1-CLOSE.md` §3) |
| M2 | Secure Workstation Connectivity | [Cerrada el 2026-12-26](../reports/M2-CLOSE.md). Emparejamiento QR, lecturas autenticadas, recuperación y revocación validados en Android 16 por Wi-Fi con TLS 1.3. |
| M3 | Real Remote Inference | [Cerrada el 2026-12-27](../reports/M3-CLOSE.md) para un perfil Android 16. Identidad individual LAN v2, mTLS 1.3, modelos autorizados, sesiones, streaming, confirmación de turnos, cancelación, recuperación y liberación del motor. |
| M4 | Conversation Persistence | Pendiente |
| M5 | CastleArq Core Integration | Queda por definir la integración adicional a la conectividad de M2 y la inferencia remota de M3. |
| M6 | Authentication & Device Pairing | M2 y M3 cubren vinculación LAN y autenticación por dispositivo. El alcance adicional queda por definir. |
| M7 | Secure Remote Access | Pendiente |
| M8 | Multimodal Input | Pendiente |
| M9 | Workstation Power Management | Pendiente |
| M10 | Agents & Tools | Pendiente |
| M11 | Multimedia Generation | Pendiente |
| M12 | Personal Memory | Pendiente |

El chat arranca en demostración local. El modo real requiere LAN v2 y
ejecuta el modelo en la workstation. LAN v1 solo permite conectividad.
Quedan pendientes la validación en API 29, la distribución pública
compatible de Core y Google Play. No hay acceso desde Internet ni
encendido o apagado remoto.

Para avanzar, la fase anterior debe estar documentada con
evidencia verificable y autorización explícita para la siguiente.
