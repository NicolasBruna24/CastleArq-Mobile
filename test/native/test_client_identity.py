"""CSR de producción, hojas de prueba y mTLS real en loopback. No usa Keystore Android."""
import base64
import hashlib
import os
import socket
import ssl
import subprocess
import tempfile
from datetime import datetime, timedelta, timezone
from pathlib import Path

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization

from test_lan_tls import PACKAGE, PEM, SOURCE, certificate, key

DER = serialization.Encoding.DER
DEVICE = "00000000-0000-4000-8000-000000000001"


def leaf(ca, signer, public, start, case):
    subject = x509.Name([x509.NameAttribute(x509.NameOID.COMMON_NAME,
                                           DEVICE if case != "subject" else DEVICE + "a")])
    usage = x509.ExtendedKeyUsageOID
    builder = (x509.CertificateBuilder().subject_name(subject).issuer_name(ca.subject)
               .public_key(key().public_key() if case == "spki" else public)
               .serial_number(x509.random_serial_number())
               .not_valid_before(start + timedelta(seconds=60 if case == "future" else 0))
               .not_valid_after(start + timedelta(days=29 if case == "expiry" else 30))
               .add_extension(x509.BasicConstraints(case == "ca", None), case != "noncritical")
               .add_extension(x509.KeyUsage(True, case == "extraUsage", False, False, False,
                                            False, False, False, False), True)
               .add_extension(x509.ExtendedKeyUsage([usage.SERVER_AUTH if case == "eku"
                                                    else usage.CLIENT_AUTH]), False))
    if case == "san":
        builder = builder.add_extension(x509.SubjectAlternativeName([x509.DNSName("example.invalid")]), False)
    if case == "critical":
        builder = builder.add_extension(x509.UnrecognizedExtension(x509.ObjectIdentifier("1.2.3.4"), b"x"), True)
    data = builder.sign(key() if case == "issuer" else signer, hashes.SHA256()).public_bytes(DER)
    return data + b"0" if case == "trailing" else data


def exercise(work, probe):
    def send(value):
        print(base64.b64encode(value).decode() if isinstance(value, bytes) else value,
              file=probe.stdin, flush=True)

    def receive():
        line = probe.stdout.readline()
        assert line
        return line.strip()

    encoded = receive()
    csr = x509.load_der_x509_csr(base64.urlsafe_b64decode(encoded + "==="))
    assert len(encoded) <= 2731 and csr.is_signature_valid and not csr.attributes and not csr.extensions
    assert csr.signature_algorithm_oid == x509.SignatureAlgorithmOID.ECDSA_WITH_SHA256
    assert csr.public_key().curve.name == "secp256r1"
    assert csr.subject.rfc4514_string() == "CN=CastleArq"
    assert base64.urlsafe_b64encode(csr.public_bytes(DER)).rstrip(b"=").decode() == encoded
    spki = csr.public_key().public_bytes(DER, serialization.PublicFormat.SubjectPublicKeyInfo)
    assert receive() == hashlib.sha256(spki).hexdigest()

    now = datetime.now(timezone.utc).replace(microsecond=0)
    signer = key()
    ca = certificate(signer.public_key(), signer, True, "long")
    send(ca.public_bytes(DER))
    send(DEVICE)
    send(int((now + timedelta(days=30)).timestamp()) * 1000)
    good = leaf(ca, signer, csr.public_key(), now, "ok")
    send(good)
    cases = ("spki", "issuer", "subject", "ca", "noncritical", "extraUsage", "eku", "san",
             "critical", "expiry", "future", "trailing")
    for case in cases:
        send(leaf(ca, signer, csr.public_key(), now, case))
    send("end")
    assert receive() == "validated"
    print("CSR, SPKI, selección y hoja válidas. Rechazos:", len(cases))

    server = key()
    material = work / "server.pem"
    material.write_bytes(certificate(server.public_key(), signer, False, "ok").public_bytes(PEM)
                         + server.private_bytes(PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
    for mode in ("mutual", "incremental", "missing", "anonymous"):
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.minimum_version = context.maximum_version = ssl.TLSVersion.TLSv1_3
        context.load_cert_chain(material)
        context.load_verify_locations(cadata=ca.public_bytes(PEM).decode())
        context.set_alpn_protocols(["http/1.1"])
        if mode != "missing":
            context.verify_mode = ssl.CERT_OPTIONAL
        with socket.socket() as listener:
            listener.settimeout(8)
            listener.bind(("127.0.0.1", 0))
            listener.listen(1)
            send(listener.getsockname()[1])
            raw, _ = listener.accept()
            raw.settimeout(8)
            with context.wrap_socket(raw, server_side=True) as tls:
                assert tls.getpeercert(binary_form=True) == (good if mode in ("mutual", "incremental") else None)
                if mode == "missing":
                    assert not tls.recv(1)
                else:
                    assert tls.recv(1) == b"*"
                    tls.sendall(b"+")
                    if mode == "incremental":
                        assert receive() == "fragment"
                        tls.sendall(b"x" * 32768)
            assert receive() == mode
            print(mode, "OK")
    assert receive() == "cleanup"
    print("Alias perdido, limpieza selectiva y huérfanos OK")


def run(check=exercise, *args):
    cache = Path(os.getenv("GRADLE_USER_HOME", Path.home() / ".gradle"))
    bc = cache / "caches/modules-2/files-2.1/org.bouncycastle"
    jars = [jar for module in ("bcpkix", "bcutil", "bcprov")
            for jar in bc.glob(f"{module}-jdk18on/1.86/*/{module}-jdk18on-1.86.jar")]
    assert len(jars) == 3, "Compilar primero el APK con las dependencias autorizadas"
    with tempfile.TemporaryDirectory() as folder:
        cp = os.pathsep.join([folder, *map(str, jars)])
        subprocess.run(["javac", "--release", "17", "-cp", cp, "-d", folder, SOURCE,
                        SOURCE.with_name("ClientIdentity.java"), SOURCE.with_name("ClientCsr.java"),
                        Path(__file__).with_name("ClientProbe.java")], check=True)
        with subprocess.Popen(["java", "-cp", cp, PACKAGE + ".ClientProbe", *args],
                              stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True) as process:
            check(Path(folder), process)
            assert process.wait(timeout=10) == 0


if __name__ == "__main__":
    run()
