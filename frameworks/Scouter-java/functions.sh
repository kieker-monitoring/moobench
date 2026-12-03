# Kieker specific functions

SCOUTER_VERSION=2.20.0
ZENODO_RECORD=24497511

# ensure the script is sourced
if [ "${BASH_SOURCE[0]}" -ef "$0" ]; then
  echo "Hey, you should source this script, not execute it!"
  exit 1
fi

function getAgent() {
  if [ ! -d "${BASE_DIR}/scouter" ]; then
    mkdir "${BASE_DIR}/scouter"
    cd "${BASE_DIR}"
    wget https://zenodo.org/records/${ZENODO_RECORD}/files/scouter-all-${SCOUTER_VERSION}.zip
    unzip scouter-all-${SCOUTER_VERSION}.zip
    sed -i 's@java@java --add-opens java.base/java.lang=ALL-UNNAMED --add-exports java.base/sun.net=ALL-UNNAMED @g' "${BASE_DIR}/scouter/server/startup.sh"
    cd "${BASE_DIR}"
  fi
}

function startScouterServer() {
  cd "${BASE_DIR}/scouter/server"
  ./startup.sh
  cd "${BASE_DIR}"
}

function stopScouterServer() {
  cd "${BASE_DIR}/scouter/server"
  ./stop.sh
  sleep 2
  rm -rf database/*
  cd "${BASE_DIR}"
}

function executeBenchmark {
  for index in $MOOBENCH_CONFIGURATIONS; do
    runExperiment $index
  done
}

function runExperiment {
    # No instrumentation
  k=$1
    info " # ${i}.$RECURSION_DEPTH.${k} ${TITLE[$k]}"
    if [[ "$k" -gt 0 ]]; then
     startScouterServer
  fi
    export SU_T_JAVA_OPTS="${SCOUTER_CONFIG[$k]}"
    "${MOOBENCH_BIN}" \
    --output-filename "${RAWFN}-${i}-$RECURSION_DEPTH-${k}.csv" \
        --total-calls "${TOTAL_NUM_OF_CALLS}" \
        --method-time "${METHOD_TIME}" \
        --total-threads "${THREADS}" \
        --recursion-depth "${RECURSION_DEPTH}" \
        $(energyParams) \
        ${MORE_PARAMS} &> "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
    if [[ "$k" -gt 0 ]]; then
     stopScouterServer
  fi
}
