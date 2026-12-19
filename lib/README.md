# Bun AoT as a library inside an iOS app (proof of concept, December 2026)

Result: **it works**. A plain SwiftUI app on an iPhone 16, 10 out of 10 launches, Swift -> JS and JS -> native calls.

| iPhone 16 | Measurement |
|---|---|
| dlopen of libaot.dylib (~54 MB) | 130 ms the first time, ~9 ms afterwards |
| until JS registers its functions | 135 ms the first time, ~14 ms afterwards |
| JS -> native (Node-API) | ~28 ns per call |
| native -> JS across threads, round trip | ~3.4 us |

## How
- `to-dylib.py`: the macOS `--compile --aot` executable becomes an MH_DYLIB; `_NSGetMachExecuteHeader` is redirected
  to the host, as are the two JIT symbols that iOS lacks.
- `bridge.c`: Node-API addon (JS loads it with `process.dlopen`) + C API for the host.
- `host.c`: `dlopen`, memory settings, and Bun's `main` entry on its own thread.
- Repeat: `./run-ios.sh sim` or `./run-ios.sh device 10`. First: `bun build --compile --aot app.js --outfile app-exe`.
  The entry point (0x2c00) is hard-coded in `AotLibApp.swift`; `to-dylib.py` prints it.

## Limits
A binary patch tied to Bun 1.5.0; not publishable as is (loose dylib, relabelled macOS binary). Bun calls `exit()` on
a fatal error, which would close the app. Not measured: memory, Bun/Node APIs, Android, background time.
