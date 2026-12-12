#if os(macOS)
import AppKit
let application = NSApplication.shared
let desktop = Desktop()
application.delegate = desktop
application.setActivationPolicy(.regular)
application.run()
#else
print("Inputscape requires macOS 14 or later. Run swift test for core checks.")
#endif
