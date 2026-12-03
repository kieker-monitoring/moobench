<?php

declare(strict_types=1);

namespace MooBench\Application;

use MooBench\Harness\Clock;

/**
 * Monitored application of the MooBench PHP system under test. It mirrors
 * moobench.application.MonitoredClassSimple of the Java SuT: a recursive
 * method that busy-waits for $methodTime nanoseconds once the requested
 * recursion depth is reached.
 */
final class MonitoredClassSimple
{
    public static function monitoredMethod(int $methodTime, int $recDepth): int
    {
        if ($recDepth > 1) {
            return self::monitoredMethod($methodTime, $recDepth - 1);
        }
        $exitTime = Clock::nanotime() + $methodTime;
        do {
            $currentTime = Clock::nanotime();
        } while ($currentTime < $exitTime);
        return $currentTime;
    }
}
