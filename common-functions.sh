#!/bin/bash

#
# Common functions used in scripts.
#

# ensure the script is sourced
if [ "${BASH_SOURCE[0]}" -ef "$0" ]; then
  echo "Hey, you should source this script, not execute it!"
  exit 1
fi

#
# functions
#

function getSum {
  awk '{sum += $1; square += $1^2} END {print "Average: "sum/NR" Standard Deviation: "sqrt(square / NR - (sum/NR)^2)" Count: "NR}'
}

function getDefaultConfiguration {
  case "$1" in
  "Kieker-java")
    echo "5"
    exit
    ;;
  "OpenTelemetry-java") echo "4" ;;
  "inspectIT-java") echo "3" ;;
  "pinpoint-java") echo "4" ;;
  "elasticapm-java") echo "3" ;;
  "Scouter-java") echo "2" ;;
  "Skywalking-java") echo "2" ;;
  *) echo "-1" ;;
  esac
}

## Clean up raw results
function cleanupResults() {
  zip -jqr ${RESULTS_DIR}/results.zip ${RAWFN}*
  rm -f ${RAWFN}*
  [ -f ${DATA_DIR}/nohup.out ] && cp ${DATA_DIR}/nohup.out ${RESULTS_DIR}
  [ -f ${DATA_DIR}/nohup.out ] && > ${DATA_DIR}/nohup.out
}

function createRLabels() {
  # Create R labels for the executed configurations, in the order of
  # MOOBENCH_CONFIGURATIONS (the R scripts map configuration indices to labels
  # by their position in configs.indices)
  LABELS=""
  for I in $MOOBENCH_CONFIGURATIONS; do
    title="${TITLE[$I]}"
    if [ "$LABELS" == "" ]; then
      LABELS="\"$title\""
    else
      LABELS="${LABELS}, \"$title\""
    fi
  done
  echo $LABELS
}

## Energy entry for SuTs configured by an ini file (SuT-c, SuT-python)
function energyIniEntry() {
  if [ "${ENERGY,,}" == "true" ]; then
    echo "energy_output = ${RAWFN}-energy.csv"
  fi
}

## Generate Results file
function runStatistics() {
  if [ "${TOTAL_NUM_OF_CALLS}" == 1 ]; then
    export SKIP=0
  else
    export SKIP=${TOTAL_NUM_OF_CALLS}/2
  fi
  INDICES=$(echo $MOOBENCH_CONFIGURATIONS | tr " " ",")
  echo "Indices: $INDICES"
  if [ "${DROP_OUTLIERS,,}" == "true" ]; then
    R_DROP_OUTLIERS=TRUE
  else
    R_DROP_OUTLIERS=FALSE
  fi
  if [ "${REPORT_METHOD_TIME,,}" == "true" ]; then
    R_REPORT_METHOD_TIME=TRUE
  else
    R_REPORT_METHOD_TIME=FALSE
  fi
  R --vanilla --silent << EOF
results_fn="${RAWFN}"
out_yaml_fn="${RESULTS_DIR}/results.yaml"
configs.loop=${NUM_OF_LOOPS}
configs.recursion=${RECURSION_DEPTH}
configs.labels=c($LABELS)
configs.framework_name="${FRAMEWORK_NAME}"
configs.indices=c($INDICES)
results.count=${TOTAL_NUM_OF_CALLS}
results.skip=${SKIP}
configs.drop_outliers=${R_DROP_OUTLIERS}
configs.time_unit=${TIME_UNIT:-1000}
configs.report_method_time=${R_REPORT_METHOD_TIME}
source("${RSCRIPT_PATH}")
EOF
}

## Generate Energy Results file
function runEnergyStatistics() {
  ENERGY_FILE="${RAWFN}-energy.csv"
  if [ ! -s "${ENERGY_FILE}" ]; then
    return
  fi
  ENERGY_INDICES=$(echo $MOOBENCH_CONFIGURATIONS | tr " " ",")
  RAPL_MAX_RANGE=$(cat /sys/class/powercap/intel-rapl:0/max_energy_range_uj 2> /dev/null || echo 0)
  R --vanilla --silent << EOF
energy_fn="${ENERGY_FILE}"
out_report_fn="${RESULTS_DIR}/energy-report.txt"
out_csv_fn="${RESULTS_DIR}/energy-summary.csv"
configs.labels=c($LABELS)
configs.indices=c($ENERGY_INDICES)
configs.framework_name="${FRAMEWORK_NAME}"
configs.threads=${THREADS}
configs.recursion=${RECURSION_DEPTH}
configs.rapl_max_range=${RAPL_MAX_RANGE}
results.count=${TOTAL_NUM_OF_CALLS}
source("${ENERGY_RSCRIPT_PATH}")
EOF
}

## Energy parameters for the benchmark call
function energyParams() {
  if [ "${ENERGY,,}" == "true" ]; then
    echo "--Energy --energy-output ${RAWFN}-energy.csv"
  fi
}

## Returns the perf command, that is used as a prefix if analysis with perf should be used.
# Activated by setting MOOBENCH_PERF=<event,list>   (passed to perf stat -e)
#
# To avoid multiplexing, use at maximum 6 counters (AMD), e.g.
# 1) MOOBENCH_PERF=cycles,instructions,branch-misses,cache-misses
# 2) MOOBENCH_PERF=cycles,instructions,L1-icache-load-misses,iTLB-load-misses,L1-dcache-load-misses,dTLB-load-misses
function perfPrefix() {
  if [ -n "${MOOBENCH_PERF}" ]; then
    echo "perf stat -x ; -e ${MOOBENCH_PERF} -o ${RAWFN}-perf_${i}_${RECURSION_DEPTH}_${1}.csv --"
  fi
}

# Directory for downloaded data sinks (Zipkin, Jaeger), shared by all frameworks;
# a sink is only downloaded if it is not present there yet.
MISC_DIR="$(
            cd "$(dirname "${BASH_SOURCE[0]}")"
                                                 pwd
)/tools/misc"

function startZipkin {
  if [ ! -f "${MISC_DIR}/zipkin/zipkin.jar" ]; then
    mkdir -p "${MISC_DIR}/zipkin"
    cd "${MISC_DIR}/zipkin"
    curl -sSL https://zipkin.io/quickstart.sh | bash -s
  else
    cd "${MISC_DIR}/zipkin"
  fi
  checkPortsFree 9411
  java -Xmx6g -jar "${MISC_DIR}/zipkin/zipkin.jar" &> "${MISC_DIR}/zipkin/zipkin.txt" &
  pid=$!
  sleep 5
  cd "${BASE_DIR}"
}

function periodicallyCurlPrometheus {
  PROMETHEUS_PORT=$1
  sleep 5
  while [ true ]; do
    echo "Curling for prometheus simulation..."
    curl localhost:$PROMETHEUS_PORT/metrics
    sleep 15
  done
}

function startPrometheus {
  periodicallyCurlPrometheus $1 &
  pid=$!
}

function stopBackgroundProcess {
  kill $pid
}

function isPortOpen {
  true 2>/dev/null <"/dev/tcp/127.0.0.1/$1"
}

function checkPortsFree {
  for port in "$@"; do
    if isPortOpen "${port}"; then
      error "Port ${port} should be free, but is not"
      exit 1
  fi
  done
}


# Jaeger v2 (single binary, in-memory storage) as OTLP sink; no docker needed.
JAEGER_VERSION=${JAEGER_VERSION:-2.23.0}

function getJaeger {
  local jaegerDir="${MISC_DIR}/jaeger-${JAEGER_VERSION}-linux-amd64"
  if [ ! -x "${jaegerDir}/jaeger" ]; then
    local archive="jaeger-${JAEGER_VERSION}-linux-amd64"
    local url="https://github.com/jaegertracing/jaeger/releases/download/v${JAEGER_VERSION}"
    mkdir -p "${MISC_DIR}"
    cd "${MISC_DIR}"
    curl -sSfLO "${url}/${archive}.tar.gz"
    curl -sSfLO "${url}/${archive}.sha256sum.txt"
    tar -xzf "${archive}.tar.gz"
    if ! sha256sum -c "${archive}.sha256sum.txt"; then
      error "Checksum of jaeger binary does not match"
      exit 1
    fi

    rm -f "${archive}.tar.gz" "${archive}.sha256sum.txt" "${jaegerDir}/example-hotrod"
    cd "${BASE_DIR}"
  fi
}

# Starts Jaeger, which receives OTLP on ports 4317 (gRPC) and 4318 (HTTP)
function startJaegerOtlp {
  getJaeger
  checkPortsFree 4317 4318 9411 16686
  "${MISC_DIR}/jaeger-${JAEGER_VERSION}-linux-amd64/jaeger" &> "${RESULTS_DIR}/jaeger-${i}.log" &
  pid=$!
  sleep 5
}

# OTLP/gRPC receiver (tools/receiver-otlp, built by setup.sh) that decodes and
# counts the spans, but discards them; data sink without the cost of a tracing
# backend, comparable to the Kieker TCP receiver (tools/receiver-kieker)
RECEIVER_OTLP_JAR="$(
            cd "$(dirname "${BASH_SOURCE[0]}")"
                                                 pwd
)/tools/receiver-otlp/build/libs/receiver-otlp.jar"

# $1 = configuration index (for the name of the log file)
function startOtlpReceiver {
  checkFile receiver-otlp "${RECEIVER_OTLP_JAR}"
  checkPortsFree 4317
  java -jar "${RECEIVER_OTLP_JAR}" 4317 &> "${RESULTS_DIR}/receiver-otlp_${i}_${RECURSION_DEPTH}_$1.log" &
  pid=$!
  # wait until the port is open, at most 30 seconds
  for _ in $(seq 1 60); do
    if isPortOpen 4317; then
      return
    fi
    sleep 0.5
  done
  error "OTLP receiver did not open port 4317"
  exit 1
}

# Waits for the receiver to terminate, so its log contains the number of
# received spans (to check whether the SDK dropped spans) and the port is free
function stopOtlpReceiver {
  kill "${pid}"
  wait "${pid}"
}

function writeConfiguration() {
  uname -a > "${RESULTS_DIR}/configuration.txt"
  "${JAVA_BIN}" ${JAVA_ARGS} -version 2>> "${RESULTS_DIR}/configuration.txt"
  cat << EOF >> "${RESULTS_DIR}/configuration.txt"
JAVA_ARGS: ${JAVA_ARGS}

Runtime: circa ${TIME} seconds

SLEEP_TIME=${SLEEP_TIME}
NUM_OF_LOOPS=${NUM_OF_LOOPS}
TOTAL_NUM_OF_CALLS=${TOTAL_NUM_OF_CALLS}
METHOD_TIME=${METHOD_TIME}
THREADS=${THREADS}
RECURSION_DEPTH=${RECURSION_DEPTH}
DROP_OUTLIERS=${DROP_OUTLIERS}
TIME_UNIT=${TIME_UNIT}
REPORT_METHOD_TIME=${REPORT_METHOD_TIME}
EOF
  sync
}

function startCassandra {
  mkdir -p cassandra-data
  docker run -d --name cassandra \
    -v $(pwd)/cassandra-data:/var/lib/cassandra \
    -p 9042:9042 \
    cassandra:3.11.19
  container=$(docker ps | grep cassandra | awk '{print $1}')

  waitForDockerStartup $container "Startup complete"

  export STORAGE_TYPE=cassandra3
  export CASSANDRA_CONTACT_POINTS=127.0.0.1
  export CASSANDRA_KEYSPACE=zipkin3
}

function stopCassandra {
  docker logs cassandra &> "${RESULTS_DIR}/cassandra_logs.txt"
  docker rm -f cassandra
}

function waitForDockerStartup {
  containerName=$1
  textToWaitFor=$2

  sync
  sleep 5

  echo "Waiting for container $containerName to print log $textToWaitFor"
  attempt=0
  while [ $attempt -le 150 ]; do
    attempt=$(($attempt + 1))
    echo "Waiting for container $containerName to print log $textToWaitFor (attempt: $attempt)..."
    result=$(docker logs $containerName 2>&1)
    if grep -q "$textToWaitFor" <<< $result; then
      echo "$containerName contains $textToWaitFor!"
      break
    fi
    sleep 5
  done

  result=$(docker logs $containerName 2>&1)
  if ! grep -q "$textToWaitFor" <<< $result; then
    echo "$containerName did not print $textToWaitFor even after waiting - exiting"
    echo
    echo
    docker logs $containerName
    exit 1
  fi
}

function getStatisticsOfMeasurementFile {
  RESULT_FILE=$1
  raw_length=$(cat "${RESULT_FILE}" | wc -l)
  if [ "${raw_length}" == "0" ]; then
    error "Result file '${RESULT_FILE}' is empty."
    exit 1
  fi
  CALLS_AFTER_WARMUP=$(($raw_length / 2))
  cat "${RESULT_FILE}" | awk -F';' '{print $2}' | getSum | tr "\n" " "
  tail -n $CALLS_AFTER_WARMUP "${RESULT_FILE}" | awk -F';' '{print $2}' | getSum
}

function printIntermediaryResults {
   loop="$1"
   ENERGY_FILE="${RAWFN}-energy.csv"
   for index in $MOOBENCH_CONFIGURATIONS; do
      RESULT_FILE="${RAWFN}-${loop}-${RECURSION_DEPTH}-${index}.csv"
      checkFile result "${RESULT_FILE}"
      info_n "Intermediary results "${TITLE[$index]}" (in ns) "
      STATS=$(getStatisticsOfMeasurementFile ${RESULT_FILE}) || {
         echo "${STATS}"
         exit 1
    }

      ENERGY_TEXT=""
      if [ -s "${ENERGY_FILE}" ]; then
         RESULT_NAME=$(basename "${RESULT_FILE}")
         ENERGY_UJ=$(awk -F';' -v name="${RESULT_NAME}" '$1 == name {printf "%.0f\n", $3 - $2}' "${ENERGY_FILE}" | tail -n 1)
         if [ -n "${ENERGY_UJ}" ]; then
            ENERGY_TEXT=" Energy: ${ENERGY_UJ} µJ"
      fi
    fi
      echo "${STATS}${ENERGY_TEXT}"
  done
}

function checkMoobenchConfiguration {
  for configurationId in $MOOBENCH_CONFIGURATIONS; do
    echo "Checking: $configurationId"
    label="${TITLE[$configurationId]}"
    echo "Label: $label"
    if [ -z "$label" ]; then
      echo "Configuration is not defined: $configurationId"
      exit 1
    fi
  done
}

function executeAllLoops {
  writeConfiguration
  checkMoobenchConfiguration
  #
  # Run benchmark
  #

  info "----------------------------------"
  info "Running benchmark..."
  info "----------------------------------"

  for ((i = 1; i <= ${NUM_OF_LOOPS}; i += 1)); do
    info "## Starting iteration ${i}/${NUM_OF_LOOPS}"

    executeBenchmark
    printIntermediaryResults "${i}"
  done

  # Create R labels
  LABELS=$(createRLabels)
  runStatistics
  runEnergyStatistics

  cleanupResults

  checkFile results.yaml "${RESULTS_DIR}/results.yaml"
  checkFile results.yaml "${RESULTS_DIR}/results.zip"

  info "Done."
}

#
# reporting
#

export RED='\033[1;31m'
export WHITE='\033[1;37m'
export YELLOW='\033[1;33m'
export NC='\033[0m'

if [ "$BATCH_MODE" == "yes" ]; then
  export ERROR="[error]"
  export WARNING="[warning]"
  export INFO="[info]"
  export DEBUG_INFO="[debug]"
else
  export ERROR="${RED}[error]${NC}"
  export WARNING="${YELLOW}[warning]${NC}"
  export INFO="${WHITE}[info]${NC}"
  export DEBUG_INFO="${WHITE}[debug]${NC}"
fi

function error() {
  echo -e "${ERROR} $@"
  if [ "${_STOP_ON_ERROR}" == "true" ]; then
    exit 1
  fi
}

function warn() {
  echo -e "${WARNING} $@"
}

function info() {
  echo -e "${INFO} $@"
}

function info_n() {
  echo -n -e "${INFO} $@"
}

function debug() {
  if [ "${DEBUG}" == "yes" ]; then
    echo -e "${DEBUG_INFO} $@"
  fi
}

# $1 = NAME, $2 = EXECUTABLE
function checkExecutable() {
  if [ "$2" == "" ]; then
    error "$1 variable for executable not set."
    exit 1
  fi
  if [ ! -x "$2" ]; then
    error "$1 not found at: $2"
    exit 1
  fi
}

# $1 = NAME, $2 = FILE
function checkFile() {
  if [ "$2" == "" ]; then
    error "$1 variable for file not set."
    exit 1
  fi
  if [ ! -f "$2" ]; then
    if [ "$3" == "clean" ]; then
      touch "$2"
    else
      error "$1 not found at: $2"
      exit 1
    fi
  else
    if [ "$3" == "clean" ]; then
      info "$1 recreated, now empty"
      rm -f "$2"
      touch "$2"
    fi
  fi
}

# $1 = NAME, $2 = FILE
function checkDirectory() {
  if [ "$2" == "" ]; then
    error "$1 directory variable not set."
    exit 1
  fi
  if [ ! -d "$2" ]; then
    if [ "$3" == "create" ] || [ "$3" == "recreate" ]; then
      info "$1: directory does not exist, creating it"
      mkdir -p "$2"
    else
      error "$1: directory $2 does not exist."
      exit 1
    fi
  else
    if [ "$3" == "recreate" ]; then
      info "$1: exists, recreating it"
      rm -rf "$2"
      mkdir -p "$2"
    fi
  fi
}

function showParameter() {
  info "FRAMEWORK_NAME ${FRAMEWORK_NAME}"
  info "MOOBENCH_CONFIGURATIONS ${MOOBENCH_CONFIGURATIONS}"
  info "RESULTS_DIR ${RESULTS_DIR}"
  info "RAWFN ${RAWFN}"
  info "JAVA_BIN ${JAVA_BIN}"
  info "SLEEP_TIME ${SLEEP_TIME}"
  info "NUM_OF_LOOPS ${NUM_OF_LOOPS}"
  info "THREADS ${THREADS}"
  info "RECURSION_DEPTH ${RECURSION_DEPTH}"
  info "TOTAL_NUM_OF_CALLS ${TOTAL_NUM_OF_CALLS}"
  info "METHOD_TIME ${METHOD_TIME}"
  info "DEBUG ${DEBUG}"
  info "DROP_OUTLIERS ${DROP_OUTLIERS}"
  info "TIME_UNIT ${TIME_UNIT}"
  info "REPORT_METHOD_TIME ${REPORT_METHOD_TIME}"
}
