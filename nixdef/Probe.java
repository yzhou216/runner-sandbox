// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

// Connects to a loopback server bound to 127.0.0.1, as Gradle and test
// suites do.  Without -Djava.net.preferIPv4Stack=true the JDK uses a dual
// stack socket, so the connect goes to ::ffff:127.0.0.1.
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;

public class Probe {
  public static void main(String[] args) throws Exception {
    InetAddress lo = InetAddress.getByName("127.0.0.1");
    try (ServerSocket s = new ServerSocket(0, 50, lo)) {
      try (Socket c = new Socket(lo, s.getLocalPort())) {
        System.out.println("java connect OK " + c.getRemoteSocketAddress());
      } catch (Exception e) {
        System.out.println("java connect ERR " + e);
      }
    }
  }
}
