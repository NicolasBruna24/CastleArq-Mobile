# Public Roadmap — CastleArq Mobile

> **Experimental / pre-alpha.** Phases after M2 have not been
> implemented. A phase only starts after the previous one is
> documented with verifiable evidence and explicitly authorised.
> This public page mirrors `docs/roadmap/ROADMAP.md`; if they ever
> disagree, the internal roadmap and phase reports win.

| Phase | Name | Status |
|---|---|---|
| M0 | Foundation & Environment Discovery | **Closed 2026-12-22** — technically completed and validated on a physical Android phone, including airplane mode and the initial disconnected workstation state after restart |
| M1 | Chat Experience | **Closed 2026-12-24** — 39 tests passing, analysis clean; validated on a physical Android device (Xiaomi 23090RA98G, Android 16 / API 36), including airplane mode, themes, restart without persistence, TalkBack, and large text. Documented exception: physical error/retry testing was not executable with the current build; covered by automated tests only |
| M2 | Secure Workstation Connectivity | [Closed 2026-12-26](reports/M2-CLOSE.md). QR pairing, authenticated reads, recovery and revocation validated on Android 16 over Wi-Fi with TLS 1.3. |
| M3 | Streaming & Cancellation | Planned |
| M4 | Conversation Persistence | Planned |
| M5 | CastleArq Core Integration | Further integration beyond the four M2 LAN operations remains provisional. |
| M6 | Authentication & Device Pairing | M2 already includes LAN pairing and authentication. Further scope remains provisional. |
| M7 | Secure Remote Access | Planned |
| M8 | Multimodal Input | Planned |
| M9 | Workstation Power Management | Planned |
| M10 | Agents & Tools | Planned |
| M11 | Multimedia Generation | Planned |
| M12 | Personal Memory | Planned |

Chat is still a local demonstration. Remote inference and Internet access
are unavailable. Before enabling remote inference, the project must
evaluate mutual TLS or proof of possession for device credentials.

Planned phases describe intent only. Names, order, and scope may
change, and no planned capability should be treated as available.
