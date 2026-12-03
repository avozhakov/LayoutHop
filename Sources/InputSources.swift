import Carbon

struct InputSources {
    private var sources: [(id: String, source: TISInputSource)] = []

    var canSwitch: Bool { sources.count > 1 }

    mutating func reload() {
        let filter: [String: Any] = [
            kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
            kTISPropertyInputSourceIsSelectCapable as String: true
        ]
        let enabled = TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue()
        let keyboards = enabled as? [TISInputSource] ?? []
        sources = keyboards.compactMap { source in
            Self.identifier(of: source).map { ($0, source) }
        }.sorted { $0.id < $1.id }
    }

    @discardableResult
    func selectNext() -> Bool {
        guard canSwitch else { return false }
        let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
        let currentID = current.flatMap(Self.identifier)
        let index = sources.firstIndex { $0.id == currentID } ?? -1
        let next = sources[(index + 1) % sources.count]
        return TISSelectInputSource(next.source) == noErr
    }

    private static func identifier(of source: TISInputSource) -> String? {
        guard let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else {
            return nil
        }
        return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
    }
}
