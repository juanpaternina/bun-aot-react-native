// bun trim.ts <entry> <output>: compiles, removing by hand what a React Native app does not use.
// (--trim alone cannot: the Metro bundle hides which APIs are used.) native-code, native-addons and
// bun-jsc stay (the bridge needs them), and so do intl and regex (apps use them).
const remove = ["cli", "interpreter", "bundler", "macros", "test", "inspector", "profiler", "source-maps",
  "spawn", "sqlite", "sql", "redis", "s3", "html-rewriter", "ffi", "shell", "webview", "fetch", "serve", "sockets",
  "dns", "http2", "http3", "websocket", "udp", "worker", "node-vm", "node-crypto", "web-crypto", "password",
  "brotli", "temporal", "webassembly", "image", "archive", "bundled-root-certs", "plugin", "shadow-realm",
  "markdown", "yaml", "toml", "json5", "xml", "glob", "semver", "serialize", "fs-router", "terminal", "cron", "secrets"];
const r = await Bun.build({ entrypoints: [process.argv[2]], compile: { aot: true, trim: { remove }, outfile: process.argv[3] },
  throw: false });
if (!r.success) { console.log(r.logs.join("\n")); process.exit(1); }
