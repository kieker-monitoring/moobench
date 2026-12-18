import sys
import time
import configparser
import re
import os

# imported before the Kieker import hooks are installed, so it is never instrumented
from energy_reader import read_energy, write_energy

try:
    from opentelemetry import trace
    from opentelemetry.sdk.trace import TracerProvider
    from opentelemetry.sdk.trace.export import BatchSpanProcessor
    from opentelemetry.exporter.zipkin.json import ZipkinExporter
    from opentelemetry.sdk.resources import Resource
    from opentelemetry.semconv.resource import ResourceAttributes
    OTEL_AVAILABLE = True
except ImportError:
    OTEL_AVAILABLE = False

try:
    from monitoring.controller import MonitoringController
    from tools.importhookast import InstrumentOnImportFinder
    from tools.importhook import PostImportFinder
    KIEKER_AVAILABLE = True
except ImportError:
    KIEKER_AVAILABLE = False

if len(sys.argv) < 2:
    print('Path to the benchmark configuration file was not provided.')
    sys.exit(1)

parser = configparser.ConfigParser()
parser.read(sys.argv[1])

try:
    total_calls = int(parser.get('Benchmark','total_calls'))
    recursion_depth = int(parser.get('Benchmark','recursion_depth'))
    method_time = int(parser.get('Benchmark','method_time'))
    output_filename = parser.get('Benchmark', 'output_filename')
    instrumentation_on = parser.getboolean('Benchmark', 'instrumentation_on')
    kieker_config_path = parser.get('Benchmark','kieker_config_path', fallback=None)
    kieker_inactive = parser.getboolean('Benchmark', 'kieker_inactive', fallback=False)
    kieker_approach = parser.getint('Benchmark', 'kieker_approach', fallback=1)
    energy_output = parser.get('Benchmark', 'energy_output', fallback=None)
except Exception as e:
    print(f"Error parsing config: {e}")
    sys.exit(1)

# Setup Kieker only if requested
if KIEKER_AVAILABLE and instrumentation_on:
    # This segment runs only for the original Kieker framework logic
    some_var = MonitoringController(kieker_config_path)
    if kieker_approach == 2:
        sys.meta_path.insert(0, InstrumentOnImportFinder(ignore_list=[], empty=kieker_inactive, debug_on=False))
    else:
        pattern_object = re.compile('monitored_application')
        exclude_modules = list()
        sys.meta_path.insert(0, PostImportFinder(pattern_object, exclude_modules, empty=kieker_inactive))

# opentelemetry manual instrumentation
tracer = None
# Only enable if installed and requested via environment variable
enable_otel = os.environ.get("ENABLE_OTEL", "false").lower() == "true"

if OTEL_AVAILABLE and enable_otel:
    resource = Resource(attributes={
        ResourceAttributes.SERVICE_NAME: "moobench-python"
    })

    provider = TracerProvider(resource=resource)

    exporter_type = os.environ.get('OTEL_TRACES_EXPORTER', 'none')
    
    if exporter_type == 'zipkin':
        print("Initializing Zipkin Exporter...")
        zipkin_endpoint = os.environ.get('OTEL_EXPORTER_ZIPKIN_ENDPOINT', "http://localhost:9411/api/v2/spans")
        zipkin_exporter = ZipkinExporter(endpoint=zipkin_endpoint)
        provider.add_span_processor(BatchSpanProcessor(zipkin_exporter))
    elif exporter_type == 'otlp':
        from opentelemetry.exporter.otlp.proto.grpc.trace_exporter import OTLPSpanExporter
        print("Initializing OTLP Exporter...")
        provider.add_span_processor(BatchSpanProcessor(OTLPSpanExporter()))

    trace.set_tracer_provider(provider)
    tracer = trace.get_tracer("moobench.benchmark")

import monitored_application

print(f"Writing results to: {output_filename}")
print(f"Starting execution: {total_calls} calls.")

output_file = open(output_filename, "w")
thread_id = 0

energy_start = read_energy() if energy_output else 0
start_time_ns = time.monotonic_ns()

for i in range(total_calls):

    start_ns = time.time_ns()

    if OTEL_AVAILABLE and tracer:
        with tracer.start_as_current_span("root"):
            monitored_application.monitored_method_otel(method_time, recursion_depth,
                                                        tracer=tracer)
    else:
        monitored_application.monitored_method(method_time, recursion_depth)

    stop_ns = time.time_ns()

    duration = stop_ns - start_ns

    if i % 100000 == 0 and i > 0:
        print(f"Call {i}: {duration} ns")
    
    output_file.write(f"{thread_id};{duration}\n")

output_file.close()

if energy_output:
    total_time_ms = (time.monotonic_ns() - start_time_ns) // 1_000_000
    energy_end = read_energy()
    write_energy(energy_output, os.path.basename(output_filename), energy_start, energy_end, total_time_ms)

if OTEL_AVAILABLE and os.environ.get('OTEL_TRACES_EXPORTER') in ('zipkin', 'otlp'):
    print("Flushing traces to Zipkin (waiting 5s)...")
    time.sleep(5)

print("Benchmark finished.")
