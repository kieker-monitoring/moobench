# OpenTelemetry-PHP specific functions

# ensure the script is sourced
if [ "${BASH_SOURCE[0]}" -ef "$0" ]; then
	echo "Hey, you should source this script, not execute it!"
	exit 1
fi

# Checks the PHP extensions and installs the composer dependencies of
# hooks.php (versions pinned by composer.lock) if missing
function installDependencies {
	checkFile sut-php "${SUT_PHP_SCRIPT}"
	checkFile otel-php-hooks "${OTEL_PHP_HOOKS}"
	for extension in opentelemetry protobuf grpc; do
		if ! "${PHP_BIN}" -d extension=${extension} -m 2>/dev/null | grep -qx "${extension}"; then
			error "PHP extension ${extension} missing, install it with: pecl install ${extension}"
			exit 1
		fi
	done
	if [ ! -f "${OTEL_PHP_DIR}/vendor/autoload.php" ]; then
		checkExecutable composer "${COMPOSER_BIN}"
		(cd "${OTEL_PHP_DIR}" && "${COMPOSER_BIN}" install --no-dev --no-interaction --ignore-platform-req=ext-opentelemetry --ignore-platform-req=ext-grpc) \
			&>"${RESULTS_DIR}/composer-install.txt" \
			|| { cat "${RESULTS_DIR}/composer-install.txt"; error "composer install for OpenTelemetry-PHP failed"; exit 1; }
	fi
}

function cleanup {
	sync
	sleep "${SLEEP_TIME}"
}

# $1 = configuration index, $2 = additional php arguments;
# OTEL_* variables are taken from the environment
function runSuT {
	local k=$1
	local phpArgs=$2
	info " # ${i}.${RECURSION_DEPTH}.${k} ${TITLE[$k]}"
	$(perfPrefix ${k}) "${PHP_BIN}" ${PHP_ARGS} ${phpArgs} "${SUT_PHP_SCRIPT}" \
		--output-filename "${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv" \
		--total-calls "${TOTAL_NUM_OF_CALLS}" \
		--method-time "${METHOD_TIME}" \
		--total-threads "${THREADS}" \
		--recursion-depth "${RECURSION_DEPTH}" \
		$(energyParams) \
		&>"${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
}

# $1 = configuration index; runs the SuT with the OpenTelemetry hooks
function runInstrumented {
	OTEL_PHP_AUTOLOAD_ENABLED=true OTEL_SERVICE_NAME=moobench-php \
		OTEL_METRICS_EXPORTER=none OTEL_LOGS_EXPORTER=none \
		runSuT $1 "${PHP_OTEL_ARGS}"
}

function runNoInstrumentation {
	runSuT $1 ""
}

function runOpenTelemetryNoExport {
	OTEL_TRACES_EXPORTER=none runInstrumented $1
}

function runOpenTelemetryZipkin {
	startZipkin
	OTEL_TRACES_EXPORTER=zipkin OTEL_EXPORTER_ZIPKIN_ENDPOINT="http://localhost:9411/api/v2/spans" \
		runInstrumented $1
	stopBackgroundProcess
}

function runOpenTelemetryOtlp {
	startJaegerOtlp
	OTEL_TRACES_EXPORTER=otlp OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf \
		OTEL_EXPORTER_OTLP_ENDPOINT="http://localhost:4318" \
		runInstrumented $1
	stopBackgroundProcess
}

# ext-grpc is only loaded for this configuration, so that the other
# configurations are not affected by it
function runOpenTelemetryReceiver {
	startOtlpReceiver $1
	PHP_OTEL_ARGS="${PHP_OTEL_ARGS} -d extension=grpc" \
		OTEL_TRACES_EXPORTER=otlp OTEL_EXPORTER_OTLP_PROTOCOL=grpc \
		OTEL_EXPORTER_OTLP_ENDPOINT="http://localhost:4317" \
		runInstrumented $1
	stopOtlpReceiver
}

function runOpenTelemetryConsole {
	OTEL_TRACES_EXPORTER=console runInstrumented $1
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
		3) runOpenTelemetryOtlp 3 ;;
		4) runOpenTelemetryConsole 4 ;;
		7) runOpenTelemetryReceiver 7 ;;
		esac

		cleanup
	done
}

# end
