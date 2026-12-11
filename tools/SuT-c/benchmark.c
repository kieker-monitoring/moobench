#include "monitored_application.h"
#include "energy_reader.h"
#include <glib.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <time.h>

gchar* get_value_or_stop(GKeyFile *key_file, char* section_name, char* key_name) {
    GError *error = NULL;

    // Read a string value from [SectionName] with KeyName
    gchar *val = g_key_file_get_string(key_file, section_name, key_name, &error);
    if (error == NULL) {
        return val;
    } else {
        g_printerr("Error %s\n", error->message);
        g_error_free(error);
        exit(1);
    }
}

bool make_bool(gchar* label) {
    return strcmp(label, "True") == 0;
}

int main(int argc, char *argv[]) {
    struct timespec start, stop;

    if (argc < 1) {
        printf("Path to the benchmark configuration file was not provided.");
        exit(1);
    }

    GKeyFile *key_file = g_key_file_new();
    GError *error = NULL;

    // Load the INI/key file
    if (!g_key_file_load_from_file(key_file, argv[1], G_KEY_FILE_NONE, &error)) {
        g_printerr("Error loading file: %s\n", error->message);
        g_error_free(error);
        g_key_file_free(key_file);
        exit(1);
    }

    long total_calls = g_ascii_strtoll(get_value_or_stop(key_file, "Benchmark", "total_calls"), NULL, 10);
    long recursion_depth = g_ascii_strtoll(get_value_or_stop(key_file, "Benchmark", "recursion_depth"), NULL, 10);
    long method_time = g_ascii_strtoll(get_value_or_stop(key_file, "Benchmark","method_time"), NULL, 10);
    gchar* output_filename = get_value_or_stop(key_file, "Benchmark", "output_filename");
    gchar* energy_output = g_key_file_get_string(key_file, "Benchmark", "energy_output", NULL);

    printf("Writing results to: %s\n", output_filename);
    printf("Starting execution: %ld calls.\n", total_calls);

    FILE* output_file = fopen(output_filename, "w");
    int thread_id = 0;
    long duration;
    
    gint64 energy_start = energy_output != NULL ? energy_read() : 0;
    gint64 start_us = g_get_monotonic_time();

    for (int i=0; i < total_calls; i++) {
        clock_gettime(CLOCK_MONOTONIC, &start);

        monitored_method(method_time, recursion_depth);

        clock_gettime(CLOCK_MONOTONIC, &stop);

        duration = (stop.tv_sec - start.tv_sec) * G_GINT64_CONSTANT(1000000000)
                   + (stop.tv_nsec - start.tv_nsec);

        if (i % 100000 == 0 && i > 0) {
            printf("Call %d: %" G_GINT64_FORMAT " ns", i, duration);
        }

        fprintf(output_file, "%d;%" G_GINT64_FORMAT "\n", thread_id, duration);
    }

    gint64 total_time_ms = (g_get_monotonic_time() - start_us) / 1000;
    gint64 energy_end = energy_output != NULL ? energy_read() : 0;

    fclose(output_file);
    
    if (energy_output != NULL) {
        gchar* result_name = g_path_get_basename(output_filename);
        energy_write(energy_output, result_name, energy_start, energy_end, total_time_ms);
        g_free(result_name);
    }

    printf("Benchmark finished.\n");
}
