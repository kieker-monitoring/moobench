using MooBench.Application;
using MooBench.Harness;

namespace MooBench;

public static class Program
{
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
            Console.Error.WriteLine("Usage: SuT-CSharp --output-filename <file> [--total-calls n] [--method-time ns] [--recursion-depth n] [--total-threads n] [--quickstart]");
            return 1;
        }
        var monitored = new MonitoredClassSimple();
        Benchmark.Run(parameter, monitored.MonitoredMethod);
        return 0;
    }
}
