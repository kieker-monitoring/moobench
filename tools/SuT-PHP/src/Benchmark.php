<?php

declare(strict_types=1);

namespace MooBench\Harness;

final class Clock
{
    /** Monotonic timestamp in nanoseconds. */
    public static function nanotime(): int
    {
        return \hrtime(true);
    }
}

/**
 * Command line parameters; the option names are identical to those of the
 * Java SuT (moobench.measurementHarness.BenchmarkParameter).
 */
final class BenchmarkParameter
{
    public string $outputFilename = '';
    public int $totalCalls = 2000000;
    public int $methodTime = 0;
    public int $totalThreads = 1;
    public int $recursionDepth = 10;

    public static function parse(): self
    {
        $options = \getopt('', [
            'output-filename:', 'total-calls:', 'method-time:', 'total-threads:',
            'recursion-depth:', 'quickstart', 'application:',
        ]);
        $p = new self();
        $p->outputFilename = (string) ($options['output-filename'] ?? '');
        $p->totalCalls = (int) ($options['total-calls'] ?? $p->totalCalls);
        $p->methodTime = (int) ($options['method-time'] ?? $p->methodTime);
        $p->totalThreads = (int) ($options['total-threads'] ?? $p->totalThreads);
        $p->recursionDepth = (int) ($options['recursion-depth'] ?? $p->recursionDepth);
        if (isset($options['quickstart'])) {
            $p->totalCalls = 1;
        }
        if ($p->outputFilename === '') {
            \fwrite(\STDERR, "--output-filename is required\n");
            exit(1);
        }
        if ($p->totalThreads !== 1) {
            // The PHP CLI has no threads (ext-parallel would require a ZTS build)
            \fwrite(\STDERR, "SuT-PHP only supports --total-threads 1\n");
            exit(1);
        }
        return $p;
    }
}

/**
 * Measurement harness: calls the monitored method TOTAL_CALLS times and
 * writes "thread;duration_ns;heap_bytes;gc_runs_diff" per call, the same
 * format as the Java SuT.
 */
final class Benchmark
{
    /** @param callable(int, int): int $monitoredMethod */
    public static function run(BenchmarkParameter $p, callable $monitoredMethod): void
    {
        \printf(" # PHP SuT: calls=%d method-time=%d recursion-depth=%d threads=%d\n",
            $p->totalCalls, $p->methodTime, $p->recursionDepth, $p->totalThreads);

        $durations = new \SplFixedArray($p->totalCalls);
        $heap = new \SplFixedArray($p->totalCalls);
        $gcs = new \SplFixedArray($p->totalCalls);
        $methodTime = $p->methodTime;
        $recursionDepth = $p->recursionDepth;

        for ($i = 0; $i < $p->totalCalls; $i++) {
            $gcRuns = \gc_status()['runs'];
            $start = \hrtime(true);
            $monitoredMethod($methodTime, $recursionDepth);
            $stop = \hrtime(true);
            $durations[$i] = $stop - $start;
            $heap[$i] = \memory_get_usage();
            $gcs[$i] = \gc_status()['runs'] - $gcRuns;
            if ($i % 100000 === 0) {
                echo $i, "\n";
            }
        }

        echo ' # Writing results ... ';
        $f = \fopen($p->outputFilename, 'wb');
        if ($f === false) {
            \fwrite(\STDERR, "Cannot open {$p->outputFilename}\n");
            exit(1);
        }
        $buffer = '';
        for ($i = 0; $i < $p->totalCalls; $i++) {
            $buffer .= 'thread-0;' . $durations[$i] . ';' . $heap[$i] . ';' . $gcs[$i] . "\n";
            if ($i % 10000 === 9999) {
                \fwrite($f, $buffer);
                $buffer = '';
            }
        }
        \fwrite($f, $buffer);
        \fclose($f);
        echo "done\n";
    }
}
