<?php

// OpenTelemetry instrumentation of the MooBench PHP system under test
// (tools/SuT-PHP). This file is loaded before the unmodified SuT with
//
//   php -d extension=opentelemetry -d auto_prepend_file=hooks.php \
//       ../../tools/SuT-PHP/benchmark.php ...
//
// and uses the observer hooks of ext-opentelemetry to wrap every execution
// of MonitoredClassSimple::monitoredMethod in a span, comparable to
// -Dotel.instrumentation.methods.include of the Java agent.
//
// The SDK is set up by its autoloader (OTEL_PHP_AUTOLOAD_ENABLED=true) from
// the standard environment variables:
//   OTEL_TRACES_EXPORTER   none | zipkin | otlp | console
//   OTEL_TRACES_SAMPLER    always_on | always_off
// plus OTEL_EXPORTER_ZIPKIN_ENDPOINT, OTEL_EXPORTER_OTLP_ENDPOINT and
// OTEL_EXPORTER_OTLP_PROTOCOL.

declare(strict_types=1);

require __DIR__ . '/vendor/autoload.php';

use OpenTelemetry\API\Globals;
use OpenTelemetry\API\Trace\Span;
use OpenTelemetry\API\Trace\StatusCode;
use OpenTelemetry\Context\Context;

use function OpenTelemetry\Instrumentation\hook;

if (!\extension_loaded('opentelemetry')) {
    \fwrite(\STDERR, "ext-opentelemetry is not loaded (php -d extension=opentelemetry)\n");
    exit(1);
}

$tracer = Globals::tracerProvider()->getTracer('MooBench.OpenTelemetry');

hook(
    'MooBench\Application\MonitoredClassSimple',
    'monitoredMethod',
    pre: static function ($object, array $params, string $class, string $function) use ($tracer): void {
        $span = $tracer->spanBuilder('monitoredMethod')
            ->setAttribute('code.function', $function)
            ->startSpan();
        Context::storage()->attach($span->storeInContext(Context::getCurrent()));
    },
    post: static function ($object, array $params, $returnValue, ?\Throwable $exception): void {
        $scope = Context::storage()->scope();
        if ($scope === null) {
            return;
        }
        $scope->detach();
        $span = Span::fromContext($scope->context());
        if ($exception !== null) {
            $span->recordException($exception);
            $span->setStatus(StatusCode::STATUS_ERROR);
        }
        $span->end();
    },
);
