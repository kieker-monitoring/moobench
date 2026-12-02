#!/bin/bash

#
# This scripts benchmarks all defined monitoring frameworks, currently:
# InspectIT, Kieker and OpenTelemetry"
#
# Usage: measureAll.sh [prefix]
# With a prefix (e.g. OpenTelemetry), all framework folders whose name starts
# with the prefix and that contain a measure.sh are benchmarked instead.
#

PREFIX="$1"

if [ -z "$PREFIX" ] && [ -z "$JAVA_HOME" ]; then
  echo "Pinpoint dependencies need JAVA_HOME to be set; please set it before starting all benchmarks"
  exit 1
fi

# configure base dir
BASE_DIR=$(
           cd "$(dirname "$0")"
                                 pwd
)
if [ -f "${BASE_DIR}/../common-functions.sh" ]; then
  . "${BASE_DIR}/../common-functions.sh"
else
  echo "Missing configuration: ${BASE_DIR}/../common-functions.sh"
  exit 1
fi

cd "${BASE_DIR}"

if [ -n "$PREFIX" ]; then
  FRAMEWORKS=$(for dir in "${PREFIX}"*/; do [ -f "${dir}measure.sh" ] && basename "${dir}"; done)
  if [ -z "$FRAMEWORKS" ]; then
    echo "No framework folder starting with ${PREFIX} found"
    exit 1
  fi
else
  FRAMEWORKS="inspectIT-java OpenTelemetry-java Kieker-java Scouter-java elasticapm-java pinpoint-java Skywalking-java"
fi

start=$(pwd)
for framework in $FRAMEWORKS; do
  echo "Running $framework"
  cd "${framework}"
  ./measure.sh &> "${start}/log_${framework}.txt"
  cd "${start}"
done

# end
