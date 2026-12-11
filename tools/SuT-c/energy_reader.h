#ifndef ENERGY_READER_H
#define ENERGY_READER_H

// Reads the energy consumption, by default using RAPL 
// MOOBENCH_RAPL_FILE overrides the counter file (e.g. for tests).

#include <glib.h>
#include <stdio.h>
#include <stdlib.h>

static gint64 energy_read(void) {
    const char *file = getenv("MOOBENCH_RAPL_FILE");
    if (file == NULL || *file == '\0') {
        file = "/sys/class/powercap/intel-rapl:0/energy_uj";
    }
    FILE *f = fopen(file, "r");
    gint64 value;
    if (f == NULL || fscanf(f, "%" G_GINT64_FORMAT, &value) != 1) {
        fprintf(stderr, "Cannot read energy counter %s\n", file);
        exit(1);
    }
    fclose(f);
    return value;
}

// Appends "result_file;start_uj;end_uj;total_time_ms" (format of the Java SuT)
static void energy_write(const char *energy_output, const char *result_name,
                         gint64 start, gint64 end, gint64 total_time_ms) {
    FILE *energy_file = fopen(energy_output, "a");
    if (energy_file == NULL) {
        fprintf(stderr, "Cannot open %s\n", energy_output);
        exit(1);
    }
    if (ftell(energy_file) == 0) {
        fprintf(energy_file, "iteration;start_uj;end_uj;total_time\n");
    }
    fprintf(energy_file, "%s;%" G_GINT64_FORMAT ";%" G_GINT64_FORMAT ";%" G_GINT64_FORMAT "\n", result_name, start, end, total_time_ms);
    fclose(energy_file);
}

#endif
