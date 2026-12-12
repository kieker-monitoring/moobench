############################################
# R - script to collect all moobench results
############################################

# these values are here only as documentation. The parameters are set by measure.sh
#rm(list=ls(all=TRUE))
#data_fn="data/"
#folder_fn="results-benchmark-binary"
#results_fn=paste(data_fn,folder_fn,"/raw",sep="")
#outtxt_fn=paste(data_fn,folder_fn,"/results-text.txt",sep="")
#results_fn="raw"
#out_yam_fn="results.yaml"

#########
# These are configuration parameters which are automatically prepended to this file by the measure.sh script.
# Therefore, they must not be set here. The following lines only serve as documentation.
#configs.loop=10
#configs.recursion=c(10)
#configs.labels=c("No Probe","Inactive Probe","Collecting Data","Writing Data (ASCII)", "Writing Data (Bin)")
#configs.framework_name="kieker-java"
#results.count=2000000
#results.skip=1000000
#configs.drop_outliers=FALSE        (optional; set from DROP_OUTLIERS, defaults to FALSE if absent)
#configs.time_unit=1000            (optional; set from TIME_UNIT, defaults to 1000 if absent)
#configs.report_method_time=FALSE  (optional; set from REPORT_METHOD_TIME, defaults to FALSE if absent)
#configs.threads=1                 (optional; set from THREADS, defaults to 1 if absent)
#configs.mode="DEPTH"              (optional; set from SCALING_MODE, defaults to "NONE" if absent)

#bars.minval=500
#bars.maxval=600

##########
# Process configuration

# divisor 1 = nano, 1000 = micro, 1000000 = milli seconds
# Controlled by configs.time_unit (shell variable TIME_UNIT); 1000 if not set.
timeUnit <- if (exists("configs.time_unit")) configs.time_unit else 1000

timeUnitName <- switch(
  as.character(timeUnit),
  "1" = "nanoseconds",
  "1000" = "microseconds",
  "1000000" = "milliseconds",
  stop(
    "Unsupported timeUnit (configs.time_unit / TIME_UNIT): use 1, 1000 or 1000000"
  )
)

# if TRUE, report the run time per method call (recursion chain time / recursion depth);
# if FALSE, report the run time per recursion chain (i.e., per measured top-level call).
# Controlled by configs.report_method_time (shell variable REPORT_METHOD_TIME); FALSE if not set.
report_method_time <- exists("configs.report_method_time") &&
  isTRUE(configs.report_method_time)

# if TRUE, drop the smallest and largest 0.5% of measurement values of each run.
# Controlled by configs.drop_outliers (shell variable DROP_OUTLIERS); FALSE if not set.
drop_outliers <- exists("configs.drop_outliers") &&
  isTRUE(configs.drop_outliers)
outlierFraction <- 0.005

# number of Kieker writer configurations
numberOfWriters <- length(configs.labels)
recursion_depth <- configs.recursion

# number of measurement values after warm-up, but before optional outlier removal
numberOfMeasurementValuesPerRun <- results.count - results.skip

# number of values dropped at each end of each run
numberOfOutliersPerSide <- if (drop_outliers) {
  floor(numberOfMeasurementValuesPerRun * outlierFraction)
} else {
  0
}

# number of values actually used for interpretation
numberOfValuesPerRun <- numberOfMeasurementValuesPerRun -
  2 * numberOfOutliersPerSide
numberOfValues <- configs.loop * numberOfValuesPerRun

threads <- if (exists("configs.threads")) configs.threads else 1
mode <- if (exists("configs.mode") && configs.mode != "") {
  configs.mode
} else {
  "NONE"
}

# one row per run, written to runs.csv at the end
runRows <- list()

numbers <- c(1:(numberOfValues))
resultDimensionNames <- list(configs.labels, numbers)

# result values
resultsBIG <- array(
  dim = c(numberOfWriters, numberOfValues),
  dimnames = resultDimensionNames
)

##########
# Create result

## "[ recursion , config , loop ]"

numOfRowsToRead <- numberOfMeasurementValuesPerRun

for (writer_idx in configs.indices) {
  recordsPerSecond <- c()
  rpsLastDuration <- 0
  rpsCount <- 0
  array_idx <- writer_idx + 1

  # loop
  for (loop_counter in (1:configs.loop)) {
    results_fn_filepath <- paste(
      results_fn,
      "-",
      loop_counter,
      "-",
      recursion_depth,
      "-",
      writer_idx,
      ".csv",
      sep = ""
    )
    message(results_fn_filepath)
    # columns: thread; duration (ns); used heap (bytes); GCs during this call
    full <- read.csv2(
      results_fn_filepath,
      quote = "",
      colClasses = c("numeric", "numeric", "numeric", "numeric"),
      comment.char = "",
      col.names = c("thread_id", "duration_nsec", "heap_bytes", "gc_diff"),
      header = FALSE
    )

    # same values as before: the rows after the warm-up of the file
    values <- full$duration_nsec[
      (results.skip + 1):(results.skip + numOfRowsToRead)
    ]

    ##########
    # per-run metrics for runs.csv (warm-up is skipped per thread)
    callIndex <- ave(full$thread_id, full$thread_id, FUN = seq_along)
    warmup <- callIndex <= results.skip
    meas <- full[!warmup, ]
    d <- meas$duration_nsec
    side <- floor(length(d) * outlierFraction)
    if (drop_outliers && side > 0) {
      d <- sort(d)
      d <- d[(side + 1):(length(d) - side)]
    }
    q <- quantile(d, probs = c(0.25, 0.5, 0.75, 0.9, 0.95, 0.99), names = FALSE)
    w <- full$duration_nsec[warmup]
    warmup_mean <- if (length(w) > 0) mean(w) else NA
    runRows[[length(runRows) + 1]] <- data.frame(
      framework = configs.framework_name,
      mode = mode,
      depth = recursion_depth,
      threads = threads,
      config = writer_idx,
      label = configs.labels[array_idx],
      loop = loop_counter,
      total_calls = results.count,
      warmup_calls = results.skip,
      file = basename(results_fn_filepath),
      count = length(d),
      mean_ns = mean(d),
      sd_ns = sd(d),
      cv = sd(d) / mean(d),
      min_ns = min(d),
      max_ns = max(d),
      median_ns = q[2],
      p25_ns = q[1],
      p75_ns = q[3],
      iqr_ns = q[3] - q[1],
      p90_ns = q[4],
      p95_ns = q[5],
      p99_ns = q[6],
      ci95_ns = qnorm(0.975) * sd(d) / sqrt(length(d)),
      sum_ns = sum(d),
      warmup_mean_ns = warmup_mean,
      warmup_median_ns = if (length(w) > 0) median(w) else NA,
      warmup_ratio = warmup_mean / mean(d),
      heap_min_mb = min(meas$heap_bytes) / 1e6,
      heap_max_mb = max(meas$heap_bytes) / 1e6,
      heap_mean_mb = mean(meas$heap_bytes) / 1e6,
      gc_count = sum(meas$gc_diff),
      gc_count_total = sum(full$gc_diff)
    )

    # Remove smallest and largest 0.5% independently for each run.
    if (drop_outliers && numberOfOutliersPerSide > 0) {
      values <- sort(values)
      values <- values[
        (numberOfOutliersPerSide + 1):(length(values) - numberOfOutliersPerSide)
      ]
    }

    trx_idx <- (((loop_counter - 1) * numberOfValuesPerRun + 1):(loop_counter *
      numberOfValuesPerRun))

    resultsBIG[array_idx, trx_idx] <- values
  }
}

qnorm_value <- qnorm(0.975)

# print results
printDimensionNames <- list(
  c("mean", "sd", "ci95%", "md25%", "md50%", "md75%", "max", "min"),
  c(1:numberOfWriters)
)
# row number == number of computed result values, e.g., mean, min, max
printvalues <- matrix(
  nrow = 8,
  ncol = numberOfWriters,
  dimnames = printDimensionNames
)

for (writer_idx in configs.indices) {
  idx_mult <- c(1:numberOfValues)

  array_idx <- writer_idx + 1

  valuesBIG <- resultsBIG[array_idx, idx_mult] / timeUnit
  if (report_method_time) {
    valuesBIG <- valuesBIG / recursion_depth
  }

  printvalues["mean", array_idx] <- mean(valuesBIG)
  printvalues["sd", array_idx] <- sd(valuesBIG)
  printvalues["ci95%", array_idx] <- qnorm_value *
    sd(valuesBIG) /
    sqrt(length(valuesBIG))
  printvalues[c("md25%", "md50%", "md75%"), array_idx] <- quantile(
    valuesBIG,
    probs = c(0.25, 0.5, 0.75)
  )
  printvalues["max", array_idx] <- max(valuesBIG)
  printvalues["min", array_idx] <- min(valuesBIG)
}

resultstext <- formatC(printvalues, format = "f", digits = 4, width = 8)

print(resultstext)


currentTime <- as.numeric(Sys.time())

mktext <- function(value) {
  if (is.na(value)) {
    return(".NAN")
  } else {
    return(format(value, scientific = TRUE))
  }
}

formatCount <- function(value) {
  format(value, scientific = FALSE, trim = TRUE, big.mark = ",")
}


##########
# Print benchmark settings and number of values

warmupFraction <- results.skip / results.count

# The following counts are per writer configuration, across all runs.

# Recursion chains
overallRecursionChains <- configs.loop * results.count
warmupRecursionChains <- configs.loop * results.skip
measurementRecursionChains <- overallRecursionChains - warmupRecursionChains

outlierRecursionChains <- configs.loop *
  2 *
  numberOfOutliersPerSide

interpretationRecursionChains <- measurementRecursionChains -
  outlierRecursionChains

# Method calls
overallMethodCalls <- overallRecursionChains * recursion_depth
warmupMethodCalls <- warmupRecursionChains * recursion_depth
measurementMethodCalls <- measurementRecursionChains * recursion_depth
outlierMethodCalls <- outlierRecursionChains * recursion_depth
interpretationMethodCalls <- interpretationRecursionChains * recursion_depth


if (report_method_time) {
  write(
    sprintf(
      "run time per method call (not recursion chain!) in %s",
      timeUnitName
    ),
    stdout()
  )
} else {
  write(
    sprintf(
      "run time per recursion chain (not method call!) in %s",
      timeUnitName
    ),
    stdout()
  )
}

write("", stdout())

write("settings:", stdout())
write(
  sprintf(
    "  framework: %s",
    configs.framework_name
  ),
  stdout()
)
write(
  sprintf(
    "  runs: %d",
    configs.loop
  ),
  stdout()
)
write(
  sprintf(
    "  recursion depth: %d",
    recursion_depth
  ),
  stdout()
)
write(
  sprintf(
    "  recursion chains per run: %s",
    formatCount(results.count)
  ),
  stdout()
)
write(
  sprintf(
    "  dropped warm-up chains per run: %s (%.1f%%)",
    formatCount(results.skip),
    warmupFraction * 100
  ),
  stdout()
)

if (drop_outliers) {
  write(
    sprintf(
      "  drop outliers: TRUE --> outliers dropped per run (%.1f%% smallest + %.1f%% largest, i.e., %s of %s chains)",
      outlierFraction * 100,
      outlierFraction * 100,
      formatCount(2 * numberOfOutliersPerSide),
      formatCount(numberOfMeasurementValuesPerRun)
    ),
    stdout()
  )
} else {
  write("  drop outliers: FALSE", stdout())
}

write("", stdout())

write(
  'Statistics in terms of "recursion chains" -- recursion chains per configuration across all runs:',
  stdout()
)
write(
  sprintf(
    "  overall recursion chains: %s (recursion chains per run * runs)",
    formatCount(overallRecursionChains)
  ),
  stdout()
)
write(
  sprintf(
    "  dropped warm-up recursion chains: %s (%.1f%%)",
    formatCount(warmupRecursionChains),
    warmupFraction * 100
  ),
  stdout()
)
write(
  sprintf(
    "  remaining measurement recursion chains: %s",
    formatCount(measurementRecursionChains)
  ),
  stdout()
)

if (drop_outliers) {
  write(
    sprintf(
      "  dropped from measurement recursion chains as outliers (%.1f%% smallest + %.1f%% largest): %s",
      outlierFraction * 100,
      outlierFraction * 100,
      formatCount(outlierRecursionChains)
    ),
    stdout()
  )
}

write(
  sprintf(
    "  recursion chains finally used for interpretation: %s",
    formatCount(interpretationRecursionChains)
  ),
  stdout()
)

write("", stdout())

write(
  'Statistics in terms of "method calls" -- method calls per configuration across all runs:',
  stdout()
)
write(
  sprintf(
    "  overall method calls: %s (recursion depth * recursion chains per run * runs)",
    formatCount(overallMethodCalls)
  ),
  stdout()
)
write(
  sprintf(
    "  dropped warm-up method calls: %s (%.1f%%)",
    formatCount(warmupMethodCalls),
    warmupFraction * 100
  ),
  stdout()
)
write(
  sprintf(
    "  remaining measurement method calls: %s",
    formatCount(measurementMethodCalls)
  ),
  stdout()
)

if (drop_outliers) {
  write(
    sprintf(
      "  dropped from measurement method calls as outliers (%.1f%% smallest + %.1f%% largest): %s",
      outlierFraction * 100,
      outlierFraction * 100,
      formatCount(outlierMethodCalls)
    ),
    stdout()
  )
}

write(
  sprintf(
    "  method calls used for interpretation: %s",
    formatCount(interpretationMethodCalls)
  ),
  stdout()
)


##########
# Write YAML results

write(
  paste("kind:", configs.framework_name),
  file = out_yaml_fn,
  append = FALSE
)
write("experiments:", file = out_yaml_fn, append = TRUE)
write(paste("- timestamp:", currentTime), file = out_yaml_fn, append = TRUE)
write("  measurements:", file = out_yaml_fn, append = TRUE)

for (writer_idx in configs.indices) {
  array_idx <- writer_idx + 1
  write(
    paste(
      "    ",
      configs.labels[array_idx],
      ": [",
      mktext(printvalues["mean", array_idx]),
      ",",
      mktext(printvalues["sd", array_idx]),
      ",",
      mktext(printvalues["ci95%", array_idx]),
      ",",
      mktext(printvalues["md25%", array_idx]),
      ",",
      mktext(printvalues["md50%", array_idx]),
      ",",
      mktext(printvalues["md75%", array_idx]),
      ",",
      mktext(printvalues["max", array_idx]),
      ",",
      mktext(printvalues["min", array_idx]),
      "]"
    ),
    file = out_yaml_fn,
    append = TRUE
  )
}

##########
# Energy results (only if the benchmark ran with ENERGY=true)

energy_fn <- paste(results_fn, "-energy.csv", sep = "")
energy <- NULL

if (file.exists(energy_fn) && file.size(energy_fn) > 0) {
  # lines: <result file>;<start µJ>;<end µJ>;<time ms>, header repeated per run
  raw <- read.table(
    energy_fn,
    sep = ";",
    fill = TRUE,
    quote = "",
    comment.char = "",
    colClasses = "character",
    col.names = paste0("V", 1:6)
  )
  raw <- raw[raw$V1 != "iteration" & raw$V1 != "", ]

  energy <- data.frame(
    file = basename(raw$V1),
    config = as.integer(sub("^.*-([0-9]+)\\.csv$", "\\1", raw$V1)),
    delta_uj = as.numeric(raw$V3) - as.numeric(raw$V2),
    time_s = as.numeric(raw$V4) / 1000
  )

  # RAPL counter wraps around to 0 at max_energy_range_uj
  rapl_max <- tryCatch(
    as.numeric(readLines(
      "/sys/class/powercap/intel-rapl:0/max_energy_range_uj",
      warn = FALSE
    )),
    error = function(e) 0,
    warning = function(w) 0
  )
  energy$wrapped <- energy$delta_uj < 0
  if (any(energy$wrapped) && rapl_max > 0) {
    energy$delta_uj[energy$wrapped] <- energy$delta_uj[energy$wrapped] +
      rapl_max
  }
  energy$energy_j <- energy$delta_uj / 1e6
  energy$power_w <- energy$energy_j / energy$time_s

  # energy per recursion chain or per method call, matching the time statistics
  calls <- results.count *
    threads *
    (if (report_method_time) recursion_depth else 1)

  baseline <- energy[energy$config == 0, ]

  energyNames <- list(
    c(
      "mean J",
      "sd J",
      "ci95% J",
      "mean W",
      "nJ/call",
      "energy +%",
      "power +%",
      "p-value"
    ),
    configs.labels
  )
  energyvalues <- matrix(
    nrow = 8,
    ncol = numberOfWriters,
    dimnames = energyNames
  )

  for (writer_idx in configs.indices) {
    array_idx <- writer_idx + 1
    e <- energy[energy$config == writer_idx, ]
    if (nrow(e) == 0) {
      next
    }

    energyvalues["mean J", array_idx] <- mean(e$energy_j)
    energyvalues["sd J", array_idx] <- sd(e$energy_j)
    energyvalues["ci95% J", array_idx] <- qnorm_value *
      sd(e$energy_j) /
      sqrt(nrow(e))
    energyvalues["mean W", array_idx] <- mean(e$power_w)
    energyvalues["nJ/call", array_idx] <- mean(e$delta_uj) * 1000 / calls

    if (nrow(baseline) > 0 && writer_idx != 0) {
      energyvalues["energy +%", array_idx] <- 100 *
        (mean(e$energy_j) / mean(baseline$energy_j) - 1)
      energyvalues["power +%", array_idx] <- 100 *
        (mean(e$power_w) / mean(baseline$power_w) - 1)
      if (nrow(e) > 1 && nrow(baseline) > 1) {
        energyvalues["p-value", array_idx] <- t.test(
          e$energy_j,
          baseline$energy_j
        )$p.value
      }
    }
  }

  # only show the configurations that were run
  energyvalues <- energyvalues[, configs.indices + 1, drop = FALSE]

  write("", stdout())
  write(
    sprintf(
      "energy per run (CPU package via RAPL, whole system, including warm-up); per call = %s",
      if (report_method_time) "method call" else "recursion chain"
    ),
    stdout()
  )
  print(
    formatC(energyvalues, format = "f", digits = 4, width = 8),
    quote = FALSE
  )
}

##########
# Write runs.csv: one row per run with all per-run metrics (input for analysis scripts)

runs <- do.call(rbind, runRows)
runs$timestamp <- currentTime

if (!is.null(energy)) {
  e <- energy[, c("file", "delta_uj", "time_s", "power_w", "wrapped")]
  runs <- merge(runs, e, by = "file", all.x = TRUE, sort = FALSE)
  runs$energy_uj <- runs$delta_uj
  runs$run_time_ms <- runs$time_s * 1000
  runs$energy_per_chain_nj <- runs$energy_uj * 1000 / (results.count * threads)
  runs$energy_per_call_nj <- runs$energy_per_chain_nj / recursion_depth
  runs$delta_uj <- NULL
  runs$time_s <- NULL
} else {
  runs$energy_uj <- NA
  runs$run_time_ms <- NA
  runs$power_w <- NA
  runs$energy_per_chain_nj <- NA
  runs$energy_per_call_nj <- NA
  runs$wrapped <- NA
}

runs <- runs[
  order(runs$config, runs$loop),
  c(
    "framework",
    "mode",
    "depth",
    "threads",
    "config",
    "label",
    "loop",
    "total_calls",
    "warmup_calls",
    "timestamp",
    "count",
    "mean_ns",
    "sd_ns",
    "cv",
    "min_ns",
    "max_ns",
    "median_ns",
    "p25_ns",
    "p75_ns",
    "iqr_ns",
    "p90_ns",
    "p95_ns",
    "p99_ns",
    "ci95_ns",
    "sum_ns",
    "warmup_mean_ns",
    "warmup_median_ns",
    "warmup_ratio",
    "heap_min_mb",
    "heap_max_mb",
    "heap_mean_mb",
    "gc_count",
    "gc_count_total",
    "energy_uj",
    "run_time_ms",
    "power_w",
    "energy_per_chain_nj",
    "energy_per_call_nj",
    "wrapped"
  )
]

write.table(
  runs,
  file = file.path(dirname(out_yaml_fn), "runs.csv"),
  sep = ";",
  quote = FALSE,
  row.names = FALSE
)

# end
