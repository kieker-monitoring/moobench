# OpenTelemetry-go specific functions

# ensure the script is sourced
if [ "${BASH_SOURCE[0]}" -ef "$0" ]; then
  echo "Hey, you should source this script, not execute it!"
  exit 1
fi

function buildBinaries {
  # pure Go build, no C toolchain needed
  export CGO_ENABLED=0
  checkFile sut-go-module "${SUT_GO_DIR}/go.mod"
  checkFile otel-go-module "${OTEL_GO_DIR}/go.mod"
  (cd "${SUT_GO_DIR}" && "${GO_BIN}" build -o "${SUT_GO_BIN}" ./cmd/sut-go) &> "${RESULTS_DIR}/build-sut.txt" ||
     {
       cat "${RESULTS_DIR}/build-sut.txt"
                                           error "Building SuT-go failed"
                                                                           exit 1
    }
  (cd "${OTEL_GO_DIR}" && "${GO_BIN}" build -o "${OTEL_GO_BIN}" .) &> "${RESULTS_DIR}/build-otel.txt" ||
     {
       cat "${RESULTS_DIR}/build-otel.txt"
                                            error "Building SuT-go-OpenTelemetry failed"
                                                                                          exit 1
    }
}

function cleanup {
  sync
  sleep "${SLEEP_TIME}"
}

# $1 = configuration index, $2 = binary; OTEL_* variables are taken from the environment
function runSuT {
  local k=$1
  local binary=$2
  info " # ${i}.${RECURSION_DEPTH}.${k} ${TITLE[$k]}"
  $(perfPrefix ${k}) "${binary}" \
    --output-filename "${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv" \
    --total-calls "${TOTAL_NUM_OF_CALLS}" \
    --method-time "${METHOD_TIME}" \
    --total-threads "${THREADS}" \
    --recursion-depth "${RECURSION_DEPTH}" \
    $(energyParams) \
    &> "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
}

function runNoInstrumentation {
  runSuT $1 "${SUT_GO_BIN}"
}

function runOpenTelemetryNoExport {
  OTEL_TRACES_EXPORTER=none OTEL_METRICS_EXPORTER=none \
    runSuT $1 "${OTEL_GO_BIN}"
}

function runOpenTelemetryZipkin {
  startZipkin
  OTEL_TRACES_EXPORTER=zipkin OTEL_METRICS_EXPORTER=none \
    OTEL_EXPORTER_ZIPKIN_ENDPOINT="http://localhost:9411/api/v2/spans" \
    runSuT $1 "${OTEL_GO_BIN}"
  stopBackgroundProcess
}

function runOpenTelemetryPrometheus {
  startPrometheus 9464
  OTEL_TRACES_EXPORTER=none OTEL_METRICS_EXPORTER=prometheus OTEL_EXPORTER_PROMETHEUS_PORT=9464 \
    runSuT $1 "${OTEL_GO_BIN}"
  stopBackgroundProcess
}

function runOpenTelemetryOtlp {
  startJaegerOtlp
  OTEL_TRACES_EXPORTER=otlp OTEL_METRICS_EXPORTER=none \
    OTEL_EXPORTER_OTLP_ENDPOINT="http://localhost:4317" OTEL_EXPORTER_OTLP_INSECURE=true \
    runSuT $1 "${OTEL_GO_BIN}"
  stopBackgroundProcess
}

function runOpenTelemetryReceiver {
  startOtlpReceiver $1
  OTEL_TRACES_EXPORTER=otlp OTEL_METRICS_EXPORTER=none \
    OTEL_EXPORTER_OTLP_ENDPOINT="http://localhost:4317" OTEL_EXPORTER_OTLP_INSECURE=true \
    runSuT $1 "${OTEL_GO_BIN}"
  stopOtlpReceiver
}

function runOpenTelemetryConsole {
  OTEL_TRACES_EXPORTER=console OTEL_METRICS_EXPORTER=none \
    runSuT $1 "${OTEL_GO_BIN}"
  if [ ! "$DEBUG" = true ]; then
    rm -f "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_$1.txt"
  fi
}

## Execute Benchmark
function executeBenchmark() {
  for index in $MOOBENCH_CONFIGURATIONS; do
    case $index in
    0) runNoInstrumentation 0 ;;
    1) runOpenTelemetryNoExport 1 ;;
    2) runOpenTelemetryZipkin 2 ;;
    3) runOpenTelemetryPrometheus 3 ;;
    4) runOpenTelemetryOtlp 4 ;;
    5) runOpenTelemetryConsole 5 ;;
    7) runOpenTelemetryReceiver 7 ;;
    esac

    cleanup
  done
}

# end
