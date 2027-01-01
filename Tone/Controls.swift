import SwiftUI

final class Controls: ObservableObject {
  @Published var panel: Panel?
  @Published var tone = Tone()
  @Published var hardware = [UInt8: Int]()
  @Published var message = ""
  @Published var comparing = false
  @Published var saved: Tone?
  @Published var ramp: Ramp?
  @Published var hdr = false
  @Published var software = false
  @Published var level = 100.0
  private let dimmer = Dimmer()

  func dim(_ value: Double) {
    level = value
    dimmer.update(panel, level: value)
  }

  private var original = [String: [UInt8: Int]]()
  private let queue = DispatchQueue(label: "Tone.DDC")
  private var generation = 0
  @Published var confirmed = [UInt8: Int]()
  private var writing = Set<UInt8>()
  private var pending = [UInt8: Int]()

  func connect() {
    let next = Panel.find()
    generation += 1
    let session = generation
    if panel?.key != next?.key {
      restoreColor()
      tone = Tone()
      ramp = nil
    }
    // CGSIsHDREnabled can stay true after the user switches the Dell to SDR.
    // Potential headroom follows the selected output mode even on an idle desktop.
    let newHDR = next.map { panel in
      NSScreen.screens.contains { screen in
        screen.deviceDescription[.init("NSScreenNumber")] as? UInt32 == panel.id
          && screen.maximumPotentialExtendedDynamicRangeColorComponentValue > 1
      }
    } ?? false
    if panel?.key != next?.key || hdr != newHDR {
      hdr = newHDR
      software = newHDR && next.map { CGDisplayIsInMirrorSet($0.id) == 0 } == true
      level = 100
    }
    if let next, CGDisplayIsInMirrorSet(next.id) != 0 {
      software = false
      level = 100
    }
    panel = next
    dim(level)
    hardware = [:]
    confirmed = [:]
    writing.removeAll()
    pending.removeAll()
    comparing = false
    guard let next else {
      message = "请连接一台 Dell U2723QE"
      return
    }
    if ramp == nil || tone == Tone() { ramp = Ramp(next.id) }
    saved = UserDefaults.standard.data(forKey: next.key).flatMap {
      try? JSONDecoder().decode(Tone.self, from: $0)
    }
    message = "正在读取显示器…"
    if tone != Tone() { apply() }
    queue.async {
      let values = [UInt8(16), 18].reduce(into: [UInt8: Int]()) { $0[$1] = next.read($1) }
      DispatchQueue.main.async {
        guard session == self.generation else { return }
        self.hardware = values
        self.confirmed = values
        for (code, value) in values where self.original[next.key]?[code] == nil {
          self.original[next.key, default: [:]][code] = value
        }
        self.message = values.count == 2 ? "已连接 · DDC/CI" : "硬件控制不可用，请检查 DDC/CI"
      }
    }
  }

  func write(_ code: UInt8, _ value: Int) {
    guard let panel, hardware[code] != nil else { return }
    hardware[code] = value
    pending[code] = value
    sendLatest(code, panel)
  }

  // Keep one in-flight request per control and coalesce drag events to the latest value.
  private func sendLatest(_ code: UInt8, _ panel: Panel) {
    guard !writing.contains(code), let value = pending.removeValue(forKey: code) else { return }
    let session = generation
    writing.insert(code)
    message = "正在调节…"
    queue.async {
      let actual = panel.set(code, value)
      DispatchQueue.main.async {
        guard session == self.generation else { return }
        self.writing.remove(code)
        self.confirmed[code] = actual
        if self.pending[code] != nil {
          self.sendLatest(code, panel)
          return
        }
        self.hardware[code] = actual ?? value
        if actual != value {
          self.message = (code == 16 ? "亮度" : "对比度") + "未确认，请重新读取"
        } else if self.writing.isEmpty {
          self.message = "已读取 DDC 数值"
        }
      }
    }
  }

  func apply() {
    guard let panel, panel.online, let ramp else { return }
    if !ramp.apply(comparing ? Tone() : tone, to: panel.id) {
      message = "未能验证色彩曲线，请检查其他调色工具"
    }
  }

  func restoreColor() {
    if let panel, panel.online, tone != Tone() { _ = ramp?.apply(Tone(), to: panel.id) }
  }

  func select(_ value: Tone) {
    comparing = false
    tone = value
    apply()
  }

  func save() {
    guard let panel, let data = try? JSONEncoder().encode(tone) else { return }
    UserDefaults.standard.set(data, forKey: panel.key)
    saved = tone
    message = "已保存冷暖和 RGB 到「我的」"
  }

  func reset() {
    dim(100)
    select(Tone())
    guard let panel else { return }
    for (code, value) in original[panel.key] ?? [:]
    where hardware[code] != value || confirmed[code] != value {
      write(code, value)
    }
  }
}

struct ControlsView: View {
  @ObservedObject var model: Controls
  @State private var expanded = false

  func hardware(_ label: String, _ code: UInt8) -> some View {
    let value = model.hardware[code]
    return HStack {
      Text(label).frame(width: 42, alignment: .leading)
      Slider(
        value: Binding(
          get: { Double(model.hardware[code] ?? 0) },
          set: { model.write(code, Int($0.rounded())) }),
        in: 0...100
      ).disabled(value == nil).accessibilityLabel(label)
      Text(value.map(String.init) ?? "—").monospacedDigit().frame(width: 36, alignment: .trailing)
    }
  }

  func color(_ label: String, _ key: WritableKeyPath<Tone, Double>, _ tint: Color) -> some View {
    let warmth = key == \.warmth
    return HStack {
      Text(label).frame(width: 42, alignment: .leading)
      Slider(
        value: Binding(
          get: { model.tone[keyPath: key] },
          set: { value in
            var tone = model.tone
            tone[keyPath: key] = value
            model.select(tone)
          }), in: warmth ? -100...100 : 50...100, step: 1
      )
      .tint(tint).accessibilityLabel(label)
      Text("\(Int(model.tone[keyPath:key]))").monospacedDigit().frame(
        width: 36, alignment: .trailing)
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      HStack {
        Image(systemName: "display").font(.title).foregroundStyle(.tint)
        VStack(alignment: .leading, spacing: 3) {
          Text("DELL U2723QE").font(.headline)
          Text(model.message).font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        Button {
          model.connect()
        } label: {
          Image(systemName: "arrow.clockwise")
        }.help("重新读取")
      }
      GroupBox {
        VStack(spacing: 10) {
          if let panel = model.panel, CGDisplayIsInMirrorSet(panel.id) == 0 {
            Picker(
              "调光方式",
              selection: Binding(
                get: { model.software },
                set: {
                  model.dim(100)
                  model.software = $0
                })
            ) {
              Text("硬件背光").tag(false)
              Text("软件调暗").tag(true)
            }.pickerStyle(.segmented).labelsHidden()
          }
          if model.hdr {
            Text("HDR 已开启，DDC 数值可能与实际背光不一致。")
              .font(.caption).foregroundStyle(.orange)
          }
          if model.software {
            HStack {
              Text("亮度").frame(width: 42, alignment: .leading)
              Slider(
                value: Binding(get: { model.level }, set: { model.dim($0.rounded()) }), in: 20...100
              )
              .accessibilityLabel("软件亮度")
              Text(String(Int(model.level))).monospacedDigit().frame(
                width: 36, alignment: .trailing)
            }
            Text("100 为原始画面，向左调暗。退出时自动恢复。").font(.caption).foregroundStyle(.secondary)
          } else {
            hardware("亮度", 16)
          }
          hardware("对比度", 18)
          HStack {
            Text("DDC 回读")
            Spacer()
            Text(
              "亮度 \(model.confirmed[16].map(String.init) ?? "—")    对比度 \(model.confirmed[18].map(String.init) ?? "—")"
            ).monospacedDigit()
          }.font(.caption).foregroundStyle(.secondary)
        }.padding(8)
      } label: {
        Text(model.hdr ? "亮度与对比度 · HDR" : "亮度与对比度 · SDR").font(.subheadline.bold())
      }
      GroupBox {
        VStack(alignment: .leading, spacing: 12) {
          HStack {
            Button("原色") { model.select(Tone()) }
            Button("阅读") { model.select(Tone(warmth: 22)) }
            Button("夜间") { model.select(Tone(warmth: 55)) }
            Button("我的") { if let saved = model.saved { model.select(saved) } }.disabled(
              model.saved == nil)
            Spacer()
            Button("保存") { model.save() }.help("保存当前冷暖和 RGB 到「我的」")
          }
          color("冷暖", \.warmth, .orange)
          HStack {
            Text("偏冷")
            Spacer()
            Text("中性")
            Spacer()
            Text("偏暖")
          }
          .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 44).padding(.top, -10)
          DisclosureGroup("RGB 微调", isExpanded: $expanded) {
            color("红", \.red, .red)
            color("绿", \.green, .green)
            color("蓝", \.blue, .blue)
          }
          Divider()
          Toggle(
            "对比原色",
            isOn: Binding(
              get: { model.comparing },
              set: {
                model.comparing = $0
                model.apply()
              })
          ).toggleStyle(.switch).controlSize(.small)
        }.padding(8)
      } label: {
        Text("软件调色").font(.subheadline.bold())
      }
      .disabled(model.panel == nil || model.ramp == nil)
      Text("退出时恢复原色，硬件亮度和对比度会保留。").font(.caption).foregroundStyle(.secondary)
      HStack {
        Button("恢复启动时设置") { model.reset() }.disabled(model.panel == nil)
        Spacer()
        Button("退出") { NSApp.terminate(nil) }.keyboardShortcut("q")
      }
    }.padding(20).frame(width: 400).fixedSize(horizontal: false, vertical: true)
  }
}
