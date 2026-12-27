package dev.nicobrunaf.castlearq_mobile;

import com.google.zxing.BarcodeFormat;
import com.google.zxing.common.BitMatrix;
import com.google.zxing.qrcode.QRCodeWriter;
import java.security.GeneralSecurityException;
import java.security.SecureRandom;
import java.util.Arrays;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;

/** JVM del host. No sustituye la validación de AndroidKeyStore ni de la cámara. */
public final class PairingProbe {
    private static void check(boolean passed) {
        if (!passed) throw new AssertionError();
    }

    private static void reject(SecretKey key, byte[] blob) {
        try {
            CredentialCipher.open(key, blob);
            throw new AssertionError();
        } catch (GeneralSecurityException expected) {
            // Error de integridad, clave o longitud.
        }
    }

    public static void main(String[] args) throws Exception {
        KeyGenerator generator = KeyGenerator.getInstance("AES");
        generator.init(256);
        SecretKey key = generator.generateKey();
        byte[] data = new byte[1024];
        new SecureRandom().nextBytes(data);
        byte[] stored = CredentialCipher.seal(key, data);
        check(Arrays.equals(data, CredentialCipher.open(key, stored)));
        check(!Arrays.equals(stored, CredentialCipher.seal(key, data)));
        reject(generator.generateKey(), stored);
        reject(key, Arrays.copyOf(stored, 25));
        for (int i : new int[]{0, 12, stored.length - 1}) {
            byte[] tampered = stored.clone();
            tampered[i] ^= 1;
            reject(key, tampered);
        }
        System.out.println("AES-GCM: 7 OK");

        int size = 720, stride = 736;
        byte[] y = new byte[stride * size];
        check(PairingQr.decode(y, stride, size, size) == null);
        for (int version : new int[]{1, 2}) {
            String payload = "{\"version\":" + version + ",\"fixture\":\"" + "a".repeat(800) + "\"}";
            BitMatrix qr = new QRCodeWriter().encode(payload, BarcodeFormat.QR_CODE, size, size);
            for (int row = 0; row < size; row++) {
                for (int col = 0; col < size; col++) {
                    y[stride * row + col] = qr.get(col, row) ? 0 : (byte) 255;
                }
            }
            check(payload.equals(PairingQr.decode(y, stride, size, size)));
        }
        System.out.println("ZXing: 3 OK");
    }
}
