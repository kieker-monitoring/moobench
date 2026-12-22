# OpenTelemetry-c specific functions

# ensure the script is sourced
if [ "${BASH_SOURCE[0]}" -ef "$0" ]; then
	echo "Hey, you should source this script, not execute it!"
	exit 1
fi

# Builds the OpenTelemetry C++ SDK (trace SDK, Zipkin, OTLP/HTTP, OTLP/gRPC and
# console exporters) into ${OTEL_CPP_INSTALL_DIR}, unless it is already there
function getOpenTelemetryCpp {
	if [ -f "${OTEL_CPP_INSTALL_DIR}/lib/libopentelemetry_exporter_otlp_grpc.so" ]; then
		info "OpenTelemetry C++ ${OTEL_CPP_VERSION} already built"
		return
	fi
	info "Building OpenTelemetry C++ ${OTEL_CPP_VERSION} (once)"
	checkExecutable cmake "${CMAKE_BIN}"
	local log="${RESULTS_DIR}/build-opentelemetry-cpp.txt"
	rm -rf "${OTEL_CPP_DIR}"
	{
		git clone --depth 1 --branch "v${OTEL_CPP_VERSION}" "${OTEL_CPP_REPO_URL}" "${OTEL_CPP_DIR}/src" \
			&& git -C "${OTEL_CPP_DIR}/src" submodule update --init --depth 1 third_party/opentelemetry-proto \
			&& "${CMAKE_BIN}" -S "${OTEL_CPP_DIR}/src" -B "${OTEL_CPP_DIR}/build" \
				-DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON \
				-DCMAKE_INSTALL_PREFIX="${OTEL_CPP_INSTALL_DIR}" \
				-DCMAKE_INSTALL_RPATH="${OTEL_CPP_INSTALL_DIR}/lib" \
				-DCMAKE_INSTALL_LIBDIR=lib \
				-DBUILD_TESTING=OFF -DWITH_BENCHMARK=OFF -DWITH_EXAMPLES=OFF -DWITH_FUNC_TESTS=OFF \
				-DWITH_ZIPKIN=ON -DWITH_OTLP_HTTP=ON -DWITH_OTLP_GRPC=ON \
			&& "${CMAKE_BIN}" --build "${OTEL_CPP_DIR}/build" -j "$(nproc)" \
			&& "${CMAKE_BIN}" --install "${OTEL_CPP_DIR}/build"
	} &>"${log}" || {
		tail -30 "${log}"
		rm -rf "${OTEL_CPP_DIR}"
		error "Building OpenTelemetry C++ failed (dependencies: cmake g++ libcurl4-openssl-dev nlohmann-json3-dev libprotobuf-dev protobuf-compiler libgrpc++-dev protobuf-compiler-grpc)"
		exit 1
	}
	rm -rf "${OTEL_CPP_DIR}/src" "${OTEL_CPP_DIR}/build"
}

function buildBinaries {
	checkExecutable gcc "${CC_BIN}"
	checkExecutable g++ "${CXX_BIN}"
	checkFile sut-c "${SUT_C_DIR}/benchmark.c"
	checkFile otel-c-hooks "${OTEL_C_HOOKS}"
	local glibCflags glibLibs
	glibCflags=$(pkg-config --cflags glib-2.0) && glibLibs=$(pkg-config --libs glib-2.0) \
		|| { error "glib-2.0 not found (libglib2.0-dev)"; exit 1; }
	local otelLib="${OTEL_CPP_INSTALL_DIR}/lib"
	# all SDK libraries are linked directly (not only the used exporters), so the
	# binary's rpath also finds their transitive dependencies (e.g.
	# libopentelemetry_http_client_curl.so) if the libraries lack an own RUNPATH
	local otelLibs
	otelLibs=$(ls "${otelLib}"/libopentelemetry_*.so | sed 's|.*/lib\(.*\)\.so$|-l\1|')
	mkdir -p "${BUILD_DIR}"
	{
		"${CC_BIN}" -c "${SUT_C_DIR}/benchmark.c" ${glibCflags} -o "${BUILD_DIR}/benchmark.o" \
			&& "${CC_BIN}" -c "${SUT_C_DIR}/monitored_application.c" -o "${BUILD_DIR}/monitored_application.o" \
			&& "${CC_BIN}" -finstrument-functions -c "${SUT_C_DIR}/monitored_application.c" -o "${BUILD_DIR}/monitored_application-instr.o" \
			&& "${CXX_BIN}" -std=c++17 -O2 -c "${OTEL_C_HOOKS}" -I"${OTEL_CPP_INSTALL_DIR}/include" -o "${BUILD_DIR}/hooks.o" \
			&& "${CC_BIN}" "${BUILD_DIR}/benchmark.o" "${BUILD_DIR}/monitored_application.o" -o "${SUT_C_BIN}" ${glibLibs} \
			&& "${CXX_BIN}" "${BUILD_DIR}/benchmark.o" "${BUILD_DIR}/monitored_application-instr.o" "${BUILD_DIR}/hooks.o" \
				-o "${OTEL_C_BIN}" -rdynamic -L"${otelLib}" -Wl,-rpath,"${otelLib}" \
				-Wl,--no-as-needed ${otelLibs} -Wl,--as-needed ${glibLibs}
	} &>"${RESULTS_DIR}/build-sut.txt" || {
		cat "${RESULTS_DIR}/build-sut.txt"
		error "Building SuT-c failed"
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
	# SuT-c reads its parameters from an ini file; it has no threads support
	cat >"${CONFIG_INI}" <<INI
[Benchmark]
total_calls = ${TOTAL_NUM_OF_CALLS}
recursion_depth = ${RECURSION_DEPTH}
method_time = ${METHOD_TIME}
output_filename = ${RAWFN}-${i}-${RECURSION_DEPTH}-${k}.csv
$(energyIniEntry)
INI
	$(perfPrefix ${k}) "${binary}" "${CONFIG_INI}" &>"${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
}

function runInstrumented {
	OTEL_SERVICE_NAME=moobench-c runSuT $1 "${OTEL_C_BIN}"
}

function runNoInstrumentation {
	runSuT $1 "${SUT_C_BIN}"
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
	OTEL_TRACES_EXPORTER=otlp OTEL_EXPORTER_OTLP_ENDPOINT="http://localhost:4318" \
		runInstrumented $1
	stopBackgroundProcess
}

function runOpenTelemetryReceiver {
	startOtlpReceiver $1
	OTEL_TRACES_EXPORTER=otlp OTEL_EXPORTER_OTLP_PROTOCOL=grpc OTEL_EXPORTER_OTLP_ENDPOINT="http://localhost:4317" \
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
