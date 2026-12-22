// OpenTelemetry instrumentation of the MooBench C system under test
// (tools/SuT-c). The unmodified monitored_application.c is compiled with
// -finstrument-functions, so gcc calls __cyg_profile_func_enter/_exit on
// every entry and exit of monitored_method. This file implements both hooks
// with the OpenTelemetry C++ SDK: each execution becomes a span, nested calls
// become child spans (comparable to the Kieker-c instrumentation).
//
// The SDK is configured by environment variables (the C++ SDK has no
// autoconfiguration, so the relevant ones are read here):
//   OTEL_TRACES_EXPORTER   none | zipkin | otlp | console   (default: none)
//   OTEL_TRACES_SAMPLER    always_on | always_off           (default: always_on)
//   OTEL_SERVICE_NAME      (default: moobench-c)
//   OTEL_EXPORTER_OTLP_PROTOCOL  http/protobuf | grpc     (default: http/protobuf)
// The exporters read OTEL_EXPORTER_ZIPKIN_ENDPOINT and
// OTEL_EXPORTER_OTLP_ENDPOINT / OTEL_EXPORTER_OTLP_TRACES_ENDPOINT themselves.

#include <dlfcn.h>

#include <cstdio>
#include <cstdlib>
#include <memory>
#include <string>
#include <utility>
#include <vector>

#include "opentelemetry/exporters/ostream/span_exporter_factory.h"
#include "opentelemetry/exporters/otlp/otlp_http_exporter_factory.h"
#include "opentelemetry/exporters/otlp/otlp_http_exporter_options.h"
#include "opentelemetry/exporters/otlp/otlp_grpc_exporter_factory.h"
#include "opentelemetry/exporters/otlp/otlp_grpc_exporter_options.h"
#include "opentelemetry/exporters/zipkin/zipkin_exporter_factory.h"
#include "opentelemetry/exporters/zipkin/zipkin_exporter_options.h"
#include "opentelemetry/sdk/common/global_log_handler.h"
#include "opentelemetry/sdk/resource/resource.h"
#include "opentelemetry/sdk/trace/batch_span_processor_factory.h"
#include "opentelemetry/sdk/trace/batch_span_processor_options.h"
#include "opentelemetry/sdk/trace/processor.h"
#include "opentelemetry/sdk/trace/samplers/always_off_factory.h"
#include "opentelemetry/sdk/trace/samplers/always_on_factory.h"
#include "opentelemetry/sdk/trace/simple_processor_factory.h"
#include "opentelemetry/sdk/trace/tracer_provider.h"
#include "opentelemetry/sdk/trace/tracer_provider_factory.h"
#include "opentelemetry/trace/scope.h"
#include "opentelemetry/trace/tracer.h"

namespace nostd = opentelemetry::nostd;
namespace sdktrace = opentelemetry::sdk::trace;
namespace trace = opentelemetry::trace;
namespace internal_log = opentelemetry::sdk::common::internal_log;

#define NO_INSTRUMENT __attribute__((no_instrument_function))

namespace {

// Provider and tracer are intentionally never destroyed: as globals, their
// destructors would run after the static objects of the OpenTelemetry
// libraries are gone (crash at exit). The SDK is shut down via atexit instead.
sdktrace::TracerProvider *provider = nullptr;
trace::Tracer *tracer = nullptr;

// One entry per active (not yet ended) span of the current thread; the scope
// makes the span the active one, so the next span becomes its child.
struct Frame {
  nostd::shared_ptr<trace::Span> span;
  trace::Scope scope;
};
thread_local std::vector<Frame> frames;

// Function names are resolved once per address (dladdr needs -rdynamic).
thread_local const void *lastFunction = nullptr;
thread_local std::string lastName;

NO_INSTRUMENT std::string env(const char *name, const char *defaultValue) {
  const char *value = std::getenv(name);
  return (value == nullptr || *value == '\0') ? defaultValue : value;
}

NO_INSTRUMENT const std::string &functionName(const void *function) {
  if (function != lastFunction) {
    Dl_info info;
    lastName = (dladdr(function, &info) != 0 && info.dli_sname != nullptr) ? info.dli_sname : "unknown";
    lastFunction = function;
  }
  return lastName;
}

NO_INSTRUMENT void shutdownOpenTelemetry() {
  if (provider != nullptr) {
    tracer = nullptr;  // no new spans after shutdown
    provider->ForceFlush();
    provider->Shutdown();
  }
}

NO_INSTRUMENT __attribute__((constructor)) void initOpenTelemetry() {
  internal_log::GlobalLogHandler::SetLogLevel(internal_log::LogLevel::Error);
  const std::string exporter = env("OTEL_TRACES_EXPORTER", "none");
  std::vector<std::unique_ptr<sdktrace::SpanProcessor>> processors;
  if (exporter == "zipkin") {
    processors.push_back(sdktrace::BatchSpanProcessorFactory::Create(
        opentelemetry::exporter::zipkin::ZipkinExporterFactory::Create(
            opentelemetry::exporter::zipkin::ZipkinExporterOptions()),
        sdktrace::BatchSpanProcessorOptions()));
  } else if (exporter == "otlp" && env("OTEL_EXPORTER_OTLP_PROTOCOL", "http/protobuf") == "grpc") {
    processors.push_back(sdktrace::BatchSpanProcessorFactory::Create(
        opentelemetry::exporter::otlp::OtlpGrpcExporterFactory::Create(
            opentelemetry::exporter::otlp::OtlpGrpcExporterOptions()),
        sdktrace::BatchSpanProcessorOptions()));
  } else if (exporter == "otlp") {
    processors.push_back(sdktrace::BatchSpanProcessorFactory::Create(
        opentelemetry::exporter::otlp::OtlpHttpExporterFactory::Create(
            opentelemetry::exporter::otlp::OtlpHttpExporterOptions()),
        sdktrace::BatchSpanProcessorOptions()));
  } else if (exporter == "console") {
    processors.push_back(sdktrace::SimpleSpanProcessorFactory::Create(
        opentelemetry::exporter::trace::OStreamSpanExporterFactory::Create()));
  } else if (exporter != "none") {
    std::fprintf(stderr, "Unsupported OTEL_TRACES_EXPORTER %s\n", exporter.c_str());
    std::exit(1);
  }

  std::unique_ptr<sdktrace::Sampler> sampler;
  if (env("OTEL_TRACES_SAMPLER", "always_on") == "always_off") {
    sampler = sdktrace::AlwaysOffSamplerFactory::Create();
  } else {
    sampler = sdktrace::AlwaysOnSamplerFactory::Create();
  }

  auto resource = opentelemetry::sdk::resource::Resource::Create(
      {{"service.name", env("OTEL_SERVICE_NAME", "moobench-c")}});
  provider = sdktrace::TracerProviderFactory::Create(std::move(processors), resource, std::move(sampler)).release();
  auto *tracerHandle = new nostd::shared_ptr<trace::Tracer>(provider->GetTracer("MooBench.OpenTelemetry"));
  tracer = tracerHandle->get();
  // atexit handlers registered here run before the libraries are finalized
  std::atexit(shutdownOpenTelemetry);
}

}  // namespace

extern "C" {

NO_INSTRUMENT void __cyg_profile_func_enter(void *function, void * /* callSite */) {
  if (tracer == nullptr) {
    return;
  }
  auto span = tracer->StartSpan(functionName(function));
  frames.push_back(Frame{span, trace::Scope(span)});
}

NO_INSTRUMENT void __cyg_profile_func_exit(void * /* function */, void * /* callSite */) {
  if (frames.empty()) {
    return;
  }
  frames.back().span->End();
  frames.pop_back();
}

}  // extern "C"
