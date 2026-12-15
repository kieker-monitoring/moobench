package benchmark

import (
	"fmt"
	"os"
	"strconv"
	"strings"
)

func energyCounterFile() string {
	if f := os.Getenv("MOOBENCH_RAPL_FILE"); f != "" {
		return f
	}
	return "/sys/class/powercap/intel-rapl:0/energy_uj"
}

// ReadEnergy returns the current value of the energy counter in µJ.
func ReadEnergy() int64 {
	data, err := os.ReadFile(energyCounterFile())
	if err == nil {
		var value int64
		if value, err = strconv.ParseInt(strings.TrimSpace(string(data)), 10, 64); err == nil {
			return value
		}
	}
	fmt.Fprintln(os.Stderr, "Cannot read energy counter:", err)
	os.Exit(1)
	return 0
}

// WriteEnergy appends "result_file;start_uj;end_uj;total_time_ms", the format
// of the Java SuT, which is read by frameworks/energy_statistics.r.
func WriteEnergy(energyOutput string, resultName string, start, end, totalTimeMs int64) {
	f, err := os.OpenFile(energyOutput, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0644)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	defer f.Close()
	if info, err := f.Stat(); err == nil && info.Size() == 0 {
		fmt.Fprintln(f, "iteration;start_uj;end_uj;total_time")
	}
	fmt.Fprintf(f, "%s;%d;%d;%d\n", resultName, start, end, totalTimeMs)
}
