import Cocoa

struct Tone: Codable, Equatable {
  var warmth = 0.0, red = 100.0, green = 100.0, blue = 100.0
  var gains: [Float] {
    let warm = max(0, warmth / 100)
    let cool = max(0, -warmth / 100)
    return [
      red * (1 - cool * 0.18), green * (1 - warm * 0.08 - cool * 0.04),
      blue * (1 - warm * 0.22),
    ].map { Float($0 / 100) }
  }
}

struct Ramp {
  var channels: [[Float]]
  init?(_ id: CGDirectDisplayID) {
    let capacity = CGDisplayGammaTableCapacity(id)
    guard capacity > 0 else { return nil }
    var r = [Float](repeating: 0, count: Int(capacity))
    var g = r
    var b = r
    var count: UInt32 = 0
    guard CGGetDisplayTransferByTable(id, capacity, &r, &g, &b, &count) == .success,
      count > 1
    else { return nil }
    channels = [r, g, b].map { Array($0.prefix(Int(count))) }
  }

  func apply(_ tone: Tone, to id: CGDirectDisplayID) -> Bool {
    let result = zip(channels, tone.gains).map { samples, gain in samples.map { $0 * gain } }
    guard
      CGSetDisplayTransferByTable(id, UInt32(result[0].count), result[0], result[1], result[2])
        == .success,
      let actual = Ramp(id)
    else { return false }
    return zip(result, actual.channels).allSatisfy { a, b in
      a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) < 0.0001 }
    }
  }
}

struct Panel {
  let id: CGDirectDisplayID
  let serial: UInt32
  let service: IOAVService?
  var key: String { "U2723QE-\(serial)" }
  var online: Bool {
    CGDisplayIsOnline(id) != 0 && Self.isTarget(id) && CGDisplaySerialNumber(id) == serial
  }

  static func isTarget(_ id: CGDirectDisplayID) -> Bool {
    CGDisplayIsBuiltin(id) == 0 && CGDisplayVendorNumber(id) == 0x10ac
      && CGDisplayModelNumber(id) == 0x426d
  }

  static func find() -> Panel? {
    let ids = NSScreen.screens.compactMap {
      $0.deviceDescription[.init("NSScreenNumber")] as? UInt32
    }.filter(isTarget)
    guard ids.count == 1, let id = ids.first else { return nil }
    let match = Arm64DDC.getServiceMatches(displayIDs: ids).first
    let safe = (match?.matchScore ?? 0) >= 10 && match?.serviceDetails.productName == "DELL U2723QE"
    return Panel(id: id, serial: CGDisplaySerialNumber(id), service: safe ? match?.service : nil)
  }

  func read(_ code: UInt8) -> Int? {
    guard online, let service else { return nil }
    // Require a successful VCP reply for this specific command.
    var request = [code]
    var reply = [UInt8](repeating: 0, count: 11)
    guard Arm64DDC.performDDCCommunication(service: service, send: &request, reply: &reply),
      reply[2] == 2, reply[3] == 0, reply[4] == code,
      reply[6] == 0, reply[7] == 100, reply[8] == 0, reply[9] <= 100
    else { return nil }
    return Int(reply[9])
  }

  func set(_ code: UInt8, _ value: Int) -> Int? {
    guard online, let service, [0x10, 0x12].contains(code), (0...100).contains(value) else {
      return nil
    }
    _ = Arm64DDC.write(service: service, command: code, value: UInt16(value))
    usleep(30000)
    let actual = read(code)
    if actual == value { return actual }
    usleep(120000)
    return read(code)
  }
}
