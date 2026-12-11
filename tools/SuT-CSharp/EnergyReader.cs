using System.Globalization;
using System.Text;

namespace MooBench.Harness;

/// <summary>
/// Reads the energy consumption, be default using RAPL; might be replaced by generic energy reading in the future.
/// </summary>
public static class EnergyReader
{
    private static string CounterFile =>
        Environment.GetEnvironmentVariable("MOOBENCH_RAPL_FILE") is { Length: > 0 } file
            ? file
            : "/sys/class/powercap/intel-rapl:0/energy_uj";

    public static long Read() =>
        long.Parse(File.ReadAllText(CounterFile).Trim(), CultureInfo.InvariantCulture);

    /// <summary>Appends "result_file;start_uj;end_uj;total_time_ms" (format of the Java SuT).</summary>
    public static void Write(string energyOutput, string resultName, long start, long end, long totalTimeMs)
    {
        bool newFile = !File.Exists(energyOutput) || new FileInfo(energyOutput).Length == 0;
        using var writer = new StreamWriter(energyOutput, true, new UTF8Encoding(false));
        if (newFile)
        {
            writer.Write("iteration;start_uj;end_uj;total_time\n");
        }
        writer.Write(string.Create(CultureInfo.InvariantCulture, $"{resultName};{start};{end};{totalTimeMs}\n"));
    }
}
