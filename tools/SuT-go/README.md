# MooBench System under Test for Go

Go port of the MooBench SuT (`tools/SuT-java`). It is a Go module
(`moobench/sut-go`) with

* `application` – the monitored recursive method (`MonitoredMethod`),
* `benchmark` – the measurement harness (flag parsing, timing loop, result writer),
* `cmd/sut-go` – the uninstrumented executable.

Observability frameworks reuse `benchmark` and pass their own instrumented
monitored method (see `frameworks/OpenTelemetry-go`).

Build and run (Go 1.22 or newer):

```
go build -o build/sut-go ./cmd/sut-go
./build/sut-go --output-filename raw.csv --total-calls 2000000 --method-time 0 --recursion-depth 10
```

The command line flags and the result format (`thread;duration_ns;heap;gc`)
are the same as for the Java SuT; heap and GC are reported as `0`.
