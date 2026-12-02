// Package application contains the monitored application of the MooBench
// Go system under test (SuT). It mirrors moobench.application.MonitoredClassSimple
// of the Java SuT: a recursive method that busy-waits for methodTime
// nanoseconds once the requested recursion depth is reached.
package application

import "moobench/sut-go/benchmark"

// MonitoredMethod calls itself recDepth-1 times and then busy-waits for
// methodTime nanoseconds. go:noinline prevents the compiler from collapsing
// the recursion, so every level is a real call (as in Java, Python, C#).
//
//go:noinline
func MonitoredMethod(methodTime int64, recDepth int) int64 {
	if recDepth > 1 {
		return MonitoredMethod(methodTime, recDepth-1)
	}
	exitTime := benchmark.Nanotime() + methodTime
	var currentTime int64
	for {
		currentTime = benchmark.Nanotime()
		if currentTime >= exitTime {
			break
		}
	}
	return currentTime
}
