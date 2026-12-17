import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;

public class Main {
    public static void main(String[] args) throws Exception {
        String service = System.getenv().getOrDefault("SERVICE_NAME", "payment-service");
        String version = System.getenv().getOrDefault("VERSION", "1.0.0");

        HttpServer server = HttpServer.create(new InetSocketAddress(8080), 0);

        server.createContext("/actuator/health/readiness", exchange -> {
            byte[] resp = "{\"status\":\"UP\"}".getBytes();
            exchange.getResponseHeaders().add("Content-Type", "application/json");
            exchange.sendResponseHeaders(200, resp.length);
            exchange.getResponseBody().write(resp);
            exchange.close();
        });

        server.createContext("/actuator/health/liveness", exchange -> {
            byte[] resp = "{\"status\":\"UP\"}".getBytes();
            exchange.sendResponseHeaders(200, resp.length);
            exchange.getResponseBody().write(resp);
            exchange.close();
        });

        server.createContext("/", exchange -> {
            byte[] resp = (service + " version=" + version + "\n").getBytes();
            exchange.sendResponseHeaders(200, resp.length);
            exchange.getResponseBody().write(resp);
            exchange.close();
        });

        server.start();
        System.out.println("Started " + service + " " + version + " on :8080");
    }
}
