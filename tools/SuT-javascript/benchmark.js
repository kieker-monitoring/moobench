const { parseArgs } = require('node:util');
const { openSync, writeFileSync, closeSync } = require('node:fs');
const { measure } = require('./benchmarking_thread_nano');

function parseArguments(args) {
    const { values } = parseArgs({
        args,
        options: {
            // Match the workload defaults in init.sh; controller scripts pass overrides.
            'total-calls': { type: 'string', default: '2000000' },
            'recursion-depth': { type: 'string', default: '10' },
            'method-time': { type: 'string', default: '0' },
            'output-filename': { type: 'string' },
        },
    });

    for (const name of ['total-calls', 'recursion-depth', 'method-time']) {
        const value = values[name];
        if (!/^\d+$/.test(value) || !Number.isSafeInteger(Number(value))) {
            throw new Error(`${name} must be a nonnegative safe integer`);
        }
    }

    const totalCalls = Number(values['total-calls']);
    const recursionDepth = Number(values['recursion-depth']);
    const methodTime = BigInt(values['method-time']);
    if (totalCalls < 1 || recursionDepth < 1) {
        throw new Error('total-calls and recursion-depth must be positive');
    }
    // A conservative initial limit; larger depths need runtime-specific validation.
    if (recursionDepth > 1000) {
        throw new Error('recursion-depth must not exceed 1000');
    }
    const outputFilename = values['output-filename'];
    if (!outputFilename || !outputFilename.trim()) {
        throw new Error('output-filename is required and must not be empty');
    }

    return { totalCalls, recursionDepth, methodTime, outputFilename };
}

function writeDurations(file, durations) {
    // Keep formatting and all disk I/O outside measurement, without one giant string.
    let chunk = '';
    for (let i = 0; i < durations.length; i++) {
        chunk += `0;${durations[i]}\n`;
        if ((i + 1) % 4096 === 0) {
            writeFileSync(file, chunk);
            chunk = '';
        }
    }
    if (chunk) {
        writeFileSync(file, chunk);
    }
}

function main(args = process.argv.slice(2)) {
    const config = parseArguments(args);
    // Open before measuring so invalid destinations fail early. Existing files are replaced.
    const file = openSync(config.outputFilename, 'w');
    try {
        const { durations, lastTimestamp } = measure(config);
        writeDurations(file, durations);
        console.error(`Node ${process.version}; ${process.platform} ${process.arch}`);
        console.error(`Calls: ${config.totalCalls}; depth: ${config.recursionDepth}; leaf time: ${config.methodTime} ns`);
        console.error(`Wrote ${durations.length} samples to ${config.outputFilename}`);
        console.error(`Last leaf timestamp: ${lastTimestamp}`);
    } finally {
        closeSync(file);
    }
}

if (require.main === module) {
    try {
        main();
    } catch (error) {
        console.error(`Error: ${error.message}`);
        process.exitCode = 1;
    }
}

module.exports = { parseArguments, writeDurations, main };
