import AppKit
import Carbon

enum ShortcutAction: UInt32, CaseIterable {
    case toggle = 1, reveal, edit

    var title: String {
        switch self {
        case .toggle: "显示／隐藏遮挡"
        case .reveal: "按住查看字幕"
        case .edit: "切换编辑／锁定"
        }
    }

    var defaultShortcut: Shortcut {
        switch self {
        case .toggle: Shortcut(key: UInt32(kVK_ANSI_1), modifiers: UInt32(controlKey | shiftKey), keyLabel: "1")
        case .reveal: Shortcut(key: UInt32(kVK_ANSI_2), modifiers: UInt32(controlKey | shiftKey), keyLabel: "2")
        case .edit: Shortcut(key: UInt32(kVK_ANSI_3), modifiers: UInt32(controlKey | shiftKey), keyLabel: "3")
        }
    }
}

struct Shortcut: Codable {
    let key: UInt32
    let modifiers: UInt32
    let keyLabel: String

    var label: String {
        [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
            .filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined() + keyLabel
    }

    func matches(_ other: Shortcut) -> Bool {
        key == other.key && modifiers == other.modifiers
    }

    init(key: UInt32, modifiers: UInt32, keyLabel: String) {
        self.key = key
        self.modifiers = modifiers
        self.keyLabel = keyLabel
    }

    init?(event: NSEvent) {
        let flags = event.modifierFlags
        guard !flags.intersection([.command, .option, .control]).isEmpty else { return nil }
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }

        let names: [Int: String] = [
            kVK_Space: "空格", kVK_Return: "↩", kVK_Tab: "⇥",
            kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_ANSI_KeypadEnter: "⌤",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟"
        ]
        let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8,
                            kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16,
                            kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        let keyCode = Int(event.keyCode)
        let label: String
        if let name = names[keyCode] {
            label = name
        } else if let index = functionKeys.firstIndex(of: keyCode) {
            label = "F\(index + 1)"
        } else if let character = event.characters(byApplyingModifiers: []),
                  !character.isEmpty,
                  character.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) {
            label = character.uppercased()
        } else {
            return nil
        }
        self.init(key: UInt32(event.keyCode), modifiers: modifiers, keyLabel: label)
    }
}

enum ShortcutError: Error {
    case duplicate(ShortcutAction)
    case systemConflict
    case registration(OSStatus)

    var message: String {
        switch self {
        case .duplicate(let action): "此组合键已用于「\(action.title)」。"
        case .systemConflict: "此组合键已用于 macOS 系统快捷键。"
        case .registration(let code): "macOS 无法注册此组合键（\(code)）。可能已被系统或其他应用占用。"
        }
    }
}

final class GlobalShortcuts {
    private static let signature: OSType = 0x534D4153 // SMAS
    private var handler: EventHandlerRef?
    private var handlerStatus = OSStatus(eventNotHandledErr)
    private var nextID: UInt32 = 0
    private var bindings: [ShortcutAction: (shortcut: Shortcut, ref: EventHotKeyRef, id: UInt32)] = [:]
    private var pressed: Set<ShortcutAction> = []
    var onEvent: ((ShortcutAction, Bool) -> Void)?

    init() {
        let types = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        handlerStatus = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            let shortcuts = Unmanaged<GlobalShortcuts>.fromOpaque(context).takeUnretainedValue()
            return shortcuts.receive(event)
        }, types.count, types, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    deinit {
        for binding in bindings.values { UnregisterEventHotKey(binding.ref) }
        if let handler { RemoveEventHandler(handler) }
    }

    func assign(_ shortcut: Shortcut, to action: ShortcutAction) throws(ShortcutError) {
        guard handlerStatus == noErr else { throw .registration(handlerStatus) }
        if let owner = bindings.first(where: { $0.value.shortcut.matches(shortcut) })?.key {
            if owner == action { return }
            throw .duplicate(owner)
        }
        guard !isSystemShortcut(shortcut) else { throw .systemConflict }
        nextID &+= 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.key, shortcut.modifiers,
                                         EventHotKeyID(signature: Self.signature, id: nextID),
                                         GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &ref)
        guard status == noErr, let ref else { throw .registration(status) }

        if let old = bindings.updateValue((shortcut, ref, nextID), forKey: action) {
            UnregisterEventHotKey(old.ref)
        }
        pressed.remove(action)
    }

    func activeShortcut(for action: ShortcutAction) -> Shortcut? {
        bindings[action]?.shortcut
    }

    private func isSystemShortcut(_ shortcut: Shortcut) -> Bool {
        var hotKeys: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&hotKeys) == noErr,
              let entries = hotKeys?.takeRetainedValue() as? [[String: Any]] else { return false }
        let mask = UInt32(cmdKey | optionKey | controlKey | shiftKey)
        return entries.contains { entry in
            guard entry["kHISymbolicHotKeyEnabled"] as? Bool == true,
                  let key = entry["kHISymbolicHotKeyCode"] as? UInt32,
                  let modifiers = entry["kHISymbolicHotKeyModifiers"] as? UInt32 else { return false }
            return key == shortcut.key && modifiers & mask == shortcut.modifiers
        }
    }

    private func receive(_ event: EventRef) -> OSStatus {
        var id = EventHotKeyID()
        let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                       EventParamType(typeEventHotKeyID), nil,
                                       MemoryLayout<EventHotKeyID>.size, nil, &id)
        guard status == noErr, id.signature == Self.signature,
              let action = bindings.first(where: { $0.value.id == id.id })?.key else { return OSStatus(eventNotHandledErr) }
        if GetEventKind(event) == UInt32(kEventHotKeyPressed) {
            if pressed.insert(action).inserted { onEvent?(action, true) }
        } else if pressed.remove(action) != nil {
            onEvent?(action, false)
        }
        return noErr
    }
}
