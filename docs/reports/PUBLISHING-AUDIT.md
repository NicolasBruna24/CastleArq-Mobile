# M1-PUBLISH-PREP — Pre-publication audit

Date: 2026-12-24. This file was first written during M1-PUBLISH-PREP
and updated during M1-PUBLISH-SANITIZE (§11). Current local state:
`main`, HEAD `25ca9a7fa49cceb39ebcab8430ed1ceb70cdecb9` (rewritten
history, see §11.2). No remote, no push, no commit of the
preparation documents yet, no M2. Result after sanitisation:
**READY to prepare the documentation commit**; actual publication
still requires a separate explicit authorisation, and real
screenshots are now included (§6, updated in M1-PUBLISH-COMMIT).

## 1. Repository structure and history

- 3 commits, linear: M0 foundation (`609c66a`), M0 closure
  (`6b3bcb2`), M1 (`25ca9a7`). No tags, no other branches, no
  remotes. These hashes are the sanitised ones; the original→new
  correspondence is recorded in §11.2.
- 64 tracked files: Flutter app (`lib/`, `test/`, `android/`,
  `pubspec.yaml`/`pubspec.lock`, `analysis_options.yaml`,
  `.metadata`), docs (architecture, design, plans, reports,
  roadmap), `scripts/bootstrap.sh`, `.gitignore`.
- Untracked artefacts on disk are all gitignored: `build/` (~2.1 GB,
  debug APK), `.dart_tool/`, `.idea/`, `*.iml`,
  `android/local.properties`. None is tracked. At audit start,
  `git ls-files --others --exclude-standard` was empty; the only
  untracked files now are the new preparation documents in §8
  plus, after M1-PUBLISH-SANITIZE, `LICENSE`.
- `.gitignore` (hardened in M1-PUBLISH-SANITIZE, §11.5) covers
  Flutter/Dart, Android, coverage, OS/editor artefacts, signing
  material (`*.keystore`, `*.jks`, `*.pem`, `*.p12`, `*.p8`,
  `keystore.properties`, `android/key.properties`) and
  secret-bearing configuration (`.env` variants, `*.secret`,
  `config/secrets/*`), while allowing secret-free example files
  (`.env.example`, `*.sample`, `*.template`). Verified with
  `git check-ignore`.
- `pubspec.yaml`: `publish_to: 'none'`, version `0.1.0+1`. Fine for
  a GitHub-only release; decide explicitly if pub.dev publication
  is ever intended.
- Android identity: `dev.nicobrunaf.castlearq_mobile` (personal
  handle). Owner decision needed before public release.

## 2. Secrets, identifiers and local paths

- Secret-pattern scan over the full history (`git log -p --all`):
  no passwords, API keys, tokens, private keys, or GitHub tokens.
  Matches were only the word "secretas" in prose (documenting that
  no secret keywords trigger errors) and `workstation_status`
  filenames.
- **Resolved in M1-PUBLISH-SANITIZE:** `docs/reports/M0-FOUNDATION.md`
  contained the maintainer's absolute home paths and a system JDK
  path. The history was rewritten locally (authorised); paths are
  now relative (`~`, `$JAVA_HOME`) in every commit. See §11.3.
- **Resolved in M1-PUBLISH-SANITIZE:** all 3 commits carried the
  author's personal email address. Author and committer metadata
  now use only the authorised public noreply identity in every
  commit. See §11.2.
- `android/local.properties` (ignored, untracked) contains local
  SDK paths — correctly excluded.
- The M1 debug APK SHA-256 published in reports is a hash of a
  debug artefact, not a credential.

## 3. Dependencies and licences

Direct dependencies: Flutter SDK, `material_ui ^1.14.0`, dev
`flutter_test` (SDK), `flutter_lints ^5.0.0`. `pubspec.lock`
committed. Full inventory regenerated in M1-PUBLISH-SANITIZE from
`pubspec.lock` (28 resolved entries including SDK packages) and the
`LICENSE` file of each package in the local pub cache:

| Package | Version | Licence |
|---|---|---|
| `material_ui` | 1.14.0 | BSD-3-Clause |
| `flutter_lints` | 5.0.0 | BSD-3-Clause |
| `lints` | 5.1.1 | BSD-3-Clause |
| `async`, `boolean_selector`, `characters`, `collection`, `cupertino_ui`, `intl`, `leak_tracker`, `leak_tracker_flutter_testing`, `leak_tracker_testing`, `listen`, `matcher`, `meta`, `path`, `source_span`, `stack_trace`, `stream_channel`, `string_scanner`, `term_glyph`, `test_api`, `vector_math`, `vm_service` | resolved in `pubspec.lock` | BSD-3-Clause |
| `clock`, `fake_async`, `material_color_utilities` | resolved in `pubspec.lock` | Apache-2.0 |
| Flutter/Dart SDK packages (`flutter`, `flutter_test`, `flutter_localizations`) | SDK | BSD-3-Clause (Flutter SDK) |

All direct and transitive dependencies are permissive and
compatible with Apache 2.0. No licence incompatibility was found.
No `NOTICE` file is needed: no dependency requires attribution
beyond its own licence text.

## 4. Licence recommendation

**Adopted in M1-PUBLISH-SANITIZE (owner-approved): Apache License
2.0.** Justification: compatible with all current dependencies
(§3); adds an express patent grant and contributor protections
that MIT lacks. `LICENSE` contains the full official text
(verified byte-for-byte against the official terms) plus a
copyright header for the project owner. Both READMEs state the
licence. No `NOTICE` file is needed (§3).

## 5. Blockers / owner decisions required

Resolved in M1-PUBLISH-SANITIZE: 1 (Apache 2.0 adopted, `LICENSE`
added), 2 (history rewritten: noreply identity, no private paths),
6 (`.gitignore` hardened). Remaining:

1. Android applicationId (`dev.nicobrunaf.…`): kept per owner
   decision in M1-PUBLISH-SANITIZE; revisit only if desired.
3. SECURITY.md contact: currently GitHub private vulnerability
   reporting only (no alternate channel published).
4. Effective publication (remote creation, push, first release)
   requires a separate explicit authorisation.

## 6. Screenshots (included in M1-PUBLISH-COMMIT)

Six real captures obtained by the owner via ADB from the validated
physical device (Xiaomi 23090RA98G, Android 16 / API 36). All are
PNG, 1220 × 2712, with distinct SHA-256 hashes (no duplicates),
verified and visually inspected in M1-PUBLISH-COMMIT; no image was
generated or modified:

```text
docs/screenshots/
  chat-empty.png            Initial chat, disconnected banner, demo notice
  chat-simulated-reply.png  Conversation with a labelled simulated reply
  chat-light.png            Chat in light theme
  chat-dark.png             Chat in dark theme
  workstation.png           Workstation screen, disabled connect
  appearance.png            Appearance screen (System / Light / Dark)
```

Both READMEs present them in a compact two-row gallery with
relative paths and alt text, stating that replies are simulated
local demonstrations, not model output.

## 7. Proposed GitHub configuration

- Repository: `NicolasBruna24/CastleArq-Mobile` (not yet created).
- Visibility: public (owner decision; nothing is published yet).
- Default branch: `main`; protect `main` (require PR review, no
  direct pushes once collaborators exist).
- Topics: `flutter`, `dart`, `android`, `local-ai` — only after
  creation; no compatibility claims beyond Android.
- About / description: "Mobile client for the CastleArq local AI
  ecosystem — experimental / pre-alpha."
- Issues enabled; private vulnerability reporting enabled.
- README (English) as landing page; `README.es.md` linked from it.
- No releases/tags until the owner decides the first version.

## 8. Files created/modified in this preparation

- Rewritten: `README.md` (was stale: described M0 only, Spanish,
  with a local JDK path).
- Updated: `docs/architecture/OVERVIEW.md` (was M0-only; now
  covers M0 + M1 and the decisions adopted in M1).
- Created: `README.es.md`, `CONTRIBUTING.md`, `SECURITY.md`,
  `docs/BUILDING.md`, `docs/PUBLIC-ROADMAP.md`,
  `docs/reports/PUBLISHING-AUDIT.md` (this file).

No functional code, no dependencies, no commits, no push.

## 9. Proposed documentation commit (not executed)

```text
docs: prepare public documentation and pre-publication audit
```

Files: `README.md`, `README.es.md`, `CONTRIBUTING.md`,
`SECURITY.md`, `docs/BUILDING.md`, `docs/PUBLIC-ROADMAP.md`,
`docs/architecture/OVERVIEW.md`,
`docs/reports/PUBLISHING-AUDIT.md`, `LICENSE`, `.gitignore`.
**Not executed** — preparing this commit requires explicit
authorisation.

## 10. Final state (M1-PUBLISH-PREP)

**BLOCKED** for M1-PUBLISH at that stage: licence undecided and no
licence file, private local paths / personal email present in
history, and no real screenshots. Superseded by §11.

## 11. M1-PUBLISH-SANITIZE results (2026-12-24)

### 11.1 Initial verification

`main`, HEAD `dc807db64468f11106876c00d7d5ccdbd9ef7acc`, no
remotes, no tags. Working tree held only the M1-PUBLISH-PREP
preparation changes (2 modified files, 6 untracked). Local Git
identity was already the authorised public noreply identity. The
history had never been published (no remote existed).

### 11.2 Backup and history rewrite

A complete backup was taken outside the repository before any
rewrite (working tree including pending preparation documents,
excluding regenerable `build/` and `.dart_tool/`, plus a Git
bundle of all refs), and its restorability was verified (original
HEAD and pending changes present, bundle verified) before
proceeding. Backup location is recorded only in the private
execution report, not in this public document.

The 3 local commits were rewritten with author and committer
identity `NicolasBruna24` /
`229988356+NicolasBruna24@users.noreply.github.com`, preserving
messages, order and original dates. Original → new hashes:

| Original | New | Message |
|---|---|---|
| `652e1ab37aea8840182e7849ff3ac633e4792427` | `609c66afeec6ed0b691dabd8b8a9bcc5974424ef` | feat: establish CastleArq Mobile foundation (M0) |
| `8e2af7d72a2b722b7810af7e28c0d38e7f98b98b` | `6b3bcb232ccf5b9bbc1a70bcd3e736648fd62902` | docs: confirm physical device validation and close M0 |
| `dc807db64468f11106876c00d7d5ccdbd9ef7acc` | `25ca9a7fa49cceb39ebcab8430ed1ceb70cdecb9` | feat: implement local chat experience (M1) |

Pending preparation documents were preserved across the rewrite.
Original refs (`refs/original/`) were deleted, reflogs expired and
`git gc --prune=now` run; `git fsck --full` is clean. The only
ref is `refs/heads/main`.

### 11.3 Sanitisation

In the rewritten history only two files changed relative to the
original HEAD: `README.md` and `docs/reports/M0-FOUNDATION.md`
(absolute home paths → `~`, system JDK path → `$JAVA_HOME`).
Functional code (`lib/`, `test/`, `android/`, `pubspec.yaml`,
`pubspec.lock`) is byte-identical to the pre-rewrite HEAD
(0 diff lines, verified against the backup). Post-rewrite scans
of all history and all tracked files find no personal email, no
absolute private paths, no secret patterns. Remaining private
paths exist only in untracked, gitignored local artefacts
(`.idea/`, `android/local.properties`), which are not part of
the repository.

### 11.4 Licence

See §3 and §4. `LICENSE` added with the full official Apache 2.0
text (terms verified identical to the official file) and a
`Copyright 2026 NicolasBruna24` header. Both READMEs updated.
No `NOTICE` needed. No dependency incompatibility found.

### 11.5 `.gitignore` hardening

See §1. Signing keys, keystores, PEM files and secret-bearing
configuration are ignored; secret-free example files
(`.env.example`, `*.sample`, `*.template`, `*.key.pub`) are
allowed. Verified with `git check-ignore`.

### 11.6 Verification (real results, 2026-12-24)

- `git diff --check`: clean (exit 0).
- `flutter analyze`: no issues found.
- `flutter test`: 39/39 passed.
- History / tracked-file scans for personal email, private
  paths and secret patterns: 0 matches.
- No remote created; no push; no documentation commit made.

### 11.7 Final state after sanitisation

**READY to prepare the documentation commit** (§9 file list).
Residual blockers: effective publication needs a separate
explicit authorisation.
No functional code or dependency was changed in this phase.
