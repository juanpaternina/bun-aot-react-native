# React Native on Bun AoT for iOS (proof of concept)

Can a React Native app run on [Bun](https://github.com/oven-sh/bun) 1.5, compiled ahead of time (AoT), instead of
Hermes? **Yes. Today it is not worth it.** This repository is an experiment (December 2026), not a library.

**It has not been tried in any real app**, precisely because it does not pay off for now. What was measured is a test
app and the computation logic of a transit app of my own (not included here), on an iPhone 16.

## Conclusions

1. **It works.** React Native 0.89.1 boots on Bun AoT on an iPhone and renders the screen, with no changes to React
   Native or Bun.
2. **JavaScript computation is much faster**, but startup, memory and size are worse.
3. **For large apps it makes even less sense today:** size, library risk and maintenance are expected to grow with
   the app, and the speed advantage is not. This was not measured with a large app.
4. **To speed up specific parts, the best path is [XTR](https://github.com/xtrjs/xtrjs)**: close to the speed of
   hand-written Rust, writing TypeScript and keeping the same engine.

![Screen on the simulator](docs/screenshot.png)

## Measurements (iPhone 16, Release)

Test app, medians of 10 launches:

| | Bun AoT | Hermes |
|---|---|---|
| JS work on the screen | 5 ms | 48 ms |
| Process start → component mounted | 154 ms | 139 ms |
| Memory | 35 MB | 26 MB |
| Engine + code | 44 MB (18 MB compressed) | engine 1.4 MB compressed + 1.2 MB bundle |

Untrimmed, the Bun library is 68 MB. `--trim` only gets it down to 62 MB because the Metro bundle hides which APIs
are used; with the explicit list in [`trim.ts`](app/ios/Bun/trim.ts) it drops to 44 MB, close to the engine's floor.

The transit app logic (same TypeScript; hand-written Rust with UniFFI; XTR 0.1.0-beta.0), medians of 3 rounds in ms:

| | JS on Hermes | JS on Bun AoT | Hand-written Rust | XTR | Bun + Rust | Bun + XTR |
|---|---|---|---|---|---|---|
| Walking path, 200 routes | 188 | 69 | 21 | 23 | 20 | 20 |
| Trip search, 120 queries | 1636 | 343 | 172 | 196 | 93 | 115 |
| Trip search, worst query | 181 | 45 | 10 | 12 | 9 | 11 |
| Geometry of every route | 1154 | 47 | not ported | 227 | — | 53 |

For geometry only one function is ported to XTR; the rest of that job is still JavaScript on Hermes. Results agree to
9 significant digits (Bun's JavaScript differs in the last digit of some distances). The code behind this second
table belongs to the app and is not in the repository.

## Why it is not worth it today

- **Size:** about 17 MB more to download. Machine code is far bigger than bytecode.
- **Startup and memory:** Hermes wins.
- **No over-the-air updates** (Expo Updates and the like): the code ships inside the signed binary.
- **Libraries:** a tiny app already exposed three differences between the adapter and Hermes. Libraries with their own
  engine (Reanimated) would still need Hermes.
- **Fragile setup:** Bun's AoT compilation is experimental, the macOS executable is turned into a library with a
  binary patch tied to Bun 1.5.0, and there is no development mode.

## Not tested

Gestures, navigation, networking, third-party libraries in general, Android, App Store submission, and performance when
rendering large screens (that last one is what could change the conclusion).

## How it works

- [`lib/to-dylib.py`](lib/to-dylib.py): turns the macOS executable from `bun build --compile --aot` into an iOS
  library.
- [`app/ios/Bun/BunRuntime.mm`](app/ios/Bun/BunRuntime.mm): Bun runs on React Native's JavaScript thread and reserves
  the memory JavaScriptCore needs on iOS.
- JSI over Node-API with [microsoft/node-api-jsi](https://github.com/microsoft/node-api-jsi) (MIT), included in
  `app/ios/Bun` with three patches: run the already compiled [React Native](https://github.com/facebook/react-native)
  bundle; assigning on an object whose prototype is a HostObject creates the property on the child; and the `length` of
  native functions can be redefined. The last two mimic Hermes.

| Folder | Contents |
|---|---|
| `app/` | React Native 0.89.1 app on Bun AoT (iOS only). Launch with `-hermes` to run on Hermes |
| `lib/` | Bun AoT as a library inside a SwiftUI app |
| `jsi-test/` | JSI conformance tests: 53 of 58 pass on Mac and iPhone |
| `bench/` | First comparisons on the Mac between Node, Bun and Hermes |

## Try it

You need a Mac with Xcode, CocoaPods, Node and Bun 1.5.0.

```sh
cd app && npm install && (cd ios && pod install)
./run-sim.sh                          # with a booted simulator
DEV=<udid> TEAM=<team> ./run-device.sh 10
```

`jsi-test/` also needs a clone of node-api-jsi (commit `31b22df`) next to that folder and googletest in
`jsi-test/gtest/`. `bench/` needs a Hermes build and the bundles generated with `gen.js`.

## Credits

[Bun](https://github.com/oven-sh/bun) · [React Native](https://github.com/facebook/react-native) ·
[node-api-jsi](https://github.com/microsoft/node-api-jsi) by Microsoft
([license](app/ios/Bun/LICENSE-node-api-jsi)) · [XTR](https://github.com/xtrjs/xtrjs)
