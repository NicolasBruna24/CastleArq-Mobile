package dev.nicobrunaf.castlearq_mobile;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.net.InetAddress;
import java.net.Socket;
import java.security.GeneralSecurityException;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.KeyStore;
import java.security.Principal;
import java.security.cert.Certificate;
import java.security.cert.CertificateException;
import java.security.cert.X509Certificate;
import java.security.spec.ECGenParameterSpec;
import java.util.Arrays;
import java.util.Base64;
import java.util.UUID;

/** Clave JVM efímera. Solo se intercambian la CSR y certificados públicos. */
public final class ClientProbe {
    private static final String ALIAS = ClientIdentity.PREFIX + UUID.randomUUID();

    static void check(boolean condition) {
        if (!condition) throw new AssertionError();
    }

    public static void main(String[] args) throws Exception {
        var generator = KeyPairGenerator.getInstance("EC");
        generator.initialize(new ECGenParameterSpec("secp256r1"));
        KeyPair pair = generator.generateKeyPair();
        System.out.println(Base64.getUrlEncoder().withoutPadding().encodeToString(ClientCsr.create(pair)));
        System.out.println(LanTls.fingerprint(pair.getPublic().getEncoded()));

        var in = new BufferedReader(new InputStreamReader(System.in));
        byte[] der = Base64.getDecoder().decode(in.readLine());
        X509Certificate ca = LanTls.root(der, LanTls.fingerprint(der));
        String id = in.readLine();
        long expiry = Long.parseLong(in.readLine());
        byte[] good = Base64.getDecoder().decode(in.readLine());
        var keys = KeyStore.getInstance("PKCS12");
        keys.load(null, null);
        var cert = LanTls.certificate(good);
        var chain = new Certificate[]{cert};
        keys.setKeyEntry(ALIAS, pair.getPrivate(), null, chain);
        var wrong = in.readLine();
        while (!wrong.equals("end")) {
            try {
                new ClientIdentity(keys, ALIAS, Base64.getDecoder().decode(wrong), id, expiry, ca);
                throw new AssertionError("Hoja incorrecta aceptada");
            } catch (GeneralSecurityException expected) {}
            wrong = in.readLine();
        }
        for (String name : new String[]{"castlearq.lan.device.v1", ClientIdentity.PREFIX + "foreign",
                ClientIdentity.PREFIX + UUID.randomUUID()}) {
            keys.setKeyEntry(name, pair.getPrivate(), null, chain);
        }
        var identity = new ClientIdentity(keys, ALIAS, good, id, expiry, ca);
        try (Socket chosen = new Socket(); Socket other = new Socket()) {
            identity.bind(chosen, ca);
            var ec = new String[]{"EC"};
            check(identity.chooseClientAlias(ec, null, other) == null);
            check(identity.chooseClientAlias(new String[]{"RSA"}, null, chosen) == null);
            check(identity.chooseClientAlias(ec, new Principal[]{cert.getSubjectX500Principal()}, chosen) == null);
            check(identity.getPrivateKey(ALIAS) == null);
            check(ALIAS.equals(identity.chooseClientAlias(ec, null, chosen)));
            check(identity.getPrivateKey("foreign") == null && identity.getPrivateKey(ALIAS) != null);
            check(identity.getCertificateChain("foreign") == null);
            check(Arrays.equals(chain, identity.getCertificateChain(ALIAS)));
        }
        System.out.println("validated");
        if (args.length == 1 && args[0].equals("validate")) return;
        for (String mode : new String[]{"mutual", "incremental", "missing", "anonymous"}) {
            int port = Integer.parseInt(in.readLine());
            var client = mode.equals("anonymous") ? null : new ClientIdentity(keys, ALIAS, good, id, expiry, ca);
            try (Socket raw = new Socket(InetAddress.getByAddress(new byte[]{127,0,0,1}), port)) {
                int[] received = {0};
                LanTls.FragmentSink sink = mode.equals("incremental") ? bytes -> {
                    check(bytes.length > 0 && bytes.length <= 8192);
                    if (received[0] == 0) {
                        check(Arrays.equals(bytes, new byte[]{43}));
                        System.out.println("fragment");
                    }
                    received[0] += bytes.length;
                } : null;
                byte[] result = LanTls.exchange(raw, "192.168.247.23", port, der, LanTls.fingerprint(der),
                        new byte[]{42}, expiry, 6000, client, sink, socket -> {});
                if (sink != null) check(received[0] == 32769 && result.length == 0);
                else check(!mode.equals("missing") && Arrays.equals(result, new byte[]{43}));
            } catch (CertificateException e) {
                if (!mode.equals("missing")) throw e;
            }
            System.out.println(mode);
        }
        ClientIdentity.clear(keys, ALIAS);
        check(keys.size() == 3 && !keys.containsAlias(ALIAS));
        try {
            new ClientIdentity(keys, ALIAS, good, id, expiry, ca);
            throw new AssertionError("Alias ausente");
        } catch (GeneralSecurityException expected) {}
        ClientIdentity.clear(keys, null);
        check(keys.size() == 2 && keys.containsAlias("castlearq.lan.device.v1")
                && keys.containsAlias(ClientIdentity.PREFIX + "foreign"));
        System.out.println("cleanup");
    }
}
