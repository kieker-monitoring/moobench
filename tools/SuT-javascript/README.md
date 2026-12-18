# Standalone JavaScript workload

Run these commands from the MooBench repository root with Node.js
(tested with v26.3.1). The workload and tests use only built-in modules.

```sh
node --test tools/SuT-javascript/benchmark.test.js
out=$(mktemp)
node tools/SuT-javascript/benchmark.js --total-calls 10 --recursion-depth 10 --method-time 500000 --output-filename "$out"
cat "$out"
```

Expect 10 rows without a header. Each row, for example `0;501420`, contains
the single thread's ID and elapsed nanoseconds for one complete chain.
In this example each duration should be at least 500,000 ns.
The required output path is overwritten. Diagnostics go to stderr.

| Option | Default from `init.sh` | Meaning |
| --- | ---: | --- |
| `--total-calls` | 2000000 | Number of chains, at least 1 |
| `--recursion-depth` | 10 | Calls per chain including the leaf, 1 to 1000 |
| `--method-time` | 0 | Minimum busy wait at the leaf in nanoseconds |

The runner uses these defaults directly. All three options take integers.
As in Java's `MonitoredClassSimple`, the deepest call waits once and returns
the final timestamp. `benchmarking_thread_nano.js` uses `process.hrtime.bigint()`
around each chain. It buffers eight bytes per duration and keeps the final
return value. `benchmark.js` writes the rows after measurement.

This runs the uninstrumented workload directly, without the shared controller
or statistical analysis. The output omits JVM heap and GC counters.
