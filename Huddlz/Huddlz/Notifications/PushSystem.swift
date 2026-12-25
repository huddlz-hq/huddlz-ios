enum PushPermission {
    /// The person has not been asked on this phone.
    case undecided
    case allowed, denied
}

/// The parts of iOS that push notifications depend on, so tests can stand in for the phone.
protocol PushSystem {
    func permission() async -> PushPermission
    /// Shows the system’s question the first time. Afterwards iOS answers for the person.
    func requestPermission() async
    /// Asks Apple for this phone’s token. It arrives later, or not at all while the phone is offline.
    func register()
    func unregister()
}
