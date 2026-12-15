// Package benchmark contains the measurement harness of the MooBench Go
// system under test. It is a library so that observability frameworks (e.g.
// frameworks/OpenTelemetry-go) can reuse the exact same harness and only
// replace the monitored method by an instrumented variant.
package benchmark

import (
	"bufio"
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"sync"
	"time"
)

var base = time.Now()

// Nanotime returns a monotonic timestamp in nanoseconds.
func Nanotime() int64 {
	return int64(time.Since(base))
}

// Parameter holds the command line parameters; the flag names are identical
// to those of the Java SuT (moobench.measurementHarness.BenchmarkParameter).
type Parameter struct {
	OutputFilename string
	TotalCalls     int
	MethodTime     int64
	TotalThreads   int
	RecursionDepth int
	Quickstart     bool
	Energy         bool
	EnergyOutput   string
}

// ParseFlags parses the standard MooBench command line flags.
func ParseFlags() Parameter {
	p := Parameter{}
	flag.StringVar(&p.OutputFilename, "output-filename", "", "filename of the result file (required)")
	flag.IntVar(&p.TotalCalls, "total-calls", 2000000, "number of total method calls")
	flag.Int64Var(&p.MethodTime, "method-time", 0, "busy-wait time of the monitored method in ns")
	flag.IntVar(&p.TotalThreads, "total-threads", 1, "number of benchmark threads (goroutines)")
	flag.IntVar(&p.RecursionDepth, "recursion-depth", 10, "recursion depth of the monitored method")
	flag.BoolVar(&p.Quickstart, "quickstart", false, "only run a single call (smoke test)")
	flag.BoolVar(&p.Energy, "Energy", false, "measure the energy consumption of the benchmark")
	flag.StringVar(&p.EnergyOutput, "energy-output", "", "energy result file, output is appended")
	// accepted for compatibility with the Java SuT, ignored
	flag.String("application", "", "ignored (compatibility with SuT-java)")
	flag.Parse()
	if p.OutputFilename == "" {
		fmt.Fprintln(os.Stderr, "--output-filename is required")
		flag.Usage()
		os.Exit(1)
	}
	if p.Quickstart {
		p.TotalCalls = 1
	}
	if p.TotalThreads < 1 {
		p.TotalThreads = 1
	}
	return p
}

// MonitoredFunc is the signature of the (possibly instrumented) monitored method.
type MonitoredFunc func(methodTime int64, recDepth int) int64

// Run executes the benchmark and writes the result file. Each line has the
// format "thread;duration_ns;heap;gc", the same format as the Java SuT. Heap
// and GC columns are written as 0, since querying them per call would
// perturb the measurement in Go (runtime.ReadMemStats stops the world).
func Run(p Parameter, monitored MonitoredFunc) {
	fmt.Printf(" # Go SuT: calls=%d method-time=%d recursion-depth=%d threads=%d\n",
		p.TotalCalls, p.MethodTime, p.RecursionDepth, p.TotalThreads)

	results := make([][]int64, p.TotalThreads)
	for t := 0; t < p.TotalThreads; t++ {
		results[t] = make([]int64, p.TotalCalls)
	}

	var energyStart, energyEnd int64
	if p.Energy {
		energyStart = ReadEnergy()
	}
	startTime := time.Now()

	var wg sync.WaitGroup
	for t := 0; t < p.TotalThreads; t++ {
		wg.Add(1)
		go func(times []int64) {
			defer wg.Done()
			for i := 0; i < p.TotalCalls; i++ {
				start := Nanotime()
				monitored(p.MethodTime, p.RecursionDepth)
				stop := Nanotime()
				times[i] = stop - start
				if i%100000 == 0 {
					fmt.Println(i)
				}
			}
		}(results[t])
	}
	wg.Wait()
	totalTimeMs := time.Since(startTime).Milliseconds()
	if p.Energy {
		energyEnd = ReadEnergy()
	}

	fmt.Print(" # Writing results ... ")
	f, err := os.Create(p.OutputFilename)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	w := bufio.NewWriterSize(f, 1<<20)
	buf := make([]byte, 0, 64)
	for i := 0; i < p.TotalCalls; i++ {
		for t := 0; t < p.TotalThreads; t++ {
			buf = buf[:0]
			buf = append(buf, "thread-"...)
			buf = strconv.AppendInt(buf, int64(t), 10)
			buf = append(buf, ';')
			buf = strconv.AppendInt(buf, results[t][i], 10)
			buf = append(buf, ";0;0\n"...)
			w.Write(buf)
		}
	}
	if err := w.Flush(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	f.Close()
	if p.Energy {
		WriteEnergy(p.EnergyOutput, filepath.Base(p.OutputFilename), energyStart, energyEnd, totalTimeMs)
	}
	fmt.Println("done")
}
