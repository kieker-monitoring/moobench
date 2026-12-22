function get_os_path {
  local raw_path=$1
  if command -v cygpath &> /dev/null; then cygpath -w "$raw_path"; else echo "$raw_path"; fi
}

function createOtelConfig() {
  loop="$1"
  filename="$2"
  cat > "${BASE_DIR}/config.ini" << EOF
[Benchmark]
total_calls = ${TOTAL_NUM_OF_CALLS}
recursion_depth = ${RECURSION_DEPTH}
method_time = ${METHOD_TIME}
config_path = ${BASE_DIR}/monitoring.ini
instrumentation_on = False
output_filename = $filename
$(energyIniEntry)
EOF
  # Setting instrumentation_on to False is required to disable Kieker
}

function runNoInstrumentation {
  local config=$1
  local loop=$2

  # Define Paths using variables from init.sh (RESULTS_DIR) and config.rc (RAWFN)
  local RAW_CSV="${RESULTS_DIR}/raw-${loop}-${RECURSION_DEPTH}-${config}.csv"
  local CSV_FILE=$(get_os_path "$RAW_CSV")
  createOtelConfig $loop $CSV_FILE

  local LOG_FILE="${RESULTS_DIR}/output_${loop}-${RECURSION_DEPTH}-${config}.txt"

  echo " # Running Config $config: ${TITLE[$config]} (Iter $loop)"

  ENABLE_OTEL="false" \
    $(perfPrefix ${config}) "${PYTHON}" "$MOOBENCH_BIN_PY" "$CONFIG_FILE" > "$LOG_FILE" 2>&1
}

function runOpenTelemetryNoExport {
  local config=$1
  local loop=$2

  local RAW_CSV="${RESULTS_DIR}/raw-${loop}-${RECURSION_DEPTH}-${config}.csv"
  local CSV_FILE=$(get_os_path "$RAW_CSV")
  createOtelConfig $loop $CSV_FILE

  local LOG_FILE="${RESULTS_DIR}/output_${loop}-${RECURSION_DEPTH}-${config}.txt"

  echo " # Running Config $config: ${TITLE[$config]} (Iter $loop)"

  ENABLE_OTEL="true" \
    OTEL_TRACES_EXPORTER="none" \
    OTEL_METRICS_EXPORTER="none" \
    OTEL_LOGS_EXPORTER="none" \
    $(perfPrefix ${config}) "${PYTHON}" "$MOOBENCH_BIN_PY" "$CONFIG_FILE" > "$LOG_FILE" 2>&1
}

function runOpenTelemetryZipkin {
  local config=$1
  local loop=$2

  local RAW_CSV="${RESULTS_DIR}/raw-${loop}-${RECURSION_DEPTH}-${config}.csv"
  local CSV_FILE=$(get_os_path "$RAW_CSV")
  createOtelConfig $loop $CSV_FILE

  local LOG_FILE="${RESULTS_DIR}/output_${loop}-${RECURSION_DEPTH}-${config}.txt"

  startZipkin
  echo " # Running Config $config: ${TITLE[$config]} (Iter $loop)"

  ENABLE_OTEL="true" \
    OTEL_SERVICE_NAME="moobench-python" \
    OTEL_TRACES_EXPORTER="zipkin" \
    OTEL_EXPORTER_ZIPKIN_ENDPOINT="http://localhost:9411/api/v2/spans" \
    OTEL_METRICS_EXPORTER="none" \
    OTEL_LOGS_EXPORTER="none" \
    $(perfPrefix ${config}) "${PYTHON}" "$MOOBENCH_BIN_PY" "$CONFIG_FILE" > "$LOG_FILE" 2>&1

  stopBackgroundProcess
}

function runOpenTelemetryOtlp {
  local config=$1
  local loop=$2

  local RAW_CSV="${RESULTS_DIR}/raw-${loop}-${RECURSION_DEPTH}-${config}.csv"
  local CSV_FILE=$(get_os_path "$RAW_CSV")
  createOtelConfig $loop $CSV_FILE

  local LOG_FILE="${RESULTS_DIR}/output_${loop}-${RECURSION_DEPTH}-${config}.txt"

  startJaegerOtlp
  echo " # Running Config $config: ${TITLE[$config]} (Iter $loop)"

  ENABLE_OTEL="true" \
    OTEL_SERVICE_NAME="moobench-python" \
    OTEL_TRACES_EXPORTER="otlp" \
    OTEL_EXPORTER_OTLP_ENDPOINT="http://localhost:4317" \
    OTEL_METRICS_EXPORTER="none" \
    OTEL_LOGS_EXPORTER="none" \
    $(perfPrefix ${config}) "${PYTHON}" "$MOOBENCH_BIN_PY" "$CONFIG_FILE" > "$LOG_FILE" 2>&1

  stopBackgroundProcess
}


function runOpenTelemetryReceiver {
  local config=$1
  local loop=$2

  local RAW_CSV="${RESULTS_DIR}/raw-${loop}-${RECURSION_DEPTH}-${config}.csv"
  local CSV_FILE=$(get_os_path "$RAW_CSV")
  createOtelConfig $loop $CSV_FILE

  local LOG_FILE="${RESULTS_DIR}/output_${loop}-${RECURSION_DEPTH}-${config}.txt"

  startOtlpReceiver ${config}
  echo " # Running Config $config: ${TITLE[$config]} (Iter $loop)"

  ENABLE_OTEL="true" \
    OTEL_SERVICE_NAME="moobench-python" \
    OTEL_TRACES_EXPORTER="otlp" \
    OTEL_EXPORTER_OTLP_ENDPOINT="http://localhost:4317" \
    OTEL_METRICS_EXPORTER="none" \
    OTEL_LOGS_EXPORTER="none" \
    $(perfPrefix ${config}) "${PYTHON}" "$MOOBENCH_BIN_PY" "$CONFIG_FILE" > "$LOG_FILE" 2>&1

  stopOtlpReceiver
}

function executeBenchmark {
  for config in $MOOBENCH_CONFIGURATIONS; do
    case $config in
    0) runNoInstrumentation 0 $i ;;
    1) runOpenTelemetryNoExport 1 $i ;;
    2) runOpenTelemetryZipkin 2 $i ;;
    3) runOpenTelemetryOtlp 3 $i ;;
    7) runOpenTelemetryReceiver 7 $i ;;
    esac
    sleep 1
  done
}
