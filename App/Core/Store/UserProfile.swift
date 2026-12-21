import Foundation

/// Who is using this phone. Only used to sign the activity list.
struct UserProfile {
    private enum Key {
        static let name = "profile.name"
        static let id = "profile.id"
    }

    static let current = UserProfile(defaults: .standard)

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        if defaults.string(forKey: Key.id) == nil { defaults.set(UUID().uuidString, forKey: Key.id) }
    }

    var id: String { defaults.string(forKey: Key.id) ?? "" }

    var name: String {
        get { defaults.string(forKey: Key.name) ?? "" }
        nonmutating set { defaults.set(newValue.trimmed, forKey: Key.name) }
    }
}
