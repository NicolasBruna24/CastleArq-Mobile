package dev.nicobrunaf.castlearq_mobile;

import java.net.Socket;
import java.security.GeneralSecurityException;
import java.security.KeyStore;
import java.security.Principal;
import java.security.PrivateKey;
import java.security.cert.CertificateException;
import java.security.cert.X509Certificate;
import java.util.Arrays;
import java.util.Collections;
import java.util.Date;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;
import javax.net.ssl.X509ExtendedKeyManager;
import javax.security.auth.x500.X500Principal;

/** Identidad de un único intercambio. No se instala en el almacén de confianza. */
final class ClientIdentity extends X509ExtendedKeyManager {
    static final String PREFIX = "castlearq.lan.client.v2.";
    private static final Pattern UUID = Pattern.compile(
            "[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}");

    static boolean owns(String name) {
        return name != null && name.startsWith(PREFIX)
                && UUID.matcher(name.substring(PREFIX.length())).matches();
    }

    /** Solo sin registro o durante una baja local explícita. */
    static void clear(KeyStore keys, String only) throws GeneralSecurityException {
        for (String name : Collections.list(keys.aliases())) {
            if (owns(name) && (only == null || only.equals(name))) {
                keys.deleteEntry(name);
                require(!keys.containsAlias(name));
            }
        }
    }

    private final String alias;
    private final PrivateKey key;
    private final X509Certificate leaf;
    private final X509Certificate root;
    private Socket target;
    private boolean selected;

    ClientIdentity(KeyStore keys, String alias, byte[] der, String id, long expires,
                   X509Certificate ca) throws GeneralSecurityException {
        require(owns(alias) && UUID.matcher(id).matches() && keys.isKeyEntry(alias));
        this.alias = alias;
        root = ca;
        leaf = LanTls.certificate(der);
        Date now = new Date();
        LanTls.profile(leaf, now);
        require(leaf.getIssuerX500Principal().equals(ca.getSubjectX500Principal()));
        leaf.verify(ca.getPublicKey());
        require(leaf.getNotAfter().getTime() == expires
                && expires - leaf.getNotBefore().getTime() == TimeUnit.DAYS.toMillis(30)
                && !leaf.getNotBefore().before(ca.getNotBefore())
                && !leaf.getNotAfter().after(ca.getNotAfter()));
        require(("CN=" + id).equals(leaf.getSubjectX500Principal().getName(X500Principal.RFC2253)));
        require(leaf.getBasicConstraints() == -1 && leaf.getCriticalExtensionOIDs() != null
                && leaf.getCriticalExtensionOIDs().size() == 2
                && leaf.getCriticalExtensionOIDs().contains("2.5.29.19")
                && leaf.getCriticalExtensionOIDs().contains("2.5.29.15")
                && leaf.getExtensionValue("2.5.29.17") == null
                && Collections.singletonList("1.3.6.1.5.5.7.3.2").equals(leaf.getExtendedKeyUsage()));
        boolean[] usage = leaf.getKeyUsage();
        require(usage != null && usage.length > 0 && usage[0]);
        for (int i = 1; i < usage.length; i++) require(!usage[i]);
        require(keys.getCertificate(alias) != null && Arrays.equals(
                keys.getCertificate(alias).getPublicKey().getEncoded(), leaf.getPublicKey().getEncoded()));
        java.security.Key handle = keys.getKey(alias, null);
        require(handle instanceof PrivateKey && "EC".equals(handle.getAlgorithm()));
        key = (PrivateKey) handle;
    }

    private static void require(boolean ok) throws CertificateException {
        if (!ok) throw new CertificateException();
    }

    void bind(Socket socket, X509Certificate ca) throws CertificateException {
        require(target == null && ca.equals(root));
        target = socket;
    }

    void verifySent(java.security.cert.Certificate[] chain) throws CertificateException {
        require(selected && chain != null && chain.length > 0 && leaf.equals(chain[0]));
    }

    @Override public String chooseClientAlias(String[] types, Principal[] issuers, Socket socket) {
        if (target == null || target != socket || types == null || !Arrays.asList(types).contains("EC")
                || (issuers != null && issuers.length > 0
                && !Arrays.asList(issuers).contains(root.getSubjectX500Principal()))) return null;
        selected = true;
        return alias;
    }

    @Override public PrivateKey getPrivateKey(String name) {
        return selected && alias.equals(name) ? key : null;
    }

    @Override public X509Certificate[] getCertificateChain(String name) {
        // La raíz ya está en Core.
        return selected && alias.equals(name) ? new X509Certificate[]{leaf} : null;
    }

    @Override public String[] getClientAliases(String type, Principal[] issuers) { return null; }
    @Override public String[] getServerAliases(String type, Principal[] issuers) { return null; }
    @Override public String chooseServerAlias(String type, Principal[] issuers, Socket socket) {
        return null;
    }
}
