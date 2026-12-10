# Kieker specific functions

# ensure the script is sourced
if [ "${BASH_SOURCE[0]}" -ef "$0" ]; then
  echo "Hey, you should source this script, not execute it!"
  exit 1
fi

# Skywalking Java Agent version
AGENT_VERSION="9.8.0"
# Skywalking APM version
APM_VERSION="11.1.0"
# Skywalking BanyanDB version, check "compatibleServerApiVersions" in config/bydb.yml in Skywalking apm for version
BANYANDB_VERSION="0.11.1"
# Zenodo record for the Skywalking APM server and agent
ZENODO_RECORD="24497511"

# Gets the skywalking agent and APM server
# Commented code uses archive.apache.org which is too slow for Github actions but should be always available.
# The dlcdn.apache.org is much faster but only available for the latest version.
function getAgent {
  mkdir "${BASE_DIR}/skywalking-agent"
  cd "${BASE_DIR}"
  wget https://zenodo.org/records/${ZENODO_RECORD}/files/apache-skywalking-apm-${APM_VERSION}-bin.zip
  unzip apache-skywalking-apm-${APM_VERSION}-bin.zip
  wget https://zenodo.org/records/${ZENODO_RECORD}/files/apache-skywalking-java-agent-${AGENT_VERSION}.zip
  unzip apache-skywalking-java-agent-${AGENT_VERSION}.zip
  cp "${BASE_DIR}/skywalking-agent/optional-plugins/apm-customize-enhance-plugin-${AGENT_VERSION}.jar" "${BASE_DIR}/skywalking-agent/plugins/"
  cd "${BASE_DIR}"
}

# Start banyandb as storage backend in a docker container and then the Skywalking APM server.
function startSkywalkingServer {
  docker pull apache/skywalking-banyandb:${BANYANDB_VERSION}-slim
  docker run -d -p 17912:17912 -p 17913:17913 --name banyandb \
    apache/skywalking-banyandb:${BANYANDB_VERSION}-slim standalone

  # Wait until banyandb reports healthy
  timeout=120
  elapsed=0
  while ! curl -sf http://localhost:17913/api/healthz > /dev/null; do
    if [ "$elapsed" -ge "$timeout" ]; then
      echo "Timeout: banyandb is not healthy after ${timeout} seconds."
      dumpSkywalkingLogs
      exit 1
    fi
    sleep 2
    elapsed=$((elapsed + 2))
  done
  echo "banyandb healthy after ${elapsed} seconds"

  # The APM zip has no logs directory, oapService.sh would create it but the redirect below needs it first
  mkdir -p "${BASE_DIR}/apache-skywalking-apm-bin/logs"
  cd "${BASE_DIR}/apache-skywalking-apm-bin/bin"
  # Redirect output and close fd 3
  ./oapService.sh > ../logs/oap-stdout.log 2>&1 3>&- < /dev/null &
  SKYWALKING_PID=$!
  cd "${BASE_DIR}"

  # Wait until the OAP server accepts agent connections
  timeout=300
  elapsed=0
  while ! nc -z localhost 11800; do
    if ! kill -0 "$SKYWALKING_PID" 2> /dev/null; then
      echo "Error: The Skywalking server process died after ${elapsed} seconds."
      dumpSkywalkingLogs
      exit 1
    fi
    if [ "$elapsed" -ge "$timeout" ]; then
      echo "Timeout: localhost:11800 is not available after ${timeout} seconds. It seems the Skywalking server did not start correctly."
      dumpSkywalkingLogs
      exit 1
    fi
    sleep 2
    elapsed=$((elapsed + 2))
  done
  echo "Skywalking server started after ${elapsed} seconds"
}

# Prints the last lines of the Skywalking server and banyandb logs, used when the startup fails
function dumpSkywalkingLogs {
  for log in oap.log oap-stdout.log skywalking-oap-server.log; do
    echo "----- ${log} -----"
    tail -n 100 "${BASE_DIR}/apache-skywalking-apm-bin/logs/${log}"
  done
  echo "----- banyandb -----"
  docker logs --tail 100 banyandb
}

# Stops the APM server and then the banyandb container.
# Safe to call multiple times (it is also called by the EXIT trap in measure.sh).
function stopSkywalkingServer {
  if [[ -z "$SKYWALKING_PID" ]]; then
    return
  fi
  kill "$SKYWALKING_PID" 2> /dev/null
  wait "$SKYWALKING_PID" 2> /dev/null
  SKYWALKING_PID=""
  # Empty the logs to avoid interference with next run
  echo "" > "${BASE_DIR}/apache-skywalking-apm-bin/logs/skywalking-oap-server.log"
  docker rm -f banyandb
  sleep 3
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
    startSkywalkingServer
  fi
  export SU_T_JAVA_OPTS="${SKYWALKING_CONFIG[$k]}"
  "${MOOBENCH_BIN}" \
    --output-filename "${RAWFN}-${i}-$RECURSION_DEPTH-${k}.csv" \
    --total-calls "${TOTAL_NUM_OF_CALLS}" \
    --method-time "${METHOD_TIME}" \
    --total-threads "${THREADS}" \
    --recursion-depth "${RECURSION_DEPTH}" \
    ${MORE_PARAMS} &> "${RESULTS_DIR}/output_${i}_${RECURSION_DEPTH}_${k}.txt"
  if [[ "$k" -gt 0 ]]; then
    stopSkywalkingServer
  fi

  sync
  sleep "$SLEEP_TIME"
}
