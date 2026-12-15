<?php

declare(strict_types=1);

namespace MooBench\Harness;

/**
 * Reads the energy consumption, by default using RAPL (CPU package 0, uJ).
 */
final class EnergyReader
{
    private static function counterFile(): string
    {
        $file = \getenv('MOOBENCH_RAPL_FILE');
        return ($file !== false && $file !== '') ? $file : '/sys/class/powercap/intel-rapl:0/energy_uj';
    }

    /** Returns the current value of the energy counter in uJ. */
    public static function read(): int
    {
        $path = self::counterFile();
        $value = @\file_get_contents($path);
        if ($value === false || !\is_numeric(\trim($value))) {
            \fwrite(\STDERR, "Cannot read energy counter {$path}\n");
            exit(1);
        }
        return (int) \trim($value);
    }

    /** Appends "result_file;start_uj;end_uj;total_time_ms". */
    public static function write(string $energyOutput, string $resultName, int $start, int $end, int $totalTimeMs): void
    {
        $f = \fopen($energyOutput, 'ab');
        if ($f === false) {
            \fwrite(\STDERR, "Cannot open {$energyOutput}\n");
            exit(1);
        }
        if (\fstat($f)['size'] === 0) {
            \fwrite($f, "iteration;start_uj;end_uj;total_time\n");
        }
        \fwrite($f, "{$resultName};{$start};{$end};{$totalTimeMs}\n");
        \fclose($f);
    }
}
