import Darwin
import Foundation
import WidowGlowCore

let arguments = CommandLine.arguments
guard let pidIndex = arguments.firstIndex(of: "--pid"),
      pidIndex + 1 < arguments.count,
      let parent = Int32(arguments[pidIndex + 1]) else {
    exit(2)
}

let queue = DispatchQueue(label: "WidowGlow.watchdog")
let source = DispatchSource.makeProcessSource(identifier: pid_t(parent), eventMask: .exit, queue: queue)
source.setEventHandler {
    source.cancel()
    if ProcessGuard.otherInstanceRunning(excluding: pid_t(parent)) {
        exit(0)
    }
    let controller = KeyboardController(enableDeviceMonitoring: false)
    if controller.refresh() {
        try? controller.setBrightness(percent: 100)
        try? controller.applyHardwareEffect(.wave, color: .red)
    }
    controller.prepareForQuit()
    exit(0)
}
source.resume()
dispatchMain()
