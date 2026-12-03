// Command sut-go-opentelemetry is the MooBench Go system under test (tools/SuT-go),
// manually instrumented with the OpenTelemetry Go SDK. Go has no bytecode
// agent, so instrumentation is done the idiomatic Go way: every execution of
// the monitored method creates a span (and, if metrics are enabled, records a
// call counter and a duration histogram).
//
// The exporters are selected with the standard OpenTelemetry environment
// variables:
//
//	OTEL_TRACES_EXPORTER   none | zipkin | otlp | console   (default: none)
//	OTEL_METRICS_EXPORTER  none | prometheus               (default: none)
//	OTEL_TRACES_SAMPLER    always_on | always_off          (default: always_on)
//
// Further settings: OTEL_SERVICE_NAME, OTEL_EXPORTER_ZIPKIN_ENDPOINT,
// OTEL_EXPORTER_OTLP_ENDPOINT (read by the OTLP exporter itself) and
// OTEL_EXPORTER_PROMETHEUS_PORT (default 9464).
package main

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"os"
	"time"

	"github.com/prometheus/client_golang/prometheus/promhttp"
	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/attribute"
	"go.opentelemetry.io/otel/exporters/otlp/otlptrace/otlptracegrpc"
	promexporter "go.opentelemetry.io/otel/exporters/prometheus"
	"go.opentelemetry.io/otel/exporters/stdout/stdouttrace"
	"go.opentelemetry.io/otel/exporters/zipkin"
	"go.opentelemetry.io/otel/metric"
	sdkmetric "go.opentelemetry.io/otel/sdk/metric"
	"go.opentelemetry.io/otel/sdk/resource"
	sdktrace "go.opentelemetry.io/otel/sdk/trace"
	semconv "go.opentelemetry.io/otel/semconv/v1.26.0"
	"go.opentelemetry.io/otel/trace"

	"moobench/sut-go/benchmark"
)

var (
	tracer       trace.Tracer
	callCounter  metric.Int64Counter
	durationHist metric.Int64Histogram
	metricsOn    bool
	methodAttrs  metric.MeasurementOption
)

// monitoredMethod is the instrumented counterpart of
// application.MonitoredMethod in tools/SuT-go.
//
//go:noinline
func monitoredMethod(ctx context.Context, methodTime int64, recDepth int) int64 {
	var start int64
	if metricsOn {
		start = benchmark.Nanotime()
	}
	ctx, span := tracer.Start(ctx, "monitoredMethod")
	var result int64
	if recDepth > 1 {
		result = monitoredMethod(ctx, methodTime, recDepth-1)
	} else {
		exitTime := benchmark.Nanotime() + methodTime
		for {
			result = benchmark.Nanotime()
			if result >= exitTime {
				break
			}
		}
	}
	span.End()
	if metricsOn {
		callCounter.Add(ctx, 1, methodAttrs)
		durationHist.Record(ctx, benchmark.Nanotime()-start, methodAttrs)
	}
	return result
}

func env(key, def string) string {
	if v, ok := os.LookupEnv(key); ok && v != "" {
		return v
	}
	return def
}

func setupTracing(ctx context.Context, res *resource.Resource) (func(context.Context) error, error) {
	opts := []sdktrace.TracerProviderOption{sdktrace.WithResource(res)}
	if env("OTEL_TRACES_SAMPLER", "always_on") == "always_off" {
		opts = append(opts, sdktrace.WithSampler(sdktrace.NeverSample()))
	}

	var exporter sdktrace.SpanExporter
	var err error
	switch kind := env("OTEL_TRACES_EXPORTER", "none"); kind {
	case "none":
		// spans are created and recorded, but not exported
	case "zipkin":
		exporter, err = zipkin.New(env("OTEL_EXPORTER_ZIPKIN_ENDPOINT", "http://localhost:9411/api/v2/spans"))
	case "otlp":
		exporter, err = otlptracegrpc.New(ctx)
	case "console", "logging":
		exporter, err = stdouttrace.New(stdouttrace.WithWriter(os.Stdout))
	default:
		err = fmt.Errorf("unsupported OTEL_TRACES_EXPORTER %q", kind)
	}
	if err != nil {
		return nil, err
	}
	if exporter != nil {
		opts = append(opts, sdktrace.WithBatcher(exporter))
	}
	tp := sdktrace.NewTracerProvider(opts...)
	otel.SetTracerProvider(tp)
	tracer = tp.Tracer("moobench.otel-go")
	return tp.Shutdown, nil
}

func setupMetrics(res *resource.Resource) (func(context.Context) error, error) {
	switch kind := env("OTEL_METRICS_EXPORTER", "none"); kind {
	case "none":
		return func(context.Context) error { return nil }, nil
	case "prometheus":
	default:
		return nil, fmt.Errorf("unsupported OTEL_METRICS_EXPORTER %q", kind)
	}
	exporter, err := promexporter.New()
	if err != nil {
		return nil, err
	}
	mp := sdkmetric.NewMeterProvider(sdkmetric.WithResource(res), sdkmetric.WithReader(exporter))
	otel.SetMeterProvider(mp)
	meter := mp.Meter("moobench.otel-go")
	if callCounter, err = meter.Int64Counter("moobench.calls",
		metric.WithDescription("Number of executions of the monitored method")); err != nil {
		return nil, err
	}
	if durationHist, err = meter.Int64Histogram("moobench.duration",
		metric.WithUnit("ns"), metric.WithDescription("Duration of the monitored method")); err != nil {
		return nil, err
	}
	methodAttrs = metric.WithAttributeSet(attribute.NewSet(attribute.String("code.function", "monitoredMethod")))
	metricsOn = true

	addr := ":" + env("OTEL_EXPORTER_PROMETHEUS_PORT", "9464")
	server := &http.Server{Addr: addr, Handler: promhttp.Handler()}
	go func() {
		if err := server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			fmt.Fprintln(os.Stderr, "prometheus endpoint:", err)
		}
	}()
	fmt.Println(" # Prometheus metrics endpoint on", addr+"/metrics")
	return func(ctx context.Context) error {
		server.Shutdown(ctx)
		return mp.Shutdown(ctx)
	}, nil
}

func main() {
	params := benchmark.ParseFlags()
	ctx := context.Background()

	res := resource.NewSchemaless(semconv.ServiceName(env("OTEL_SERVICE_NAME", "moobench-go")))
	shutdownTracing, err := setupTracing(ctx, res)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	shutdownMetrics, err := setupMetrics(res)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}

	root := context.Background()
	benchmark.Run(params, func(methodTime int64, recDepth int) int64 {
		return monitoredMethod(root, methodTime, recDepth)
	})

	shutdownCtx, cancel := context.WithTimeout(ctx, 60*time.Second)
	defer cancel()
	if err := shutdownTracing(shutdownCtx); err != nil {
		fmt.Fprintln(os.Stderr, "tracer shutdown:", err)
	}
	if err := shutdownMetrics(shutdownCtx); err != nil {
		fmt.Fprintln(os.Stderr, "meter shutdown:", err)
	}
}
