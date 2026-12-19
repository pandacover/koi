import AppKit
import Carbon.HIToolbox

@MainActor
final class Shortcut {
    @MainActor
    private final class Registration {
        let id: EventHotKeyID
        let key: EventHotKeyRef
        let handler: EventHandlerRef

        init(id: EventHotKeyID, key: EventHotKeyRef, handler: EventHandlerRef) {
            self.id = id
            self.key = key
            self.handler = handler
        }

        func remove() {
            UnregisterEventHotKey(key)
            RemoveEventHandler(handler)
        }
    }

    // Only one owner can register this chord. Carbon never holds a pointer to it.
    private static weak var owner: Shortcut?
    private static var nextID: UInt32 = 0
    private var registration: Registration?
    private var action: (() -> Void)?
    private var isDown = false

    init() {}

    @discardableResult
    func install(_ action: @escaping () -> Void) -> Bool {
        if registration != nil {
            self.action = action
            return true
        }
        guard Self.owner == nil, let target = GetApplicationEventTarget() else { return false }

        // A fresh ID keeps queued events from an earlier installation harmless.
        Self.nextID &+= 1
        let id = EventHotKeyID(signature: 0x5374696C, id: Self.nextID) // Stil
        var key: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(kVK_ANSI_P), UInt32(cmdKey | optionKey), id, target,
            UInt32(kEventHotKeyExclusive), &key
        )
        guard status == noErr, let key else { return false }

        let events = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        var handler: EventHandlerRef?
        let result = InstallEventHandler(target, Self.handle, 2, events, nil, &handler)
        guard result == noErr, let handler else {
            UnregisterEventHotKey(key)
            return false
        }

        registration = Registration(id: id, key: key, handler: handler)
        self.action = action
        Self.owner = self
        return true
    }

    func uninstall() {
        guard let registration else { return }
        Self.owner = nil
        self.registration = nil
        registration.remove()
        isDown = false
        action = nil
    }

    deinit {
        guard let registration else { return }
        if Thread.isMainThread {
            MainActor.assumeIsolated { registration.remove() }
        } else {
            DispatchQueue.main.async { registration.remove() }
        }
    }

    private static let handle: EventHandlerUPP = { _, event, _ in
        guard let event else { return OSStatus(eventNotHandledErr) }
        var id = EventHotKeyID()
        let status = GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
            nil, numericCast(MemoryLayout<EventHotKeyID>.size), nil, &id
        )
        guard status == noErr else { return OSStatus(eventNotHandledErr) }

        // The application event target dispatches on the main thread.
        return MainActor.assumeIsolated {
            guard let shortcut = Shortcut.owner, let expected = shortcut.registration?.id,
                  id.signature == expected.signature, id.id == expected.id else {
                return OSStatus(eventNotHandledErr)
            }
            if GetEventKind(event) == UInt32(kEventHotKeyReleased) {
                shortcut.isDown = false
            } else if !shortcut.isDown {
                shortcut.isDown = true
                shortcut.action?()
            }
            return OSStatus(noErr)
        }
    }
}
