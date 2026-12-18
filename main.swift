import AppKit
import Carbon.HIToolbox
import CoreAudio

// MARK: - CoreAudio

struct InputDevice {
    let id: AudioDeviceID
    let name: String
    let isIPhone: Bool
    let isBuiltIn: Bool
}

enum Audio {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func uint32(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                       _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32? {
        var addr = address(selector, scope)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr ? value : nil
    }

    static func name(_ id: AudioObjectID) -> String? {
        var addr = address(kAudioObjectPropertyName)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    static func inputDevices() -> [InputDevice] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }

        return ids.prefix(Int(size) / MemoryLayout<AudioDeviceID>.size).compactMap { id in
            guard uint32(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioObjectPropertyScopeInput) == 1,
                  uint32(id, kAudioDevicePropertyIsHidden) != 1,
                  let name = name(id) else { return nil }
            let transport = uint32(id, kAudioDevicePropertyTransportType)
            let isIPhone = transport == kAudioDeviceTransportTypeContinuityCaptureWired
                || transport == kAudioDeviceTransportTypeContinuityCaptureWireless
            return InputDevice(id: id, name: name, isIPhone: isIPhone,
                               isBuiltIn: transport == kAudioDeviceTransportTypeBuiltIn)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static var defaultInput: AudioDeviceID? {
        uint32(system, kAudioHardwarePropertyDefaultInputDevice)
    }

    static func setDefaultInput(_ id: AudioDeviceID) -> Bool {
        var addr = address(kAudioHardwarePropertyDefaultInputDevice)
        var id = id
        return AudioObjectSetPropertyData(system, &addr, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &id) == noErr
    }

    static func onChange(_ selector: AudioObjectPropertySelector, _ handler: @escaping () -> Void) {
        var addr = address(selector)
        AudioObjectAddPropertyListenerBlock(system, &addr, .main) { _, _ in handler() }
    }
}

// MARK: - Icon

enum Icon {
    static func symbol(_ name: String, pointSize: CGFloat = 15) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: pointSize, weight: .semibold))
    }

    /// iPhone のマイクを使用中は、ひと目で分かるよう緑のバッジにする
    static func statusBar(iPhoneActive: Bool) -> NSImage? {
        guard iPhoneActive, let glyph = symbol("iphone", pointSize: 14) else {
            let image = symbol("mic.fill", pointSize: 16)
            image?.isTemplate = true
            return image
        }
        return NSImage(size: NSSize(width: 30, height: 20), flipped: false) { rect in
            NSColor.systemGreen.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
            // 図柄の形にバッジをくり抜く(メニューバーの明暗どちらでも読める)
            let size = glyph.size
            glyph.draw(in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                                  width: size.width, height: size.height),
                       from: .zero, operation: .destinationOut, fraction: 1)
            return true
        }
    }
}

// MARK: - App

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var requested: AudioDeviceID?
    /// iPhone に切り替える前に使っていたマイク(「戻す」の行き先)
    private var previous: AudioDeviceID?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refresh()
        Audio.onChange(kAudioHardwarePropertyDefaultInputDevice) { [weak self] in self?.refresh() }
        Audio.onChange(kAudioHardwarePropertyDevices) { [weak self] in self?.refresh() }
        registerHotKey()
    }

    private func refresh() {
        let current = Audio.inputDevices().first { $0.id == Audio.defaultInput }
        if let current, !current.isIPhone { previous = current.id }
        item.button?.image = Icon.statusBar(iPhoneActive: current?.isIPhone == true)
        item.button?.toolTip = current.map { "入力: \($0.name)" }
    }

    /// 切り替え先は iPhone と「元のマイク」の2つだけ
    private func targets() -> (iPhone: InputDevice?, original: InputDevice?) {
        let devices = Audio.inputDevices()
        let others = devices.filter { !$0.isIPhone }
        let original = others.first { $0.id == previous } ?? others.first { $0.isBuiltIn } ?? others.first
        return (devices.first { $0.isIPhone }, original)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let current = Audio.defaultInput
        let (iPhone, original) = targets()
        for device in [iPhone, original].compactMap({ $0 }) {
            let entry = menu.addItem(withTitle: device.name, action: #selector(pick(_:)), keyEquivalent: "")
            entry.target = self
            entry.tag = Int(device.id)
            entry.image = Icon.symbol(device.isIPhone ? "iphone" : "mic.fill")
            entry.state = device.id == current ? .on : .off
        }
        if iPhone == nil {
            menu.insertItem(withTitle: "iPhone が見つかりません", action: nil, keyEquivalent: "", at: 0)
        }
        menu.addItem(.separator())
        let toggle = menu.addItem(withTitle: "切り替え", action: #selector(toggle), keyEquivalent: "m")
        toggle.keyEquivalentModifierMask = [.control, .option]
        toggle.target = self
        menu.addItem(withTitle: "終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    }

    @objc private func pick(_ sender: NSMenuItem) {
        select(AudioDeviceID(sender.tag))
    }

    @objc private func toggle() {
        let (iPhone, original) = targets()
        let target = Audio.defaultInput == iPhone?.id ? original : iPhone
        guard let target else { return NSSound.beep() }
        select(target.id)
    }

    private func select(_ id: AudioDeviceID) {
        requested = id
        guard Audio.setDefaultInput(id) else { return NSSound.beep() }
        // 切り替えは非同期に反映されるため、少し待ってから成否を確かめる
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            if self?.requested == id, Audio.defaultInput != id { NSSound.beep() }
        }
    }

    /// Carbon のホットキーはアクセシビリティ権限なしで動く
    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            Unmanaged<App>.fromOpaque(context!).takeUnretainedValue().toggle()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)

        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_M), UInt32(controlKey | optionKey),
                                         EventHotKeyID(signature: 0x6970_6D63, id: 1),
                                         GetApplicationEventTarget(), 0, &ref)
        if status != noErr { NSLog("ショートカットを登録できませんでした: \(status)") }
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.run()
