package dev.nicobrunaf.castlearq_mobile;

import com.google.zxing.BinaryBitmap;
import com.google.zxing.DecodeHintType;
import com.google.zxing.PlanarYUVLuminanceSource;
import com.google.zxing.ReaderException;
import com.google.zxing.common.HybridBinarizer;
import com.google.zxing.qrcode.QRCodeReader;
import java.util.Collections;

/** Solo QR, plano de luminancia sin guardar imágenes ni interpretar enlaces. */
final class PairingQr {
    static String decode(byte[] y, int stride, int width, int height) {
        PlanarYUVLuminanceSource source = new PlanarYUVLuminanceSource(
                y, stride, height, 0, 0, width, height, false);
        try {
            return new QRCodeReader().decode(new BinaryBitmap(new HybridBinarizer(source)),
                    Collections.singletonMap(DecodeHintType.CHARACTER_SET, "ISO-8859-1")).getText();
        } catch (ReaderException ignored) {
            return null;
        }
    }
}
