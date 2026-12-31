#!/bin/bash

function runAll {
  MODE=$1
  start=$(pwd)
  for framework in inspectIT-java OpenTelemetry-java Kieker-java Scouter-java elasticapm-java pinpoint-java Skywalking-java; do
    echo "Running $MODE scaling $framework"
    if [ "$MODE" = "DEPTH" ]; then
      runDepthScaling "$framework"
    elif [ "$MODE" = "GRID" ]; then
      runGridScaling "$framework"
    else
      runThreadScaling "$framework"
    fi
  done
}

function runThreadScaling {
  framework=$1
  cd "${framework}"

  RESULTS_DIR="parallel-results-${framework}"
  checkDirectory RESULTS_DIR "${RESULTS_DIR}" create

  BASE_CALLS=${TOTAL_NUM_OF_CALLS:-2000000}
  for threads in ${SCALING_THREADS:-1 2 3 4}; do
    export THREADS=$threads
    export TOTAL_NUM_OF_CALLS=$BASE_CALLS
    if [ -n "$MAX_OVERALL_CALLS" ]; then
      REDUCED_CALLS=$(( $MAX_OVERALL_CALLS/$RECURSION_DEPTH ))
      if (( ${TOTAL_NUM_OF_CALLS:-0} > ${REDUCED_CALLS:-0} )); then
        echo "Reducing calls to $REDUCED_CALLS"
        export TOTAL_NUM_OF_CALLS=$REDUCED_CALLS
      fi
    fi
    
    echo "Running $threads"
    ./measure.sh &> ${RESULTS_DIR}/parallel_$threads.txt
    if [ ! -f results-$framework/results.zip ]; then
      echo "File results-$framework/results.zip missing; aborting"
      exit 1
    fi
    zip -jqr ${RESULTS_DIR}/output-$threads.zip results-$framework/output_* results-$framework/receiver-*.log
    rm results-$framework/output_*

    mv results-$framework/results.zip ${RESULTS_DIR}/results-$threads.zip
  done

  cd "${start}"
}

function runDepthScaling {
  framework=$1
  cd "${framework}"

  RESULTS_DIR="exp-results-${framework}"
  checkDirectory RESULTS_DIR "${RESULTS_DIR}" create

  for depth in ${SCALING_DEPTHS:-2 4 8 16 32 64 128}; do
    export RECURSION_DEPTH=$depth
    if [ ! -z "$MAX_OVERALL_CALLS" ]; then
      REDUCED_CALLS=$(( $MAX_OVERALL_CALLS/$RECURSION_DEPTH ))
      if (( ${TOTAL_NUM_OF_CALLS:-0} > ${REDUCED_CALLS:-0} )); then
        echo "Reducing calls to $REDUCED_CALLS"
        export TOTAL_NUM_OF_CALLS=$REDUCED_CALLS
      fi
    fi
    echo "Running $depth"
    ./measure.sh &> ${RESULTS_DIR}/depth_$depth.txt
    if [ ! -f results-$framework/results.zip ]; then
      echo "File results-$framework/results.zip missing; aborting"
      exit 1
    fi

    zip -jqr ${RESULTS_DIR}/output-$RECURSION_DEPTH.zip results-$framework/output_* results-$framework/receiver-*.log
    rm results-$framework/output_*

    mv results-$framework/results.zip ${RESULTS_DIR}/results-$RECURSION_DEPTH.zip
  done

  cd "${start}"
}

function runGridScaling {
  framework=$1
  cd "${framework}"

  RESULTS_DIR="grid-results-${framework}"
  checkDirectory RESULTS_DIR "${RESULTS_DIR}" create

  for threads in ${SCALING_THREADS:-1 2 3 4}; do
    for depth in ${SCALING_DEPTHS:-2 4 8 16 32 64 128}; do
      export THREADS=$threads
      export RECURSION_DEPTH=$depth
      echo "Running threads $threads, depth $depth"
      ./measure.sh &> ${RESULTS_DIR}/grid_${threads}_${depth}.txt
      if [ ! -f results-$framework/results.zip ]; then
        echo "File results-$framework/results.zip missing; aborting"
        exit 1
      fi

      zip -jqr ${RESULTS_DIR}/output-${threads}-${depth}.zip results-$framework/output_* results-$framework/receiver-*.log
      rm results-$framework/output_*

      mv results-$framework/results.zip ${RESULTS_DIR}/results-${threads}-${depth}.zip
      [ -f results-$framework/runs.csv ] && mv results-$framework/runs.csv ${RESULTS_DIR}/runs-${threads}-${depth}.csv
    done
  done

  cd "${start}"
}

if [ -z "$JAVA_HOME" ]; then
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

if [[ -z "$1" ]]; then
  echo "Usage: $0 <ALL|foldername> <DEPTH|THREADS|GRID>"
  exit 1
fi

MODE=${2:-DEPTH}

echo "Running mode $MODE"

if [[ -n "$RECURSION_DEPTH" && "$MODE" == "DEPTH" ]]; then
  echo "Warning: \$RECURSION_DEPTH is set to $RECURSION_DEPTH"
fi

case "$1" in
ALL)
  runAll $MODE
  ;;
*)
  benchmark=$1
  start=$(pwd)
  if [ "$MODE" = "DEPTH" ]; then
    runDepthScaling "$benchmark"
  elif [ "$MODE" = "GRID" ]; then
    runGridScaling "$benchmark"
  else
    runThreadScaling "$benchmark"
  fi
  ;;
esac
