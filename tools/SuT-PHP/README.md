# MooBench System under Test for PHP

Port of the MooBench SuT (`tools/SuT-java`) to PHP (8.1 or newer, CLI).

```
php -d opcache.enable_cli=1 -d opcache.jit=tracing -d opcache.jit_buffer_size=128M \
    benchmark.php --output-filename raw.csv --total-calls 2000000 --method-time 0 --recursion-depth 10
```

The flags and the result format (`thread;duration_ns;heap;gc`) are the same as for the Java SuT; `heap` is `memory_get_usage()` after the call and `gc` the number of garbage collector runs during the call. Since the PHP CLI has no threads, only `--total-threads 1` is supported.
