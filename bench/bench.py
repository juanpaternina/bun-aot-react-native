import os
import subprocess, time, resource, statistics, sys
RUNS = 15
targets = {
  "node bundle.js": ["node", "bundle.js"],
  "bun run bundle.js (JIT)": [os.path.expanduser("~/.bun/bin/bun"), "bundle.js"],
  "bun bin-jit (compile)": ["./bin-jit"],
  "bun bin-bc (compile --bytecode)": ["./bin-bc"],
  "bun bin-aot (compile --aot)": ["./bin-aot"],
  "hermes bundle.hbc": ["../hermes-src/build/bin/hermes", "bundle.hbc"],
}
for name, cmd in targets.items():
    times = []; rss = []
    for _ in range(RUNS):
        t0 = time.perf_counter()
        r = subprocess.run(cmd, capture_output=True, text=True)
        times.append((time.perf_counter() - t0) * 1000)
        assert "checksum 20000000" in r.stdout, (name, r.stdout, r.stderr[:300])
    ru = resource.getrusage(resource.RUSAGE_CHILDREN)
    # ru_maxrss of children is cumulative: the maximum of every process launched so far
    print(f"{name:34s} median {statistics.median(times):8.1f} ms  min {min(times):8.1f}  cumulative max-RSS {ru.ru_maxrss/1048576:.0f} MB")
    sys.stdout.flush()
