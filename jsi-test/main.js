// Lets AoT see that these built-ins can be assigned (the tests replace them).
if (globalThis.__never) { Error = globalThis.__never; }
// Lets the AoT compiler see that eval and Function are used, and exposes gc() as the tests require.
globalThis.__keep = [eval, Function, eval("1"), new Function("return 1")];
globalThis.gc = () => Bun.gc(true);
const mod = { exports: {} };
process.dlopen(mod, process.env.JSI_PATH);
const addon = mod.exports;
addon.install();
const m = globalThis.nativeModule;
console.log("BENCH module:", m.greet("Bun"), m.add(2, 3));
const t0 = performance.now();
let acc = 0;
for (let i = 0; i < 1_000_000; i++) acc = m.add(acc, 1);
console.log(`BENCH jsi 1M JS->C++ calls: ${(performance.now() - t0).toFixed(1)} ms acc=${acc}`);
addon.runTests(process.env.JSI_FILTER || "*");
