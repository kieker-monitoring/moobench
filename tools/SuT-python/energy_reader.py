"""Reads the energy consumption, by default using RAPL (CPU package 0, uJ)"""

import os
import sys


def _counter_file():
    return os.environ.get("MOOBENCH_RAPL_FILE") or "/sys/class/powercap/intel-rapl:0/energy_uj"


def read_energy():
    """Returns the current value of the energy counter in uJ."""
    path = _counter_file()
    try:
        with open(path) as counter:
            return int(counter.read().strip())
    except (OSError, ValueError) as e:
        print(f"Cannot read energy counter {path}: {e}", file=sys.stderr)
        sys.exit(1)


def write_energy(energy_output, result_name, start, end, total_time_ms):
    """Appends "result_file;start_uj;end_uj;total_time_ms" (format of the Java SuT)."""
    with open(energy_output, "a") as energy_file:
        if energy_file.tell() == 0:
            energy_file.write("iteration;start_uj;end_uj;total_time\n")
        energy_file.write(f"{result_name};{start};{end};{total_time_ms}\n")
