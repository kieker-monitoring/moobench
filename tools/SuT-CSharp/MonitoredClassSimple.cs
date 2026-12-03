using System.Runtime.CompilerServices;

namespace MooBench.Application;

/// <summary>
/// Port of moobench.application.MonitoredClassSimple: a recursive method that
/// busy-waits for methodTime nanoseconds at the deepest recursion level.
/// </summary>
public sealed class MonitoredClassSimple
{
    [MethodImpl(MethodImplOptions.NoInlining)]
    public long MonitoredMethod(long methodTime, int recDepth)
    {
        if (recDepth > 1)
        {
            return MonitoredMethod(methodTime, recDepth - 1);
        }
        long exitTime = Harness.Clock.Nanotime() + methodTime;
        long currentTime;
        do
        {
            currentTime = Harness.Clock.Nanotime();
        } while (currentTime < exitTime);
        return currentTime;
    }
}
