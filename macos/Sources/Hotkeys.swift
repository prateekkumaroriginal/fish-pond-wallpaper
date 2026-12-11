// Control and 1 to 9 for the taskbar's pinned apps, as Super and a number are on GNOME. Carbon's hot
// keys need none of the privacy permissions an event tap would.

import Carbon.HIToolbox

final class Hotkeys {
    private static let codes = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                                kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
    private static weak var current: Hotkeys?

    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private let onPress: (Int) -> Void

    /// `onPress` gets the number pressed, 1 to 9.
    init(onPress: @escaping (Int) -> Void) {
        self.onPress = onPress
        Hotkeys.current = self
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            Hotkeys.current?.onPress(Int(id.id))
            return noErr
        }, 1, &type, nil, &handler)
        for (index, code) in Hotkeys.codes.enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x4B4F4950), id: UInt32(index + 1))   // 'KOIP'
            if RegisterEventHotKey(UInt32(code), UInt32(controlKey), id, GetApplicationEventTarget(), 0, &ref) == noErr,
               let ref {
                refs.append(ref)
            }
        }
    }

    func stop() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    deinit { stop() }
}
