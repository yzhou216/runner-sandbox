import java.net.*;

public class Net {
    public static void main(String[] a) throws Exception {
        for (String host : new String[] {"127.0.0.1", "::1"}) {
            try (ServerSocket s = new ServerSocket(0, 5, InetAddress.getByName(host))) {
                int port = s.getLocalPort();
                Thread t = new Thread(() -> { try { s.accept().close(); } catch (Exception e) { } });
                t.start();
                try (Socket c = new Socket()) {
                    c.connect(new InetSocketAddress(InetAddress.getByName(host), port), 2000);
                    System.out.println("NET " + host + " ok");
                }
            } catch (Exception e) {
                System.out.println("NET " + host + " fail " + e);
            }
        }
    }
}
