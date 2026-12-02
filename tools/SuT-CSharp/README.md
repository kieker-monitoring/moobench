# MooBench System under Test for C# / .NET

Port of the MooBench SuT (`tools/SuT-java`) to C#. It is a single .NET
console project (net10.0, runs on Linux):

* `MonitoredClassSimple.cs` – the monitored recursive method,
* `Benchmark.cs` – measurement harness (parameters, timing loop, result writer),
* `Program.cs` – entry point of the uninstrumented SuT.

Observability frameworks reference this project and pass their own
instrumented monitored method to `Benchmark.Run` (see
`frameworks/OpenTelemetry-CSharp`).

```
sudo apt install dotnet-sdk-10.0
dotnet publish -c Release -o build
./build/SuT-CSharp --output-filename raw.csv --total-calls 2000000 --method-time 0 --recursion-depth 10
```

The flags and the result format (`thread;duration_ns;heap;gc`) are the same
as for the Java SuT.
