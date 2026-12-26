package dev.nicobrunaf.castlearq_mobile;

import java.security.GeneralSecurityException;
import java.util.Arrays;
import javax.crypto.Cipher;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

/** Formato privado v1: IV de 96 bits seguido del criptograma y etiqueta de GCM. */
final class CredentialCipher {
    private static final String ALGORITHM = "AES/GCM/NoPadding";
    private static final int IV_SIZE = 12;

    static byte[] seal(SecretKey key, byte[] clear) throws GeneralSecurityException {
        Cipher cipher = Cipher.getInstance(ALGORITHM);
        cipher.init(Cipher.ENCRYPT_MODE, key);
        byte[] iv = cipher.getIV();
        if (iv.length != IV_SIZE) throw new GeneralSecurityException();
        byte[] encrypted = cipher.doFinal(clear);
        byte[] result = Arrays.copyOf(iv, IV_SIZE + encrypted.length);
        System.arraycopy(encrypted, 0, result, IV_SIZE, encrypted.length);
        return result;
    }

    static byte[] open(SecretKey key, byte[] encrypted) throws GeneralSecurityException {
        if (encrypted.length <= IV_SIZE + 16) throw new GeneralSecurityException();
        Cipher cipher = Cipher.getInstance(ALGORITHM);
        cipher.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(128, encrypted, 0, IV_SIZE));
        return cipher.doFinal(encrypted, IV_SIZE, encrypted.length - IV_SIZE);
    }
}
