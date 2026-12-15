/// The App Store edition is built with `-DAPPSTORE` (see build.sh appstore).
/// It runs in the macOS sandbox, so it has no Accessibility, no key simulation and no self-updater.
enum Edition {
    #if APPSTORE
    static let isAppStore = true
    #else
    static let isAppStore = false
    #endif
}
