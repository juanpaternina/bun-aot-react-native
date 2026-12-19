// The AoT program: connects to the app and contains the compiled Metro bundle.
// Lets AoT allow eval and the assignments to built-ins that React or libraries make.
if (globalThis.__never) { Error = globalThis.__never; eval(globalThis.__never); }
const { drainMicrotasks } = require("bun:jsc");
const runBundle = () => { require("./main.jsbundle.js"); };
const mod = { exports: {} };
process.dlopen(mod, process.env.BRIDGE_PATH);
mod.exports.runLoop(drainMicrotasks, runBundle, queueMicrotask);
