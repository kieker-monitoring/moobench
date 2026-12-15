<?php

// MooBench system under test for PHP (uninstrumented). Instrumentation is
// added from the outside, e.g. by tools/SuT-PHP-OpenTelemetry via
// auto_prepend_file, so this file is identical for all configurations.

declare(strict_types=1);

require __DIR__ . '/src/Benchmark.php';
require __DIR__ . '/src/EnergyReader.php';
require __DIR__ . '/src/MonitoredClassSimple.php';

use MooBench\Application\MonitoredClassSimple;
use MooBench\Harness\Benchmark;
use MooBench\Harness\BenchmarkParameter;

Benchmark::run(BenchmarkParameter::parse(), [MonitoredClassSimple::class, 'monitoredMethod']);
