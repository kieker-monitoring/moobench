using System.Diagnostics;
using System.Globalization;
using System.Text;

namespace MooBench.Harness;

public static class Clock
{
    private static readonly bool IsNanoseconds = Stopwatch.Frequency == 1_000_000_000L;
    private static readonly double NanosPerTick = 1_000_000_000.0 / Stopwatch.Frequency;

    /// <summary>Monotonic timestamp in nanoseconds.</summary>
    public static long Nanotime()
    {
        long ticks = Stopwatch.GetTimestamp();
        return IsNanoseconds ? ticks : (long)(ticks * NanosPerTick);
    }
}

/// <summary>Command line parameters, named as in the Java SuT.</summary>
public sealed class BenchmarkParameter
{
    public string OutputFilename { get; private set; } = "";
    public int TotalCalls { get; private set; } = 2_000_000;
    public long MethodTime { get; private set; }
    public int TotalThreads { get; private set; } = 1;
    public int RecursionDepth { get; private set; } = 10;
    public bool Energy { get; private set; }
    public string EnergyOutput { get; private set; } = "";


    public static BenchmarkParameter Parse(string[] args)
    {
        var p = new BenchmarkParameter();
        bool quickstart = false;
        for (int i = 0; i < args.Length; i++)
        {
            string Next() => i + 1 < args.Length ? args[++i] : throw new ArgumentException($"Missing value for {args[i]}");
            switch (args[i])
            {
                case "--output-filename" or "-o": p.OutputFilename = Next(); break;
                case "--total-calls" or "-c": p.TotalCalls = int.Parse(Next(), CultureInfo.InvariantCulture); break;
                case "--method-time" or "-m": p.MethodTime = long.Parse(Next(), CultureInfo.InvariantCulture); break;
                case "--total-threads" or "-t": p.TotalThreads = Math.Max(1, int.Parse(Next(), CultureInfo.InvariantCulture)); break;
                case "--recursion-depth" or "-d": p.RecursionDepth = int.Parse(Next(), CultureInfo.InvariantCulture); break;
                case "--quickstart" or "-q": quickstart = true; break;
                case "--application" or "-a": Next(); break; // compatibility with SuT-java, ignored
                case "--Energy" or "-e": p.Energy = true; break;
                case "--energy-output" or "-eo": p.EnergyOutput = Next(); break;

                default: throw new ArgumentException($"Unknown argument {args[i]}");
            }
        }
        if (p.OutputFilename.Length == 0)
        {
            throw new ArgumentException("--output-filename is required");
        }
        if (quickstart)
        {
            p.TotalCalls = 1;
        }
        return p;
    }
}

/// <summary>
/// Measurement harness: calls the monitored method TotalCalls times per thread
/// and writes "thread;duration_ns;heap_bytes;gc_count_diff" per call, like the
/// Java SuT.
/// </summary>
public static class Benchmark
{
    public static void Run(BenchmarkParameter p, Func<long, int, long> monitoredMethod)
    {
        Console.WriteLine($" # C# SuT: calls={p.TotalCalls} method-time={p.MethodTime} recursion-depth={p.RecursionDepth} threads={p.TotalThreads}");
        var durations = new long[p.TotalThreads][];
        var heap = new long[p.TotalThreads][];
        var gcs = new int[p.TotalThreads][];
        var threads = new Thread[p.TotalThreads];
        for (int t = 0; t < p.TotalThreads; t++)
        {
            int index = t;
            durations[t] = new long[p.TotalCalls];
            heap[t] = new long[p.TotalCalls];
            gcs[t] = new int[p.TotalCalls];
            threads[t] = new Thread(() => Measure(p, monitoredMethod, durations[index], heap[index], gcs[index]))
            {
                Name = "thread-" + index,
            };
        }
        long energyStart = p.Energy ? EnergyReader.Read() : 0;
        var totalTime = Stopwatch.StartNew();

        foreach (var thread in threads) thread.Start();
        foreach (var thread in threads) thread.Join();

        Console.Write(" # Writing results ... ");
        using (var writer = new StreamWriter(p.OutputFilename, false, new UTF8Encoding(false), 1 << 20))
        {
            var line = new StringBuilder(64);
            for (int i = 0; i < p.TotalCalls; i++)
            {
                for (int t = 0; t < p.TotalThreads; t++)
                {
                    line.Clear();
                    line.Append("thread-").Append(t).Append(';')
                        .Append(durations[t][i]).Append(';')
                        .Append(heap[t][i]).Append(';')
                        .Append(gcs[t][i]).Append('\n');
                    writer.Write(line);
                }
            }
        }
        totalTime.Stop();
        long energyEnd = p.Energy ? EnergyReader.Read() : 0;
        
        if (p.Energy)
        {
            EnergyReader.Write(p.EnergyOutput, Path.GetFileName(p.OutputFilename), energyStart, energyEnd, totalTime.ElapsedMilliseconds);
        }
        
        Console.WriteLine("done");
    }

    private static void Measure(BenchmarkParameter p, Func<long, int, long> monitoredMethod,
        long[] durations, long[] heap, int[] gcs)
    {
        int lastGcCount = GcCount();
        for (int i = 0; i < p.TotalCalls; i++)
        {
            long start = Clock.Nanotime();
            monitoredMethod(p.MethodTime, p.RecursionDepth);
            long stop = Clock.Nanotime();
            int gcCount = GcCount();

            durations[i] = stop - start;
            heap[i] = GC.GetTotalMemory(false);
            gcs[i] = gcCount - lastGcCount;
            lastGcCount = gcCount;
            if (i % 100_000 == 0)
            {
                Console.WriteLine(i);
            }
        }
    }

    private static int GcCount() => GC.CollectionCount(0) + GC.CollectionCount(1) + GC.CollectionCount(2);
}
