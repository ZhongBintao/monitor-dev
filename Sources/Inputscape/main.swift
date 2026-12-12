import Foundation
import Pulse

let dashboard = Bundle.main.url(forResource: "dashboard", withExtension: "html") ?? Bundle.module.url(forResource: "dashboard", withExtension: "html")!
if CommandLine.arguments.contains("--demo") {
    print(try String(contentsOf: dashboard, encoding: .utf8))
} else {
    #if os(macOS)
    runDesktop()
    #else
    print("Use Inputscape --demo > demo.html. Live capture requires macOS 14+.")
    #endif
}
