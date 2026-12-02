# OpenTelemetry specific functions

# ensure the script is sourced
if [ "${BASH_SOURCE[0]}" -ef "$0" ]; then
	echo "Hey, you should source this script, not execute it!"
	exit 1
fi

function getAgent() {
	if [ ! -f "${BASE_DIR}/lib/opentelemetry-javaagent.jar" ]; then
		mkdir -p "${BASE_DIR}/lib"
		wget --output-document="${AGENT_JAR}" \
			https://github.com/open-telemetry/opentelemetry-java-instrumentation/releases/latest/download/opentelemetry-javaagent.jar
	fi
}

function startJaeger {
	if [ ! -d "${BASE_DIR}/jaeger-1.24.0-linux-amd64" ]; then
		cd "${BASE_DIR}"
		wget https://github.com/jaegertracing/jaeger/releases/download/v1.24.0/jaeger-1.24.0-linux-amd64.tar.gz
		tar -xvf jaeger-1.24.0-linux-amd64.tar.gz
		rm jaeger-1.24.0-linux-amd64.tar.gz
	fi

	cd "${BASE_DIR}/jaeger-1.24.0-linux-amd64"
	"${BASE_DIR}/jaeger-1.24.0-linux-amd64/jaeger-all-in-one" &>"${BASE_DIR}/jaeger-1.24.0-linux-amd64/jaeger.log" &
	cd "${BASE_DIR}"
}

function cleanup {
	[ -f "${BASE_DIR}/hotspot.log" ] && mv "${BASE_DIR}/hotspot.log" "${RESULTS_DIR}/hotspot-${i}-$RECURSION_DEPTH-${k}.log"
	echo >>"${BASE_DIR}/OpenTelemetry.log"
	echo >>"${BASE_DIR}/OpenTelemetry.log"
	sync
	sleep "${SLEEP_TIME}"
}

## Execute Benchmark
function executeBenchmark() {
	for index in $MOOBENCH_CONFIGURATIONS; do
		case $index in
		0) runNoInstrumentation 0 ;;
		1) runOpenTelemetryNoLogging 1 ;;
		2) runOpenTelemetryLogging 2 ;;
		3) runOpenTelemetryZipkin 3 ;;
		4) runOpenTelemetryPrometheus 4 ;;
		6) runOpenTelemetryZipkinCassandra 6 ;;
		esac

		cleanup
	done
}

# experiment setups

function runNoInstrumentation {
<<<<<<< HEAD
    # No instrumentation
    k=$1
    info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
    export SU_T_JAVA_OPTS="${JAVA_ARGS_NOINSTR}"
    "${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-$RECURSION_DEPTH-${k}.csv" \
        --total-calls "${TOTAL_NUM_OF_CALLS}" \
        --method-time "${METHOD_TIME}" \
        --total-threads "${THREADS}" \
        --recursion-depth "${RECURSION_DEPTH}" \
        $(energyParams) \
        ${MORE_PARAMS} &> "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
}

function runOpenTelemetryNoLogging {
    # OpenTelemetry Instrumentation Logging Deactivated
    k=$1
    info " # ${i}.$RECURSION_DEPTH.${k} "${TITLE[$k]}
    export SU_T_JAVA_OPTS="${JAVA_ARGS_OPENTELEMETRY_LOGGING_DEACTIVATED}"
    "${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-$RECURSION_DEPTH-${k}.csv" \
        --total-calls "${TOTAL_NUM_OF_CALLS}" \
        --method-time "${METHOD_TIME}" \
        --total-threads "${THREADS}" \
        --recursion-depth "${RECURSION_DEPTH}" \
        $(energyParams) \
        ${MORE_PARAMS} &> "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
}

function runOpenTelemetryLogging {
    # OpenTelemetry Instrumentation Logging
    k=$1
    info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
    export SU_T_JAVA_OPTS="${JAVA_ARGS_OPENTELEMETRY_LOGGING}"
    "${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv" \
        --total-calls "${TOTAL_NUM_OF_CALLS}" \
        --method-time "${METHOD_TIME}" \
        --total-threads "${THREADS}" \
        --recursion-depth "${RECURSION_DEPTH}" \
        $(energyParams) \
        ${MORE_PARAMS} &> "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
    if [ ! "$DEBUG" = true ]; then
        rm "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
  else
        debug "Keeping opentelemetry logging file"
  fi
}

function runOpenTelemetryZipkin {
    # OpenTelemetry Instrumentation Zipkin
    k=$1
    startZipkin
    info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
    export SU_T_JAVA_OPTS="${JAVA_ARGS_OPENTELEMETRY_ZIPKIN}"
    "${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv" \
        --total-calls "${TOTAL_NUM_OF_CALLS}" \
        --method-time "${METHOD_TIME}" \
        --total-threads "${THREADS}" \
        --recursion-depth "${RECURSION_DEPTH}" \
        $(energyParams) \
        ${MORE_PARAMS} &> "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
    stopBackgroundProcess
    sleep "${SLEEP_TIME}"
}

function runOpenTelemetryZipkinCassandra {
    # OpenTelemetry Instrumentation Zipkin
    k=$1
    startCassandra
    startZipkin
    info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
    export SU_T_JAVA_OPTS="${JAVA_ARGS_OPENTELEMETRY_ZIPKIN}"
    "${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv" \
        --total-calls "${TOTAL_NUM_OF_CALLS}" \
        --method-time "${METHOD_TIME}" \
        --total-threads "${THREADS}" \
        --recursion-depth "${RECURSION_DEPTH}" \
        $(energyParams) \
        ${MORE_PARAMS} &> "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
    stopCassandra
    stopBackgroundProcess
    sleep "${SLEEP_TIME}"
}

function runOpenTelemetryJaeger {
    # OpenTelemetry Instrumentation Jaeger
    k=$1
    startJaeger
    info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
    export SU_T_JAVA_OPTS="${JAVA_ARGS_OPENTELEMETRY_JAEGER}"
    "${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv" \
        --total-calls "${TOTAL_NUM_OF_CALLS}" \
        --method-time "${METHOD_TIME}" \
        --total-threads "${THREADS}" \
        --recursion-depth "${RECURSION_DEPTH}" \
        $(energyParams) \
        ${MORE_PARAMS} &> "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
    stopBackgroundProcess
    sleep "${SLEEP_TIME}"
}

function runOpenTelemetryPrometheus {
    # OpenTelemetry Instrumentation Prometheus
    k=$1
    startPrometheus 9464
    info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
    export SU_T_JAVA_OPTS="${JAVA_ARGS_OPENTELEMETRY_PROMETHEUS}"
    "${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv" \
        --total-calls "${TOTAL_NUM_OF_CALLS}" \
        --method-time "${METHOD_TIME}" \
        --total-threads "${THREADS}" \
        --recursion-depth "${RECURSION_DEPTH}" \
        $(energyParams) \
        ${MORE_PARAMS} &> "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
    stopBackgroundProcess
    sleep $SLEEP_TIME
=======
	# No instrumentation
	k=$1
	info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
	export SU_T_JAVA_OPTS="${JAVA_ARGS_NOINSTR}"
	"${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-$RECURSION_DEPTH-${k}.csv" \
		--total-calls "${TOTAL_NUM_OF_CALLS}" \
		--method-time "${METHOD_TIME}" \
		--total-threads "${THREADS}" \
		--recursion-depth "${RECURSION_DEPTH}" \
		${MORE_PARAMS} &>"${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
}

function runOpenTelemetryNoLogging {
	# OpenTelemetry Instrumentation Logging Deactivated
	k=$1
	info " # ${i}.$RECURSION_DEPTH.${k} "${TITLE[$k]}
	export SU_T_JAVA_OPTS="${JAVA_ARGS_OPENTELEMETRY_LOGGING_DEACTIVATED}"
	"${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-$RECURSION_DEPTH-${k}.csv" \
		--total-calls "${TOTAL_NUM_OF_CALLS}" \
		--method-time "${METHOD_TIME}" \
		--total-threads "${THREADS}" \
		--recursion-depth "${RECURSION_DEPTH}" \
		${MORE_PARAMS} &>"${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
}

function runOpenTelemetryLogging {
	# OpenTelemetry Instrumentation Logging
	k=$1
	info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
	export SU_T_JAVA_OPTS="${JAVA_ARGS_OPENTELEMETRY_LOGGING}"
	"${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv" \
		--total-calls "${TOTAL_NUM_OF_CALLS}" \
		--method-time "${METHOD_TIME}" \
		--total-threads "${THREADS}" \
		--recursion-depth "${RECURSION_DEPTH}" \
		${MORE_PARAMS} &>"${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
	if [ ! "$DEBUG" = true ]; then
		rm "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
	else
		debug "Keeping opentelemetry logging file"
	fi
}

function runOpenTelemetryZipkin {
	# OpenTelemetry Instrumentation Zipkin
	k=$1
	startZipkin
	info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
	export SU_T_JAVA_OPTS="${JAVA_ARGS_OPENTELEMETRY_ZIPKIN}"
	"${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv" \
		--total-calls "${TOTAL_NUM_OF_CALLS}" \
		--method-time "${METHOD_TIME}" \
		--total-threads "${THREADS}" \
		--recursion-depth "${RECURSION_DEPTH}" \
		${MORE_PARAMS} &>"${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
	stopBackgroundProcess
	sleep "${SLEEP_TIME}"
}

function runOpenTelemetryZipkinCassandra {
	# OpenTelemetry Instrumentation Zipkin
	k=$1
	startCassandra
	startZipkin
	info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
	export SU_T_JAVA_OPTS="${JAVA_ARGS_OPENTELEMETRY_ZIPKIN}"
	"${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv" \
		--total-calls "${TOTAL_NUM_OF_CALLS}" \
		--method-time "${METHOD_TIME}" \
		--total-threads "${THREADS}" \
		--recursion-depth "${RECURSION_DEPTH}" \
		${MORE_PARAMS} &>"${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
	stopCassandra
	stopBackgroundProcess
	sleep "${SLEEP_TIME}"
}

function runOpenTelemetryJaeger {
	# OpenTelemetry Instrumentation Jaeger
	k=$1
	startJaeger
	info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
	export SU_T_JAVA_OPTS="${JAVA_ARGS_OPENTELEMETRY_JAEGER}"
	"${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv" \
		--total-calls "${TOTAL_NUM_OF_CALLS}" \
		--method-time "${METHOD_TIME}" \
		--total-threads "${THREADS}" \
		--recursion-depth "${RECURSION_DEPTH}" \
		${MORE_PARAMS} &>"${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
	stopBackgroundProcess
	sleep "${SLEEP_TIME}"
}

function runOpenTelemetryPrometheus {
	# OpenTelemetry Instrumentation Prometheus
	k=$1
	startPrometheus 9464
	info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
	export SU_T_JAVA_OPTS="${JAVA_ARGS_OPENTELEMETRY_PROMETHEUS}"
	"${MOOBENCH_BIN}" --output-filename "${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv" \
		--total-calls "${TOTAL_NUM_OF_CALLS}" \
		--method-time "${METHOD_TIME}" \
		--total-threads "${THREADS}" \
		--recursion-depth "${RECURSION_DEPTH}" \
		${MORE_PARAMS} &>"${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
	stopBackgroundProcess
	sleep $SLEEP_TIME
>>>>>>> main
}

# end
