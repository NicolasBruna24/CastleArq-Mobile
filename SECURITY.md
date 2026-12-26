# Security Policy

## Security boundaries in M2

[Mobile M2](docs/reports/M2-CLOSE.md) supports one workstation on a
directly connected private LAN. HTTPS with TLS 1.3 protects pairing,
authentication, status and capabilities. Chat replies are simulated
locally. Messages and theme preferences stay in memory. There is no
Internet access to the workstation or remote inference.

- Keep invitations private. Check the address, port and full CA fingerprint
  against the workstation console before sending the invitation. Compare
  the eight digits and fingerprint on both screens before approval. Cancel
  on any mismatch. A changed CA requires a new trust decision.
- New devices start without permissions. The owner controls `status.read`
  and `capabilities.read` in Core. The UI shows the last authenticated
  check. It cannot instantly detect a shutdown or revocation.
- A key managed by Android Keystore protects the device record with
  AES-256-GCM. The access token stays in memory. A copied Bearer token
  remains usable within its scope until it expires or is invalidated.
  Mutual TLS or proof of possession remains to be evaluated before
  enabling remote inference.
- If a phone or credential is lost, revoke the device in Core. Unlinking
  in Mobile deletes the local record and key. Only the owner can revoke
  the server-side registration. A 401 alone cannot establish revocation.
- Keep QR invitations, comparison codes, tokens, private network addresses
  and device identifiers out of reports, screenshots and logs.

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
