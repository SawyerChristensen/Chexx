import Observation
import QuartzCore
import SwiftUI

/// Measures how smoothly a piece follows the finger, for trying the board on a real device.
@Observable @MainActor
public final class DragMeter {
    public private(set) var updatesPerSecond = 0.0
    public private(set) var longestGap = 0.0

    @ObservationIgnored private var times: [CFTimeInterval] = []
    @ObservationIgnored private let window = 60

    public init() {}

    func moved(at time: CFTimeInterval = CACurrentMediaTime()) {
        // A pause this long is the finger resting, not a dropped frame.
        if let last = times.last, time - last > 0.2 { times = [] }
        times.append(time)
        if times.count > window { times.removeFirst() }
        // Reading the numbers every frame would be part of what is measured.
        guard times.count == window, let first = times.first else { return }
        updatesPerSecond = Double(window - 1) / (time - first)
        longestGap = zip(times.dropFirst(), times).map { $0 - $1 }.max() ?? 0
        times = []
    }
}

extension EnvironmentValues {
    @Entry var dragMeter: DragMeter?
}

/// How much memory the app uses, in megabytes, as the system counts it against its limit.
enum MemoryUse {
    static var megabytes: Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}
