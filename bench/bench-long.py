import os
import subprocess, time, statistics
BUN = os.path.expanduser("~/.bun/bin/bun"); H = "../hermes-src/build/bin/hermes"
targets = {
  "node bundle-long.js": ["node", "bundle-long.js"],
  "bun run (JIT)": [BUN, "bundle-long.js"],
  "bun compile (JIT)": ["./long-jit"],
  "bun compile --aot": ["./long-aot"],
  "hermes bundle-long.hbc": [H, "bundle-long.hbc"],
}
RUNS = 5
for name, cmd in targets.items():
    ts = []
    for _ in range(RUNS):
        t0 = time.perf_counter()
        r = subprocess.run(cmd, capture_output=True, text=True)
        ts.append(time.perf_counter() - t0)
        assert "checksum 9998667000" in r.stdout, name
    print(f"{name:24s} median {statistics.median(ts):6.2f} s   min {min(ts):6.2f} s   max {max(ts):6.2f} s")
