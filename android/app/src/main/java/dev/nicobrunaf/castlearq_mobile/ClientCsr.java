package dev.nicobrunaf.castlearq_mobile;

import java.io.IOException;
import java.security.KeyPair;
import javax.security.auth.x500.X500Principal;
import org.bouncycastle.operator.OperatorCreationException;
import org.bouncycastle.operator.jcajce.JcaContentSignerBuilder;
import org.bouncycastle.pkcs.jcajce.JcaPKCS10CertificationRequestBuilder;

/** BC construye PKCS #10. JCA selecciona el firmante compatible con la clave. */
final class ClientCsr {
    static byte[] create(KeyPair pair) throws IOException, OperatorCreationException {
        byte[] der = new JcaPKCS10CertificationRequestBuilder(
                new X500Principal("CN=CastleArq"), pair.getPublic())
                .build(new JcaContentSignerBuilder("SHA256withECDSA").build(pair.getPrivate()))
                .getEncoded();
        if (der.length > 2048) throw new IOException();
        return der;
    }

    private ClientCsr() {}
}
