import Foundation
import Darwin

struct TrafficSnapshot: Sendable {
  var rxBytesPerSec: Double = 0
  var txBytesPerSec: Double = 0
  var todayRxBytes: UInt64 = 0
  var todayTxBytes: UInt64 = 0
}

struct SystemUsageSnapshot: Sendable {
  var cpuPercent: Double = 0
  var logicalCores: Int = ProcessInfo.processInfo.processorCount
  var memoryUsedBytes: UInt64 = 0
  var memoryTotalBytes: UInt64 = ProcessInfo.processInfo.physicalMemory
  var cpuHistory60s: [Double] = []
  var memHistory60s: [Double] = []

  var memoryPercent: Double {
    guard memoryTotalBytes > 0 else { return 0 }
    return min(100, Double(memoryUsedBytes) / Double(memoryTotalBytes) * 100.0)
  }
}

/// Reads 64-bit interface counters via sysctl NET_RT_IFLIST2 (avoids 32-bit 4 GiB wrap).
final class NetworkTrafficSampler {
  private var lastRx: UInt64?
  private var lastTx: UInt64?
  private var lastSampleAt: Date?
  private var lastFlushAt: Date = .distantPast
  private var pendingRx: UInt64 = 0
  private var pendingTx: UInt64 = 0
  private var cachedDay: String = ""
  private var cachedToday: (rx: UInt64, tx: UInt64) = (0, 0)
  private(set) var latest = TrafficSnapshot()

  func sample(now: Date, historyStore: HistoryStore) -> TrafficSnapshot {
    // Throttle sysctl polling to at most once every 2s to keep idle CPU near 0%.
    if let prevAt = lastSampleAt, now.timeIntervalSince(prevAt) < 2.0 {
      return latest
    }
    let totals = Self.readMachineInterfaceBytes()
    let day = HistoryStore.dayKey(for: now)
    if day != cachedDay {
      cachedDay = day
      cachedToday = historyStore.todayTraffic(day: day)
      pendingRx = 0
      pendingTx = 0
      lastFlushAt = now
    }
    var rxRate = 0.0
    var txRate = 0.0
    if let prevRx = lastRx, let prevTx = lastTx, let prevAt = lastSampleAt {
      let dt = now.timeIntervalSince(prevAt)
      if dt > 0.05 && dt <= 60 {
        let rxDelta = totals.rx >= prevRx ? totals.rx - prevRx : 0
        let txDelta = totals.tx >= prevTx ? totals.tx - prevTx : 0
        rxRate = Double(rxDelta) / dt
        txRate = Double(txDelta) / dt
        pendingRx &+= rxDelta
        pendingTx &+= txDelta
        cachedToday.rx &+= rxDelta
        cachedToday.tx &+= txDelta
      }
    }
    lastRx = totals.rx
    lastTx = totals.tx
    lastSampleAt = now
    if (pendingRx > 0 || pendingTx > 0), now.timeIntervalSince(lastFlushAt) >= 10.0 {
      let rxToFlush = pendingRx
      let txToFlush = pendingTx
      pendingRx = 0
      pendingTx = 0
      lastFlushAt = now
      DispatchQueue.global(qos: .utility).async {
        historyStore.addTraffic(day: day, rxDelta: rxToFlush, txDelta: txToFlush)
      }
    }
    latest = TrafficSnapshot(rxBytesPerSec: rxRate, txBytesPerSec: txRate, todayRxBytes: cachedToday.rx, todayTxBytes: cachedToday.tx)
    return latest
  }

  static func readMachineInterfaceBytes() -> (rx: UInt64, tx: UInt64) {
    var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
    var len: size_t = 0
    guard sysctl(&mib, UInt32(mib.count), nil, &len, nil, 0) == 0, len > 0 else { return (0, 0) }
    var buffer = [UInt8](repeating: 0, count: len)
    guard sysctl(&mib, UInt32(mib.count), &buffer, &len, nil, 0) == 0 else { return (0, 0) }

    var rxTotal: UInt64 = 0
    var txTotal: UInt64 = 0
    buffer.withUnsafeBytes { raw in
      guard let base = raw.baseAddress else { return }
      var offset = 0
      while offset + MemoryLayout<if_msghdr>.size <= len {
        let hdr = base.advanced(by: offset).assumingMemoryBound(to: if_msghdr.self).pointee
        let msgLen = Int(hdr.ifm_msglen)
        guard msgLen > 0, offset + msgLen <= len else { break }
        if Int32(hdr.ifm_type) == RTM_IFINFO2 && msgLen >= MemoryLayout<if_msghdr2>.size {
          let hdr2 = base.advanced(by: offset).assumingMemoryBound(to: if_msghdr2.self).pointee
          let isLoopback = (hdr2.ifm_flags & IFF_LOOPBACK) != 0
          let isUp = (hdr2.ifm_flags & IFF_UP) != 0
          if !isLoopback && isUp {
            rxTotal &+= hdr2.ifm_data.ifi_ibytes
            txTotal &+= hdr2.ifm_data.ifi_obytes
          }
        }
        offset += msgLen
      }
    }
    return (rxTotal, txTotal)
  }
}

/// Lazy CPU & Memory sampler; only ticks when UI is actually observing it.
final class SystemUsageSampler {
  private var prevCPU: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)?
  private var cpuHistory: [Double] = []
  private var memHistory: [Double] = []
  private var lastTick = Date.distantPast
  private(set) var latest = SystemUsageSnapshot()

  func sampleIfObserved(isObserved: Bool, now: Date) -> SystemUsageSnapshot {
    guard isObserved else { return latest }
    guard now.timeIntervalSince(lastTick) >= 1.0 else { return latest }
    lastTick = now

    let cpu = readCPUPercent()
    let memUsed = readMemoryUsedBytes()
    let totalMem = ProcessInfo.processInfo.physicalMemory
    let memPct = totalMem > 0 ? min(100.0, Double(memUsed) / Double(totalMem) * 100.0) : 0

    cpuHistory.append(cpu)
    if cpuHistory.count > 60 { cpuHistory.removeFirst(cpuHistory.count - 60) }
    memHistory.append(memPct)
    if memHistory.count > 60 { memHistory.removeFirst(memHistory.count - 60) }

    latest = SystemUsageSnapshot(
      cpuPercent: cpu,
      logicalCores: ProcessInfo.processInfo.processorCount,
      memoryUsedBytes: memUsed,
      memoryTotalBytes: totalMem,
      cpuHistory60s: cpuHistory,
      memHistory60s: memHistory
    )
    return latest
  }

  private func readCPUPercent() -> Double {
    var loadInfo = host_cpu_load_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
    let result = withUnsafeMutablePointer(to: &loadInfo) { ptr in
      ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
        host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, intPtr, &count)
      }
    }
    guard result == KERN_SUCCESS else { return latest.cpuPercent }
    let cur = (loadInfo.cpu_ticks.0, loadInfo.cpu_ticks.1, loadInfo.cpu_ticks.2, loadInfo.cpu_ticks.3)
    defer { prevCPU = cur }
    guard let prev = prevCPU else { return 0 }
    let du = Double(cur.0 &- prev.user)
    let ds = Double(cur.1 &- prev.system)
    let di = Double(cur.2 &- prev.idle)
    let dn = Double(cur.3 &- prev.nice)
    let total = du + ds + di + dn
    guard total > 0 else { return 0 }
    return max(0, min(100, (du + ds + dn) / total * 100.0))
  }

  private func readMemoryUsedBytes() -> UInt64 {
    var vmStats = vm_statistics64_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
    let result = withUnsafeMutablePointer(to: &vmStats) { ptr in
      ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
        host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
      }
    }
    guard result == KERN_SUCCESS else { return latest.memoryUsedBytes }
    let pageSize = UInt64(vm_kernel_page_size)
    let usedPages = UInt64(vmStats.active_count) + UInt64(vmStats.wire_count) + UInt64(vmStats.compressor_page_count)
    return usedPages * pageSize
  }
}
