# MooBench System under Test for C# / .NET with OpenTelemetry

OpenTelemetry-instrumented variant of `tools/SuT-CSharp`. It references the
uninstrumented SuT project, reuses its measurement harness (`Benchmark.Run`)
and passes an instrumented copy of the monitored method, which creates one
span (`Activity`) per call and optionally records metrics. The baseline
measurements keep using the uninstrumented `tools/SuT-CSharp`, which has no
OpenTelemetry dependency.

Exporters are selected by environment variables:

* `OTEL_TRACES_EXPORTER`: `none` (default), `zipkin`, `otlp`, `console`
* `OTEL_METRICS_EXPORTER`: `none` (default), `prometheus`
  (port `OTEL_EXPORTER_PROMETHEUS_PORT`, default 9464)
* `OTEL_TRACES_SAMPLER=always_off` disables sampling

```
dotnet publish -c Release -o build
OTEL_TRACES_EXPORTER=zipkin ./build/SuT-CSharp-OpenTelemetry --output-filename raw.csv --total-calls 2000000 --method-time 0 --recursion-depth 10
```

Normally, both SuTs are built and run by `frameworks/OpenTelemetry-CSharp/measure.sh`.
