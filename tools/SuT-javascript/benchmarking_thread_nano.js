const { monitoredMethod } = require('./monitored_application');

function measure({ totalCalls, recursionDepth, methodTime }) {
    const durations = new BigUint64Array(totalCalls);
    let lastTimestamp;

    for (let i = 0; i < totalCalls; i++) {
        const start = process.hrtime.bigint();
        lastTimestamp = monitoredMethod(methodTime, recursionDepth);
        const stop = process.hrtime.bigint();
        durations[i] = stop - start;
    }

    return { durations, lastTimestamp };
}

module.exports = { measure };
