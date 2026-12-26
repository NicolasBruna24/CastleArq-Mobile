package dev.nicobrunaf.castlearq_mobile;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.Socket;
import java.net.SocketTimeoutException;
import java.security.AlgorithmParameters;
import java.security.GeneralSecurityException;
import java.security.KeyStore;
import java.security.MessageDigest;
import java.security.cert.CertificateException;
import java.security.cert.CertificateFactory;
import java.security.cert.X509Certificate;
import java.security.interfaces.ECPublicKey;
import java.security.spec.ECGenParameterSpec;
import java.security.spec.ECParameterSpec;
import java.util.Arrays;
import java.util.Date;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLParameters;
import javax.net.ssl.SSLSession;
import javax.net.ssl.SSLSocket;
import javax.net.ssl.TrustManagerFactory;

/** JSSE en Android 29+. Sin estado compartido, caché de sesiones ni CA del sistema. */
final class LanTls {
    private static final int RESPONSE_LIMIT = 8192 + 4096;
    private static final String HTTP = "http/1.1";
    private static final String TLS = "TLSv1.3";

    static final class Expired extends IOException {}
    static final class TooLarge extends IOException {}

    private static void require(boolean condition) throws CertificateException {
        if (!condition) throw new CertificateException();
    }

    private static void profile(X509Certificate cert, Date now) throws GeneralSecurityException {
        cert.checkValidity(now);
        require(now.before(cert.getNotAfter()) && !cert.hasUnsupportedCriticalExtension());
        require("1.2.840.10045.4.3.2".equals(cert.getSigAlgOID())); // ECDSA con SHA-256
        require(cert.getPublicKey() instanceof ECPublicKey);
        ECParameterSpec actual = ((ECPublicKey) cert.getPublicKey()).getParams();
        AlgorithmParameters ec = AlgorithmParameters.getInstance("EC");
        ec.init(new ECGenParameterSpec("secp256r1"));
        ECParameterSpec expected = ec.getParameterSpec(ECParameterSpec.class);
        require(expected.getCurve().equals(actual.getCurve())
                && expected.getGenerator().equals(actual.getGenerator())
                && expected.getOrder().equals(actual.getOrder())
                && expected.getCofactor() == actual.getCofactor());
    }

    static X509Certificate root(byte[] der, String pin) throws GeneralSecurityException {
        require(der.length > 0 && der.length <= 4096 && pin.matches("[0-9a-f]{64}"));
        StringBuilder hex = new StringBuilder();
        for (byte b : MessageDigest.getInstance("SHA-256").digest(der)) {
            hex.append(String.format(Locale.ROOT, "%02x", b & 255));
        }
        require(pin.contentEquals(hex));
        X509Certificate ca = (X509Certificate) CertificateFactory.getInstance("X.509")
                .generateCertificate(new ByteArrayInputStream(der));
        require(Arrays.equals(der, ca.getEncoded()));
        profile(ca, new Date());
        require(ca.getSubjectX500Principal().equals(ca.getIssuerX500Principal()));
        ca.verify(ca.getPublicKey());
        boolean[] usage = ca.getKeyUsage();
        require(ca.getBasicConstraints() == 0 && usage != null && usage.length >= 7
                && usage[5] && usage[6] && ca.getCriticalExtensionOIDs() != null
                && ca.getCriticalExtensionOIDs().contains("2.5.29.19")
                && ca.getCriticalExtensionOIDs().contains("2.5.29.15"));
        return ca;
    }

    private static SSLContext context(X509Certificate ca) throws GeneralSecurityException, IOException {
        KeyStore anchors = KeyStore.getInstance(KeyStore.getDefaultType());
        anchors.load(null, null);
        anchors.setCertificateEntry("workstation", ca);
        TrustManagerFactory trust = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm());
        trust.init(anchors);
        SSLContext context = SSLContext.getInstance("TLS");
        context.init(null, trust.getTrustManagers(), null);
        return context;
    }

    @androidx.annotation.RequiresApi(29)
    private static void verifyPeer(SSLSocket socket, String ip, X509Certificate ca)
            throws GeneralSecurityException, IOException {
        socket.setEnabledProtocols(new String[]{TLS});
        SSLParameters params = socket.getSSLParameters();
        params.setEndpointIdentificationAlgorithm("HTTPS");
        params.setApplicationProtocols(new String[]{HTTP});
        socket.setSSLParameters(params);
        socket.startHandshake();
        SSLSession session = socket.getSession();
        require(TLS.equals(session.getProtocol()) && HTTP.equals(socket.getApplicationProtocol()));
        X509Certificate leaf = (X509Certificate) session.getPeerCertificates()[0];
        Date now = new Date();
        profile(ca, now);
        profile(leaf, now);
        require(leaf.getIssuerX500Principal().equals(ca.getSubjectX500Principal()));
        leaf.verify(ca.getPublicKey());
        boolean[] usage = leaf.getKeyUsage();
        require(leaf.getBasicConstraints() == -1 && usage != null && usage.length > 0 && usage[0]);
        require(leaf.getExtendedKeyUsage() != null
                && leaf.getExtendedKeyUsage().contains("1.3.6.1.5.5.7.3.1"));
        require(leaf.getSubjectAlternativeNames() != null);
        for (List<?> san : leaf.getSubjectAlternativeNames()) {
            if (Integer.valueOf(7).equals(san.get(0)) && ip.equals(san.get(1))) return;
        }
        throw new CertificateException();
    }

    // Core envía Connection: close y close_notify. Limitar incluso antes de
    // interpretar Content-Length y exigir el framing exacto después en Dart.
    private static byte[] read(InputStream input) throws IOException {
        ByteArrayOutputStream response = new ByteArrayOutputStream();
        byte[] buffer = new byte[2048];
        int count;
        while ((count = input.read(buffer)) != -1) {
            if (response.size() + count > RESPONSE_LIMIT) throw new TooLarge();
            response.write(buffer, 0, count);
        }
        return response.toByteArray();
    }

    /** Recibe un TCP conectado. El plazo absoluto cubre también escritura y goteo. */
    @androidx.annotation.RequiresApi(29)
    static byte[] exchange(Socket raw, String ip, int port, byte[] der, String pin,
                           byte[] request, long expiresAt, int timeoutMs)
            throws GeneralSecurityException, IOException {
        ScheduledExecutorService timer = Executors.newSingleThreadScheduledExecutor();
        AtomicBoolean timedOut = new AtomicBoolean();
        try (Socket owned = raw) {
            timer.schedule(() -> {
                timedOut.set(true);
                try { raw.close(); } catch (IOException ignored) {}
            }, timeoutMs, TimeUnit.MILLISECONDS);
            X509Certificate ca = root(der, pin);
            try (SSLSocket tls = (SSLSocket) context(ca).getSocketFactory()
                    .createSocket(owned, ip, port, true)) {
                tls.setSoTimeout(5000);
                verifyPeer(tls, ip, ca);
                tls.setSoTimeout(timeoutMs);
                if (System.currentTimeMillis() >= expiresAt) throw new Expired();
                tls.getOutputStream().write(request);
                tls.getOutputStream().flush();
                return read(tls.getInputStream());
            }
        } finally {
            timer.shutdownNow();
            if (timedOut.get()) throw new SocketTimeoutException();
        }
    }

    private LanTls() {}
}
