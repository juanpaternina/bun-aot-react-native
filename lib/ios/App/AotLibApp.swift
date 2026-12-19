import SwiftUI

@main
struct AotLibApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

func stamp() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e6 }

struct ContentView: View {
    @State private var line = "starting Bun AoT..."
    var body: some View {
        Text(line).font(.system(.body, design: .monospaced)).padding()
            .task { DispatchQueue.global(qos: .userInitiated).async { run() } }
    }
    func run() {
        setvbuf(stdout, nil, _IONBF, 0)
        let fw = Bundle.main.privateFrameworksPath!
        let code = aot_start(fw + "/libaot.dylib", fw + "/bridge.dylib", 0x2c00)
        var text = "aot_start = \(code)"
        if code == 0 {
            for i in 1...3 {
                let t = stamp()
                let r = String(cString: aot_call(1000))
                print(String(format: "BENCH swift->JS %d: %.3f ms  ", i, stamp() - t) + r)
                text += "\n" + r
            }
        }
        DispatchQueue.main.async {
            line = text
            print("BENCH UI updated, the app is still alive")
            if CommandLine.arguments.contains("-bench") { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { exit(0) } }
        }
    }
}
