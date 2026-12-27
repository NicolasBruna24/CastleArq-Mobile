# Public Roadmap — CastleArq Mobile

> **Experimental / pre-alpha.** Phases after M3 have not been
> implemented. A phase only starts after the previous one is
> documented with verifiable evidence and explicitly authorised.
> This public page mirrors `docs/roadmap/ROADMAP.md`; if they ever
> disagree, the internal roadmap and phase reports win.

| Phase | Name | Status |
|---|---|---|
| M0 | Foundation & Environment Discovery | **Closed 2026-12-22** — technically completed and validated on a physical Android phone, including airplane mode and the initial disconnected workstation state after restart |
| M1 | Chat Experience | **Closed 2026-12-24** — 39 tests passing, analysis clean; validated on a physical Android device (Xiaomi 23090RA98G, Android 16 / API 36), including airplane mode, themes, restart without persistence, TalkBack, and large text. Documented exception: physical error/retry testing was not executable with the current build; covered by automated tests only |
| M2 | Secure Workstation Connectivity | [Closed 2026-12-26](reports/M2-CLOSE.md). QR pairing, authenticated reads, recovery and revocation validated on Android 16 over Wi-Fi with TLS 1.3. |
| M3 | Real Remote Inference | [Closed 2026-12-27](reports/M3-CLOSE.md) for one Android 16 profile. LAN v2 device identity, mutual TLS 1.3, authorised models, sessions, streaming, turn confirmation, cancellation, recovery and engine release. |
| M4 | Conversation Persistence | Planned |
| M5 | CastleArq Core Integration | Further integration beyond M2 connectivity and M3 remote inference remains provisional. |
| M6 | Authentication & Device Pairing | M2 and M3 cover LAN pairing and per-device authentication. Further scope remains provisional. |
| M7 | Secure Remote Access | Planned |
| M8 | Multimodal Input | Planned |
| M9 | Workstation Power Management | Planned |
| M10 | Agents & Tools | Planned |
| M11 | Multimedia Generation | Planned |
| M12 | Personal Memory | Planned |

Chat starts in local demonstration mode. Real chat runs the model on
the workstation and requires LAN v2. LAN v1 only supports connectivity.
API 29 validation, a compatible public Core distribution and Google Play
publication are pending. Internet access and remote power controls are
unavailable.

Planned phases describe intent only. Names, order, and scope may
change, and no planned capability should be treated as available.
