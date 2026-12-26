"""Pruebas JSSE con certificados efímeros y un servidor TLS solo en loopback."""
import hashlib
import ipaddress
import os
import socket
import ssl
import subprocess
import tempfile
from datetime import datetime, timedelta, timezone
from pathlib import Path

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec

ROOT = Path(__file__).resolve().parents[2]
PACKAGE = "dev.nicobrunaf.castlearq_mobile"
SOURCE = ROOT / "android/app/src/main/java" / PACKAGE.replace(".", "/") / "LanTls.java"
PEM = serialization.Encoding.PEM


def key():
    return ec.generate_private_key(ec.SECP256R1())


def certificate(public, signer, root, case):
    now = datetime.now(timezone.utc)
    name = "CA" if root else "Leaf"
    start = 1 if case == "future" + name else -2
    end = -1 if case == "expired" + name else 2
    ca = x509.Name([x509.NameAttribute(x509.NameOID.COMMON_NAME, "Temporary CA")])
    subject = ca if root else x509.Name([x509.NameAttribute(x509.NameOID.COMMON_NAME, "LAN")])
    path = (1 if case == "path" else 0) if root else None
    cert = (x509.CertificateBuilder().subject_name(subject).issuer_name(ca)
            .public_key(public).serial_number(x509.random_serial_number())
            .not_valid_before(now + timedelta(hours=start))
            .not_valid_after(now + timedelta(hours=end))
            .add_extension(x509.BasicConstraints(root, path), critical=True)
            .add_extension(x509.KeyUsage(not root, False, False, False, False,
                                         root, root, False, False), critical=True))
    if not root:
        ip = "192.168.247.24" if case == "san" else "192.168.247.23"
        san = x509.DNSName(ip) if case == "dns" else x509.IPAddress(ipaddress.ip_address(ip))
        cert = cert.add_extension(x509.SubjectAlternativeName([san]), critical=False)
        if case != "missingUsage":
            usage = (x509.ExtendedKeyUsageOID.CLIENT_AUTH if case == "client"
                     else x509.ExtendedKeyUsageOID.SERVER_AUTH)
            cert = cert.add_extension(x509.ExtendedKeyUsage([usage]), critical=False)
    return cert.sign(signer, hashes.SHA256())


def run_case(work, ca_key, case, expected, ca=None):
    if ca is None:
        ca = certificate(ca_key.public_key(), key() if case == "badSelf" else ca_key, True, case)
    der = ca.public_bytes(serialization.Encoding.DER)
    if case == "extraDer":
        der += b'\x00'
    (work / "ca.der").write_bytes(der)
    pin = hashlib.sha256(der).hexdigest()
    if case == "pin":
        pin = pin[:-1] + ("0" if pin[-1] != "0" else "1")

    leaf_key = key()
    leaf = certificate(leaf_key.public_key(), key() if case == "wrongCA" else ca_key, False, case)
    material = work / "temporary.pem"
    material.write_bytes(leaf.public_bytes(PEM) + leaf_key.private_bytes(
        PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(material)
    context.minimum_version = context.maximum_version = (
        ssl.TLSVersion.TLSv1_2 if case == "tls12" else ssl.TLSVersion.TLSv1_3)
    context.set_alpn_protocols(["h2" if case == "alpn" else "http/1.1"])
    received = False
    with socket.socket() as listener:
        listener.settimeout(10)
        listener.bind(("127.0.0.1", 0))
        listener.listen(1)
        cmd = ["java", "-cp", str(work), PACKAGE + ".LanTlsProbe",
               str(listener.getsockname()[1]), str(work / "ca.der"), pin, case]
        with subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True) as probe:
            raw, _ = listener.accept()
            with raw:
                raw.settimeout(8)
                try:
                    if case == "plaintext":
                        assert raw.recv(4096).startswith(b'\x16\x03')  # ClientHello
                        raw.sendall(b'HTTP/1.1 200 OK\r\nContent-Length: 0\r\n\r\n')
                    else:
                        with context.wrap_socket(raw, server_side=True) as tls:
                            data = tls.recv(2)
                            received = bool(data)
                            if received:
                                assert data == b'*'
                                assert tls.version() == "TLSv1.3"
                                assert tls.selected_alpn_protocol() == "http/1.1"
                                if case == "timeout":
                                    tls.recv(1)
                                elif case == "tooLarge":
                                    tls.sendall(bytes(12289))
                                elif case != "disconnect":
                                    tls.sendall(b'+')
                except (ssl.SSLError, ConnectionError):
                    pass  # El cliente cierra al rechazar la identidad o el protocolo.
            output, _ = probe.communicate(timeout=10)
            assert probe.returncode == 0 and output.strip() == expected, (case, output)
            assert received == (expected in {"ok", "timeout", "tooLarge", "disconnect"}), case
    print(case, "OK")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        # RequiresApi se resuelve con las anotaciones ya usadas por el APK.
        cache = Path(os.getenv("GRADLE_USER_HOME", Path.home() / ".gradle")) / "caches/modules-2/files-2.1"
        jars = [max((cache / name).glob("*/*/*.jar")) for name in (
            "androidx.annotation/annotation-jvm", "org.jetbrains.kotlin/kotlin-stdlib")]
        subprocess.run(["javac", "--release", "17", "-cp", os.pathsep.join(map(str, jars)),
                        "-d", folder, str(SOURCE),
                        str(Path(__file__).with_name("LanTlsProbe.java"))], check=True)
        ca_key = key()
        stable = certificate(ca_key.public_key(), ca_key, True, "ok")
        for case in ("ok", "rotatedLeaf"):
            run_case(work, ca_key, case, "ok", stable)
        for case in ("timeout", "tooLarge", "disconnect", "expiredRequest"):
            run_case(work, ca_key, case, case)
        for case in ("pin", "wrongCA", "badSelf", "path", "extraDer", "expiredCA",
                     "futureCA", "expiredLeaf", "futureLeaf", "san", "dns", "client",
                     "missingUsage", "tls12", "alpn", "plaintext"):
            run_case(work, ca_key, case, "identity")
