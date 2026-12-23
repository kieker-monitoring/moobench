#!/bin/bash

#
# OpenTelemetry-PHP benchmark script
#
# Usage: measure.sh

# configure base dir
BASE_DIR=$(cd "$(dirname "$0")"; pwd)

if [ ! -d "${BASE_DIR}" ]; then
	echo "Base directory ${BASE_DIR} does not exist."
	exit 1
fi

MAIN_DIR="${BASE_DIR}/../.."

if [ -f "${MAIN_DIR}/init.sh" ]; then
	source "${MAIN_DIR}/init.sh"
else
	echo "Missing library: ${MAIN_DIR}/init.sh"
	exit 1
fi

if [ -z "$MOOBENCH_CONFIGURATIONS" ]; then
	MOOBENCH_CONFIGURATIONS="0 1 2 3 7"
	echo "Setting default configuration $MOOBENCH_CONFIGURATIONS (without console logging)"
fi
echo "Running configurations: $MOOBENCH_CONFIGURATIONS"

#
# Setup
#

info "----------------------------------"
info "Setup..."
info "----------------------------------"

checkExecutable php "${PHP_BIN}"
checkDirectory results-directory "${RESULTS_DIR}" recreate
installDependencies
checkExecutable java "${JAVA_BIN}"
checkFile R-script "${RSCRIPT_PATH}"

showParameter

# PHP version, loaded modules and the exact OpenTelemetry package versions
{
	"${PHP_BIN}" ${PHP_ARGS} -v
	"${PHP_BIN}" ${PHP_ARGS} -d extension=opentelemetry -d extension=protobuf -d extension=grpc -m
} >"${RESULTS_DIR}/php-info.txt"
cp "${OTEL_PHP_DIR}/composer.lock" "${RESULTS_DIR}/composer.lock"

executeAllLoops
