# Security Policy

## Current security posture (M0/M1)

CastleArq Mobile is experimental / pre-alpha and, as of M1, is a
local demonstration only:

- It makes **no network calls** and contacts no server.
- It stores **no data**: conversations and theme preferences live in
  memory only and are lost on restart.
- It holds **no credentials, tokens, or private endpoints**.
- Replies come from a local mock provider; no real model runs on the
  device.

Because there is no network, authentication, or persistence yet,
most conventional attack surfaces do not exist in this version.
Future phases (connectivity, pairing, remote access) will revise
this policy before they are implemented.

## Reporting a vulnerability

Once the repository is public on GitHub, please report security
issues privately using GitHub's **private vulnerability reporting**
(Security → Report a vulnerability) instead of a public issue.

The maintainer has not yet published an alternate contact channel;
do not send credentials or sensitive data by email. Include:

- Affected version / commit hash
- Device model and Android version
- Steps to reproduce, with no personal data

## Scope

In scope: this repository's code and documentation. Out of scope:
CastleArq Core, CastleArq Desktop, third-party packages (report
those upstream), and the Flutter/Dart SDKs.
