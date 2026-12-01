// Command sut-go is the uninstrumented MooBench system under test for Go.
package main

import (
	"moobench/sut-go/application"
	"moobench/sut-go/benchmark"
)

func main() {
	benchmark.Run(benchmark.ParseFlags(), application.MonitoredMethod)
}
