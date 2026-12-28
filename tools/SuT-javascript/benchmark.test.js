const test = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { mkdtempSync, readFileSync, writeFileSync, existsSync, rmSync, mkdirSync } = require('node:fs');
const { tmpdir } = require('node:os');
const path = require('node:path');

const runner = path.join(__dirname, 'benchmark.js');

function setup(t) {
    const directory = mkdtempSync(path.join(tmpdir(), 'moobench-js-'));
    t.after(() => rmSync(directory, { recursive: true, force: true }));
    const output = path.join(directory, 'results.csv');
    const run = (...args) => spawnSync(process.execPath,
        [runner, '--output-filename', output, ...args], { encoding: 'utf8' });
    return { directory, output, run };
}

test('writes nanosecond durations to the requested file', t => {
    const { output, run } = setup(t);
    const result = run('--total-calls', '10', '--recursion-depth', '10', '--method-time', '500000');
    assert.equal(result.status, 0, result.stderr);
    assert.equal(result.stdout, '');
    const rows = readFileSync(output, 'utf8').trim().split('\n');
    assert.equal(rows.length, 10);
    for (const row of rows) {
        assert.match(row, /^0;\d+$/);
        assert.ok(BigInt(row.split(';')[1]) >= 500000n);
    }
});

test('runs zero-duration leaves at depth one', t => {
    const { output, run } = setup(t);
    const result = run('--total-calls', '3', '--recursion-depth', '1', '--method-time', '0');
    assert.equal(result.status, 0, result.stderr);
    assert.equal(readFileSync(output, 'utf8').trim().split('\n').length, 3);
    assert.match(result.stderr, /Last leaf timestamp: \d+/);
});

test('invalid arguments fail before opening the output file', t => {
    const { output, run } = setup(t);
    writeFileSync(output, 'keep existing results');
    for (const args of [
        ['--total-calls', '0'], ['--total-calls', '1.5'],
        ['--total-calls', '9007199254740992'],
        ['--recursion-depth', '-1'], ['--recursion-depth', '0'],
        ['--recursion-depth', '1.5'], ['--recursion-depth', 'abc'],
        ['--method-time', '-1'], ['--method-time', ''],
        ['--total-calls'], ['--unknown', '1'], ['unexpected'],
        ['--output-filename', ''], ['--output-filename'],
    ]) {
        const result = run(...args);
        assert.equal(result.status, 1, JSON.stringify(args));
        assert.equal(result.stdout, '');
        assert.match(result.stderr, /Error:/);
        assert.equal(readFileSync(output, 'utf8'), 'keep existing results');
    }
});

test('requires an output filename', () => {
    const result = spawnSync(process.execPath, [runner, '--total-calls', '1'], { encoding: 'utf8' });
    assert.equal(result.status, 1);
    assert.match(result.stderr, /output-filename/);
});

test('overwrites rather than appends existing results', t => {
    const { output, run } = setup(t);
    writeFileSync(output, 'old data that should not remain\n'.repeat(100));
    const result = run('--total-calls', '1');
    assert.equal(result.status, 0, result.stderr);
    assert.match(readFileSync(output, 'utf8'), /^0;\d+\n$/);
});

test('reports missing parent directories and directory destinations', t => {
    const { directory, run } = setup(t);
    const missing = path.join(directory, 'missing', 'results.csv');
    const folder = path.join(directory, 'folder');
    mkdirSync(folder);
    for (const output of [missing, folder]) {
        const result = run('--total-calls', '1', '--output-filename', output);
        assert.equal(result.status, 1);
        assert.match(result.stderr, /Error:/);
        assert.equal(result.stdout, '');
    }
    assert.equal(existsSync(missing), false);
});

test('writes every row across output chunk boundaries', t => {
    const { output, run } = setup(t);
    const result = run('--total-calls', '8201');
    assert.equal(result.status, 0, result.stderr);
    const rows = readFileSync(output, 'utf8').trim().split('\n');
    assert.equal(rows.length, 8201);
    assert.ok(rows.every(row => /^0;\d+$/.test(row)));
});

test('uses init.sh workload defaults and accepts explicit overrides', () => {
    const { parseArguments } = require('./benchmark');
    assert.deepEqual(parseArguments(['--output-filename', 'results.csv']), {
        totalCalls: 2000000, recursionDepth: 10, methodTime: 0n, outputFilename: 'results.csv',
    });
    assert.deepEqual(parseArguments([
        '--output-filename', 'other.csv', '--total-calls', '7',
        '--recursion-depth', '1001', '--method-time', '123',
    ]), {
        totalCalls: 7, recursionDepth: 1001, methodTime: 123n, outputFilename: 'other.csv',
    });
});

test('retains exact elapsed nanoseconds and the returned leaf timestamp', t => {
    const { measure } = require('./benchmarking_thread_nano');
    // Each zero-duration leaf reads the clock twice between its start and stop.
    const timestamps = [100n, 110n, 120n, 150n, 200n, 210n, 220n, 280n];
    let index = 0;
    t.mock.method(process.hrtime, 'bigint', () => {
        assert.ok(index < timestamps.length, 'unexpected extra clock read');
        return timestamps[index++];
    });
    const result = measure({ totalCalls: 2, recursionDepth: 3, methodTime: 0n });
    assert.deepEqual([...result.durations], [50n, 80n]);
    assert.equal(result.lastTimestamp, 220n);
    assert.equal(result.durations.byteLength, 16);
    assert.equal(index, 8);
});

test('preserves the order and precision of buffered durations and reports write failures', t => {
    const { openSync, closeSync } = require('node:fs');
    const { writeDurations } = require('./benchmark');
    const { output } = setup(t);
    const durations = new BigUint64Array(8201);
    for (let i = 0; i < durations.length; i++) {
        durations[i] = BigInt(i);
    }
    durations[4095] = 9007199254740993n;
    const file = openSync(output, 'w');
    try {
        writeDurations(file, durations);
    } finally {
        closeSync(file);
    }
    const rows = readFileSync(output, 'utf8').trimEnd().split('\n');
    assert.deepEqual(rows, Array.from(durations, duration => `0;${duration}`));
    assert.throws(() => writeDurations(file, new BigUint64Array([1n])), { code: 'EBADF' });
});

test('recursion depths produce the expected total number of invocations', async () => {
    const { Session } = require('node:inspector');
    const { monitoredMethod } = require('./monitored_application');
    const session = new Session();
    session.connect();
    const post = (method, params = {}) => new Promise((resolve, reject) => {
        session.post(method, params, (error, result) => error ? reject(error) : resolve(result));
    });
    try {
        await post('Profiler.enable');
        await post('Profiler.startPreciseCoverage', { callCount: true, detailed: true });
        for (let i = 0; i < 2; i++) monitoredMethod(0n, 1);
        for (let i = 0; i < 4; i++) monitoredMethod(0n, 3);
        const { result } = await post('Profiler.takePreciseCoverage');
        const script = result.find(entry => entry.url.endsWith('/monitored_application.js'));
        const method = script.functions.find(entry => entry.functionName === 'monitoredMethod');
        // Two chains of depth 1 plus four of depth 3: 14 invocations.
        assert.equal(method.ranges[0].count, 14);
    } finally {
        await post('Profiler.stopPreciseCoverage');
        session.disconnect();
    }
});
