package dev.nicobrunaf.castlearq_mobile;

import java.io.IOException;
import java.net.InetAddress;
import java.net.Socket;
import java.net.SocketTimeoutException;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.security.GeneralSecurityException;
import java.util.Arrays;
import javax.net.ssl.SSLException;

/** El TCP de pruebas solo admite loopback. Se ejecuta LanTls de producción. */
public final class LanTlsProbe {
    public static void main(String[] args) throws Exception {
        int port = Integer.parseInt(args[0]);
        byte[] ca = Files.readAllBytes(Paths.get(args[1]));
        String scenario = args[3];
        String outcome;
        Socket tcp = new Socket(InetAddress.getByAddress(new byte[]{127, 0, 0, 1}), port);
        try {
            byte[] result = LanTls.exchange(tcp, "192.168.247.23", port, ca, args[2],
                    new byte[]{42}, scenario.equals("expiredRequest") ? 0 : Long.MAX_VALUE,
                    scenario.equals("timeout") ? 1800 : 6000, null, socket -> {});
            if (result.length == 0) outcome = "disconnect";
            else if (Arrays.equals(result, new byte[]{43})) outcome = "ok";
            else throw new AssertionError();
        } catch (SocketTimeoutException e) {
            outcome = "timeout";
        } catch (LanTls.TooLarge e) {
            outcome = "tooLarge";
        } catch (LanTls.Expired e) {
            outcome = "expiredRequest";
        } catch (GeneralSecurityException | SSLException e) {
            outcome = "identity";
        } catch (IOException e) {
            outcome = "io";
        }
        if (!tcp.isClosed()) throw new AssertionError("Socket abierto");
        System.out.println(outcome);
    }
}
