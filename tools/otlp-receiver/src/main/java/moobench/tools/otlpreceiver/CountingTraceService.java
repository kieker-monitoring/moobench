package moobench.tools.otlpreceiver;

import java.util.concurrent.atomic.LongAdder;

import io.grpc.stub.StreamObserver;
import io.opentelemetry.proto.collector.trace.v1.ExportTraceServiceRequest;
import io.opentelemetry.proto.collector.trace.v1.ExportTraceServiceResponse;
import io.opentelemetry.proto.collector.trace.v1.TraceServiceGrpc;
import io.opentelemetry.proto.trace.v1.ResourceSpans;
import io.opentelemetry.proto.trace.v1.ScopeSpans;

/**
 * OTLP trace service that counts the received spans and discards them.
 * gRPC has already decoded the request when export is called, so the
 * decoding cost is included, comparable to the Kieker TCP receiver.
 */
final class CountingTraceService extends TraceServiceGrpc.TraceServiceImplBase {

	private static final ExportTraceServiceResponse RESPONSE = ExportTraceServiceResponse.getDefaultInstance();

	private final LongAdder requests = new LongAdder();
	private final LongAdder spans = new LongAdder();

	@Override
	public void export(final ExportTraceServiceRequest request,
			final StreamObserver<ExportTraceServiceResponse> responseObserver) {
		long count = 0;
		for (final ResourceSpans resourceSpans : request.getResourceSpansList()) {
			for (final ScopeSpans scopeSpans : resourceSpans.getScopeSpansList()) {
				count += scopeSpans.getSpansCount();
			}
		}
		this.spans.add(count);
		this.requests.increment();

		responseObserver.onNext(RESPONSE);
		responseObserver.onCompleted();
	}

	long getRequests() {
		return this.requests.sum();
	}

	long getSpans() {
		return this.spans.sum();
	}
}
