// MooBench C# system under test (tools/SuT-CSharp), instrumented with the
// OpenTelemetry .NET SDK. .NET's native tracing API (System.Diagnostics.
// ActivitySource / Activity) is used for spans, System.Diagnostics.Metrics
// for metrics; the OpenTelemetry SDK collects and exports them.
//
// Exporters are selected with the standard OpenTelemetry environment variables:
//   OTEL_TRACES_EXPORTER   none | zipkin | otlp | console   (default: none)
//   OTEL_METRICS_EXPORTER  none | prometheus               (default: none)
//   OTEL_TRACES_SAMPLER    always_on | always_off          (default: always_on)
// Further settings: OTEL_SERVICE_NAME, OTEL_EXPORTER_ZIPKIN_ENDPOINT,
// OTEL_EXPORTER_OTLP_ENDPOINT (read by the OTLP exporter itself) and
// OTEL_EXPORTER_PROMETHEUS_PORT (default 9464).
using System.Diagnostics;
using System.Diagnostics.Metrics;
using System.Runtime.CompilerServices;
using MooBench.Harness;
using OpenTelemetry;
using OpenTelemetry.Exporter;
using OpenTelemetry.Metrics;
using OpenTelemetry.Resources;
using OpenTelemetry.Trace;

namespace MooBench.OpenTelemetry;

public static class Program
{
    private const string InstrumentationName = "MooBench.OpenTelemetry";

    private static readonly ActivitySource Source = new(InstrumentationName);
    private static readonly Meter Meter = new(InstrumentationName);
    private static readonly Counter<long> Calls =
        Meter.CreateCounter<long>("moobench.calls", description: "Number of executions of the monitored method");
    private static readonly Histogram<long> Duration =
        Meter.CreateHistogram<long>("moobench.duration", unit: "ns", description: "Duration of the monitored method");
    private static readonly KeyValuePair<string, object?> MethodTag = new("code.function", "monitoredMethod");
    private static bool metricsOn;

    /// <summary>Instrumented counterpart of MonitoredClassSimple.MonitoredMethod.</summary>
    [MethodImpl(MethodImplOptions.NoInlining)]
    public static long MonitoredMethod(long methodTime, int recDepth)
    {
        long start = metricsOn ? Clock.Nanotime() : 0;
        long result;
        using (Source.StartActivity("monitoredMethod"))
        {
            if (recDepth > 1)
            {
                result = MonitoredMethod(methodTime, recDepth - 1);
            }
            else
            {
                long exitTime = Clock.Nanotime() + methodTime;
                do
                {
                    result = Clock.Nanotime();
                } while (result < exitTime);
            }
        }
        if (metricsOn)
        {
            Calls.Add(1, MethodTag);
            Duration.Record(Clock.Nanotime() - start, MethodTag);
        }
        return result;
    }

    private static string Env(string key, string def)
    {
        string? value = Environment.GetEnvironmentVariable(key);
        return string.IsNullOrEmpty(value) ? def : value;
    }

    public static int Main(string[] args)
    {
        BenchmarkParameter parameter;
        try
        {
            parameter = BenchmarkParameter.Parse(args);
        }
        catch (Exception e) when (e is ArgumentException or FormatException)
        {
            Console.Error.WriteLine(e.Message);
            return 1;
        }

        var resource = ResourceBuilder.CreateEmpty()
            .AddService(Env("OTEL_SERVICE_NAME", "moobench-csharp"));

        var tracing = Sdk.CreateTracerProviderBuilder()
            .SetResourceBuilder(resource)
            .AddSource(InstrumentationName);
        if (Env("OTEL_TRACES_SAMPLER", "always_on") == "always_off")
        {
            tracing.SetSampler(new AlwaysOffSampler());
        }
        switch (Env("OTEL_TRACES_EXPORTER", "none"))
        {
            case "none":
                break; // activities are created and recorded, but not exported
            case "zipkin":
                // The Zipkin exporter is deprecated upstream, but kept for
                // comparability with the Java, Python and Go benchmarks.
#pragma warning disable CS0618
                tracing.AddZipkinExporter(o => o.Endpoint =
                    new Uri(Env("OTEL_EXPORTER_ZIPKIN_ENDPOINT", "http://localhost:9411/api/v2/spans")));
#pragma warning restore CS0618
                break;
            case "otlp":
                tracing.AddOtlpExporter();
                break;
            case "console" or "logging":
                // batch processor, as for the other exporters (AddConsoleExporter would export synchronously)
                tracing.AddProcessor(new BatchActivityExportProcessor(new ConsoleActivityExporter(new ConsoleExporterOptions())));
                break;
            default:
                Console.Error.WriteLine("Unsupported OTEL_TRACES_EXPORTER");
                return 1;
        }

        MeterProvider? meterProvider = null;
        switch (Env("OTEL_METRICS_EXPORTER", "none"))
        {
            case "none":
                break;
            case "prometheus":
                string port = Env("OTEL_EXPORTER_PROMETHEUS_PORT", "9464");
                meterProvider = Sdk.CreateMeterProviderBuilder()
                    .SetResourceBuilder(resource)
                    .AddMeter(InstrumentationName)
                    .AddPrometheusHttpListener(o =>
                    {
                        o.Host = "localhost";
                        o.Port = int.Parse(port, System.Globalization.CultureInfo.InvariantCulture);
                    })
                    .Build();
                metricsOn = true;
                Console.WriteLine($" # Prometheus metrics endpoint on http://localhost:{port}/metrics");
                break;
            default:
                Console.Error.WriteLine("Unsupported OTEL_METRICS_EXPORTER");
                return 1;
        }

        using (var tracerProvider = tracing.Build())
        {
            Benchmark.Run(parameter, MonitoredMethod);
            tracerProvider.ForceFlush(60_000);
        }
        meterProvider?.Dispose();
        return 0;
    }
}
