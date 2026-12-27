# Security Policy

## Security boundaries in M3

[Mobile M3](docs/reports/M3-CLOSE.md) supports one workstation on a
directly connected private LAN. The local demo keeps messages on the
phone. Selecting **Chat real** sends prompts to the authorised Core
workstation over LAN v2. Core runs the model and holds the session
context. Mobile keeps both conversations in memory. Internet access
and remote power controls are unavailable.

- Keep invitations private. Before sending an invitation, verify the IP,
  port and full CA fingerprint against the workstation console. Before
  approval, compare the eight digits, the CA fingerprint and, for v2,
  the device public key fingerprint. Cancel on any mismatch. A changed
  CA requires a new trust decision.
- Both versions use TLS 1.3 with the verified workstation CA. LAN v1
  is limited to pairing, authentication and status and capability checks.
  A copied v1 Bearer token can be used within its scope until invalidated
  or expired. Switching to v2 requires a new pairing.
- Each v2 pairing creates a P-256 signing key in Android Keystore.
  Initial enrolment submits a certificate request. From activation
  onwards, mutual TLS 1.3 requires the matching client certificate and
  private key in addition to the applicable token. The private key stays
  in Keystore. Hardware backing was not verified.
- A separate Android Keystore key protects the private device record with
  AES-256-GCM. The short-lived access token stays in memory. Renewing it
  invalidates existing sessions and their context.
- Devices start without permissions. The owner grants access in Core,
  enables inference and publishes an admitted model for that device.
  Connection status reflects the last authenticated check. Shutdown and
  revocation may only become visible on revalidation.
- Treat streamed text as provisional until the turn is confirmed. After
  interruption, check the session before sending again. A pending
  cancellation or a disconnected stream does not prove engine release.
  Check Core if closure remains unconfirmed.
- If a phone or credential is lost, revoke the device in Core. Unlinking
  in Mobile deletes the local record and app keys. Only the owner can
  revoke the server registration. A 401 alone cannot establish revocation.
- Keep QR invitations, comparison codes, tokens, private network addresses,
  sensitive prompts and device identifiers out of reports, screenshots
  and logs.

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
