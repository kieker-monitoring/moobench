#!/bin/bash

#
# OpenTelemetry-CSharp benchmark script
#
# Usage: measure.sh

# configure base dir
BASE_DIR=$(
           cd "$(dirname "$0")"
                                 pwd
)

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
  MOOBENCH_CONFIGURATIONS="0 1 2 3 4"
  echo "Setting default configuration $MOOBENCH_CONFIGURATIONS (without console logging)"
fi
echo "Running configurations: $MOOBENCH_CONFIGURATIONS"

#
# Setup
#

info "----------------------------------"
info "Setup..."
info "----------------------------------"

checkExecutable dotnet "${DOTNET_BIN}"
checkDirectory results-directory "${RESULTS_DIR}" recreate
buildBinaries
checkExecutable java "${JAVA_BIN}"
checkExecutable sut-csharp "${SUT_CSHARP_BIN}"
checkExecutable otel-csharp "${OTEL_CSHARP_BIN}"
checkFile R-script "${RSCRIPT_PATH}"

showParameter

"${DOTNET_BIN}" --info > "${RESULTS_DIR}/dotnet-info.txt"

executeAllLoops

exit 0
