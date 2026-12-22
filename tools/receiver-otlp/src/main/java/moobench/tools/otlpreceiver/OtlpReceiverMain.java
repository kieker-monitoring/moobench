package moobench.tools.otlpreceiver;

import java.io.IOException;
import java.util.concurrent.TimeUnit;

import io.grpc.Server;
import io.grpc.netty.shaded.io.grpc.netty.NettyServerBuilder;

/**
 * OTLP/gRPC receiver that decodes and counts the received spans, but does not
 * store or forward them. It is the OpenTelemetry counterpart of the Kieker
 * TCP receiver (tools/receiver-kieker): exporters can send their data without the
 * cost of a tracing backend (e.g., Jaeger) being measured on the same machine.
 *
 * Usage: java -jar receiver-otlp.jar [port] (default: 4317, the standard OTLP/gRPC port)
 *
 * The numbers of received requests and spans are printed when the receiver
 * is terminated (e.g., by SIGTERM), so it can be checked whether the SDK
 * dropped spans.
 */
public final class OtlpReceiverMain {

	private static final int DEFAULT_PORT = 4317;

	/** Batches of OTLP exporters can exceed gRPC's default limit of 4 MiB. */
	private static final int MAX_MESSAGE_SIZE = 64 * 1024 * 1024;

	private OtlpReceiverMain() {}

	public static void main(final String[] args) throws IOException, InterruptedException {
		final int port = args.length > 0 ? Integer.parseInt(args[0]) : DEFAULT_PORT;
		final CountingTraceService service = new CountingTraceService();

		// NettyServerBuilder is used directly instead of the ServiceLoader based
		// ServerBuilder.forPort, since the service files may be lost in the fat jar
		final Server server = NettyServerBuilder.forPort(port)
				.maxInboundMessageSize(MAX_MESSAGE_SIZE)
				.addService(service)
				.build()
				.start();
		System.out.println("OTLP receiver listening on port " + port);

		Runtime.getRuntime().addShutdownHook(new Thread(() -> {
			server.shutdown();
			try {
				server.awaitTermination(5, TimeUnit.SECONDS);
			} catch (final InterruptedException e) {
				Thread.currentThread().interrupt();
			}
			System.out.println("Received " + service.getSpans() + " spans in " + service.getRequests() + " requests");
		}));

		server.awaitTermination();
	}
}
