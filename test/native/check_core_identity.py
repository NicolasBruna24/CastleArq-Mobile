"""Comprobación opcional sin sockets. Usar python3 -B y Core de referencia en PYTHONPATH."""
import base64
import json
import time
from hashlib import sha256
from types import SimpleNamespace
from unittest.mock import patch

from castlearq.lan import certificates
from castlearq.lan.pairing import Pairing, Refused, Route
from test_client_identity import DER, certificate, key, run


def check(_, probe):
    signer = key()
    ca = certificate(signer.public_key(), signer, True, "long")
    der = ca.public_bytes(DER)
    pin = sha256(der).hexdigest()

    # Sustituir exclusivamente la custodia en disco y el acceso al llavero.
    class MemoryStore:
        devices = []
        used_keys = set()

        def load(self, now):
            return self.devices

        def save(self, records, now, *, administrative=False):
            self.devices = records
            self.used_keys.update(d.key_sha256 for d in records)

        def _issue_client(self, client, device_id, issued):
            with patch.object(certificates, "_load_root", return_value=(pin, ca, signer)):
                return certificates._issue_client(None, None, pin, client, device_id,
                                                  issued, issued + 30 * 86400)

    def unauthorized(action):
        try:
            action()
        except Refused as error:
            assert error.status == 401
        else:
            raise AssertionError("Core aceptó un cruce de identidad")

    store = MemoryStore()
    endpoint = SimpleNamespace(address="127.0.0.1", port=18443)
    owner = Pairing(store, pin, der, endpoint, time.time() + 3600)
    invitation = json.loads(owner.invite(2))
    pending = owner.request("test", {
        "comparison_code": "00000001", "invitation": invitation["invitation"],
        "csr_der": probe.stdout.readline().strip(),
    }, version=2)
    fingerprint = probe.stdout.readline().strip()
    assert pending.client.fingerprint == fingerprint
    owner.decide(pending.reference, approve=True, fingerprint=pin, key_fingerprint=fingerprint)
    device = owner.finish(pending)
    issued = base64.urlsafe_b64decode(device["client_cert_der"] + "===")
    ident = device["device_id"]
    for item in (base64.b64encode(der).decode(), ident, owner.unconfirmed.expires * 1000,
                 base64.b64encode(issued).decode(), "end"):
        print(item, file=probe.stdin, flush=True)
    assert probe.stdout.readline().strip() == "validated"
    print("Core aceptó la CSR y SPKI de Mobile. Mobile validó la hoja emitida por Core.")

    correct = sha256(issued).hexdigest()
    other = sha256(store._issue_client(pending.client, ident, owner.unconfirmed.issued)).hexdigest()

    def connect(cert=correct, version=2):
        return owner.connect("device", device["device_token"], version=version, certificate=cert)["access_token"]

    def read(token, cert=correct, version=2, route=Route.STATUS):
        return owner.read("access", token, route, version=version, certificate=cert)[1]

    unauthorized(lambda: connect(None))
    unauthorized(lambda: connect(other))
    unauthorized(lambda: connect(None, 1))
    connect()
    owner.set_permissions(ident, ["capabilities.read", "status.read"])
    first = connect()
    unauthorized(lambda: read(first, None))
    unauthorized(lambda: read(first, other))
    unauthorized(lambda: read(first, None, 1))
    assert read(first)["api_version"] == 2
    assert read(first, route=Route.CAPABILITIES)["capabilities"] == ["capabilities.read", "status.read"]
    second = connect()
    unauthorized(lambda: read(first))
    assert read(second)["status"] == "ready"
    owner.revoke(ident)
    unauthorized(lambda: read(second))
    unauthorized(connect)
    print("Ambos tokens vinculados a la hoja exacta. Versiones, renovación y revocación OK.")


if __name__ == "__main__":
    run(check, "validate")
