// Measures a running process. Usage: swift Scripts/measure.swift <pid> [seconds]
import Darwin
import Foundation

let arguments = CommandLine.arguments
guard arguments.count > 1, let pid = Int32(arguments[1]) else { fatalError("usage: measure.swift <pid> [seconds]") }
let seconds = arguments.count > 2 ? Double(arguments[2]) ?? 60 : 60

func usage() -> rusage_info_v4 {
    var info = rusage_info_v4()
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
    }
    guard result == 0 else { fatalError("process \(pid) not found") }
    return info
}

// CPU times are in Mach ticks, which are not nanoseconds on Apple silicon.
var timebase = mach_timebase_info()
mach_timebase_info(&timebase)
let nanosecondsPerTick = Double(timebase.numer) / Double(timebase.denom)

let start = usage(), began = Date()
Thread.sleep(forTimeInterval: seconds)
let end = usage(), elapsed = Date().timeIntervalSince(began)

let ticks = Double((end.ri_user_time + end.ri_system_time) - (start.ri_user_time + start.ri_system_time))
let cpu = ticks * nanosecondsPerTick / 1e9
let wakeups = Double((end.ri_pkg_idle_wkups + end.ri_interrupt_wkups) - (start.ri_pkg_idle_wkups + start.ri_interrupt_wkups))
print(String(
    format: "%.0f s: CPU %.4f%% of one core, %.2f wakeups/s, memory %.1f MB (peak %.1f MB)",
    elapsed, cpu / elapsed * 100, wakeups / elapsed,
    Double(end.ri_phys_footprint) / 1_048_576, Double(end.ri_lifetime_max_phys_footprint) / 1_048_576
))
