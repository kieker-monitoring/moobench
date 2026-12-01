# MooBench System under Test for Go with OpenTelemetry

OpenTelemetry-instrumented variant of `tools/SuT-go`. This Go module
references the uninstrumented SuT module (`replace moobench/sut-go => ../SuT-go`
in `go.mod`), reuses its measurement harness (`benchmark.Run`) and passes an
instrumented copy of the monitored method, which creates one span per call
and optionally records metrics. The baseline measurements keep using the
uninstrumented `tools/SuT-go`, which has no OpenTelemetry dependency.

Exporters are selected by environment variables:

* `OTEL_TRACES_EXPORTER`: `none` (default), `zipkin`, `otlp`, `console`
* `OTEL_METRICS_EXPORTER`: `none` (default), `prometheus`
  (port `OTEL_EXPORTER_PROMETHEUS_PORT`, default 9464)
* `OTEL_TRACES_SAMPLER=always_off` disables sampling

```
CGO_ENABLED=0 go build -o build/sut-go-opentelemetry .
OTEL_TRACES_EXPORTER=zipkin ./build/sut-go-opentelemetry --output-filename raw.csv --total-calls 2000000 --method-time 0 --recursion-depth 10
```

Normally, both SuTs are built and run by `frameworks/OpenTelemetry-go/measure.sh`.
