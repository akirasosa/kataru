package kataru.test;

import android.util.Log;
import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.Locale;

/** The server behind the app, in the test itself: two made-up posts, and nothing leaves the phone. */
final class FakeServer {
  /** The app under test is built to call it: see scripts/build-phone-test. */
  private static final int PORT = 8787;

  private static final String JSON = "application/json";
  private static final int WHOLE = -1;

  private final byte[] article;
  private final byte[] audio;

  FakeServer(byte[] article, byte[] audio) throws IOException {
    this.article = article;
    this.audio = audio;
    ServerSocket door = new ServerSocket(PORT, 20, InetAddress.getByName("127.0.0.1"));
    Thread waiting = new Thread(() -> {
      while (true) {
        try {
          Socket caller = door.accept();
          new Thread(() -> serve(caller)).start();
        } catch (IOException e) {
          Log.w("FakeServer", e);
          return;
        }
      }
    });
    waiting.setDaemon(true);
    waiting.start();
  }

  private static String item(String id, String title) {
    return "{\"id\":\"" + id + "\",\"url\":\"https://x.com/a/status/1\",\"status_id\":\"1\",\"note\":\"\","
        + "\"created_at\":\"2026-12-26T06:00:00+09:00\",\"status\":\"done\",\"title\":\"" + title + "\","
        + "\"listened\":false,\"duration_sec\":30,\"error\":null}";
  }

  private void serve(Socket caller) {
    try (Socket socket = caller) {
      BufferedReader in =
          new BufferedReader(new InputStreamReader(socket.getInputStream(), StandardCharsets.ISO_8859_1));
      String request = in.readLine();
      if (request == null) {
        return;
      }
      int from = WHOLE;
      int length = 0;
      for (String line = in.readLine(); line != null && !line.isEmpty(); line = in.readLine()) {
        String header = line.toLowerCase(Locale.ROOT);
        if (header.startsWith("range: bytes=")) {
          from = Integer.parseInt(header.substring("range: bytes=".length()).split("-")[0]);
        } else if (header.startsWith("content-length:")) {
          length = Integer.parseInt(header.substring("content-length:".length()).trim());
        }
      }
      for (int i = 0; i < length; i++) {
        in.read();
      }
      Log.i("FakeServer", request);
      String path = request.split(" ")[1];
      if (path.endsWith("/audio")) {
        answer(socket, "audio/ogg", audio, from);
      } else if (path.endsWith("/article")) {
        answer(socket, "text/html; charset=utf-8", article, WHOLE);
      } else if (path.equals("/api/items")) {
        String items = item("20261226-060000-00a1", "一つ目の記事") + "," + item("20261226-050000-00a2", "二つ目の記事");
        answer(socket, JSON, ("{\"items\":[" + items + "]}").getBytes(StandardCharsets.UTF_8), WHOLE);
      } else {
        answer(socket, JSON, "{}".getBytes(StandardCharsets.UTF_8), WHOLE);
      }
    } catch (IOException e) {
      Log.w("FakeServer", e);
    }
  }

  /** The player asks for the audio from a place on, and stops at an answer that starts elsewhere. */
  private static void answer(Socket socket, String type, byte[] body, int from) throws IOException {
    int start = Math.max(from, 0);
    String status = from == WHOLE
        ? "200 OK"
        : "206 Partial Content\r\nContent-Range: bytes " + start + "-" + (body.length - 1) + "/" + body.length;
    String head = "HTTP/1.1 " + status + "\r\nContent-Type: " + type + "\r\nContent-Length: " + (body.length - start)
        + "\r\nAccept-Ranges: bytes\r\nConnection: close\r\n\r\n";
    OutputStream out = socket.getOutputStream();
    out.write(head.getBytes(StandardCharsets.ISO_8859_1));
    out.write(body, start, body.length - start);
    out.flush();
  }
}
