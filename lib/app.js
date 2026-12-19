// The app "program": registers its functions with the native host and waits for calls.
const mod = { exports: {} };
process.dlopen(mod, process.env.BRIDGE_PATH);
const bridge = mod.exports;
let calls = 0;
const items = [];
bridge.start((n) => {
  calls++;
  for (let i = 0; i < n; i++) items.push({ id: i, price: i % 97 });
  const total = items.reduce((s, x) => s + x.price, 0);
  items.length = 0;
  return `JS call ${calls}: total=${total} bun=${Bun.version}`;
});
// Cost of calling native from JS (what a JSI adapter would pay).
const t0 = performance.now();
let acc = 0;
for (let i = 0; i < 1_000_000; i++) acc = bridge.add(acc, 1);
console.log(`JS->native 1M calls: ${(performance.now() - t0).toFixed(1)} ms acc=${acc}`);
