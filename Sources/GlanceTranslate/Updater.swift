#if !APPSTORE
import AppKit
import Foundation
import Security

/// Checks GitHub Releases for a newer version and installs it in place.
/// The release must have a `.dmg` asset that contains `Glance Translate.app`.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    static let repo = "Tisobyn/glance-translate"

    struct Release: Equatable {
        let version: String
        let notes: String
        let dmgURL: URL
        let pageURL: URL
    }

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(Release)
        case downloading(Double)
        case installing
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var lastChecked: Date?
    @Published var autoCheck: Bool {
        didSet { UserDefaults.standard.set(autoCheck, forKey: "autoCheckUpdates") }
    }

    /// Called whenever a check finds a new version (used to update the menu).
    var onAvailable: ((Release) -> Void)?

    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    /// Running from the project folder: don't overwrite the dev build.
    var isDevBuild: Bool { Bundle.main.bundlePath.contains("build.noindex") }

    var available: Release? {
        if case .available(let r) = state { return r }
        return nil
    }

    private init() {
        autoCheck = UserDefaults.standard.object(forKey: "autoCheckUpdates") as? Bool ?? true
        lastChecked = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date
    }

    // MARK: - Check

    /// Quiet check at launch, at most once a day.
    func checkInBackgroundIfDue() {
        guard autoCheck else { return }
        if let last = lastChecked, Date().timeIntervalSince(last) < 24 * 60 * 60 { return }
        Task { await check(quiet: true) }
    }

    func check(quiet: Bool = false) async {
        switch state {
        case .checking, .downloading, .installing: return
        default: break
        }
        state = .checking
        do {
            let release = try await fetchLatest()
            lastChecked = Date()
            UserDefaults.standard.set(lastChecked, forKey: "lastUpdateCheck")
            if let release, Self.isNewer(release.version, than: currentVersion) {
                state = .available(release)
                onAvailable?(release)
            } else {
                state = .upToDate
            }
        } catch {
            state = quiet ? .idle : .failed(error.localizedDescription)
        }
    }

    private func fetchLatest() async throws -> Release? {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repo)/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("GlanceTranslate/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil }  // No releases yet.
        guard status == 200 else { throw UpdateError("GitHub answered with status \(status).") }

        struct Asset: Decodable { let name: String; let browser_download_url: URL }
        struct Payload: Decodable {
            let tag_name: String
            let body: String?
            let html_url: URL
            let draft: Bool
            let prerelease: Bool
            let assets: [Asset]
        }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        guard !payload.draft, !payload.prerelease,
              let dmg = payload.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") }) else { return nil }
        return Release(version: Self.clean(payload.tag_name),
                       notes: payload.body ?? "",
                       dmgURL: dmg.browser_download_url,
                       pageURL: payload.html_url)
    }

    static func clean(_ tag: String) -> String {
        tag.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
    }

    /// "1.10" > "1.9", "1.0.1" > "1.0", "1.0" == "1".
    static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = clean(a).split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        let pb = clean(b).split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    // MARK: - Install

    func install() async {
        guard let release = available else { return }
        guard !isDevBuild else {
            state = .failed("This copy runs from the project folder. Use ./build.sh install, or install the DMG.")
            return
        }
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlanceTranslateUpdate-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)

            state = .downloading(0)
            let dmg = try await download(release.dmgURL, to: work.appendingPathComponent("update.dmg"))

            state = .installing
            let target = Bundle.main.bundleURL
            let requirement = Self.ownRequirement()
            try await Task.detached {
                try Self.replaceApp(at: target, fromDMG: dmg, work: work, requirement: requirement)
            }.value
            relaunch()
        } catch {
            try? FileManager.default.removeItem(at: work)
            state = .failed(error.localizedDescription)
        }
    }

    private func download(_ url: URL, to dest: URL) async throws -> URL {
        let (bytes, response) = try await URLSession.shared.bytes(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError(L("Download failed.")) }
        let total = Double(response.expectedContentLength)
        FileManager.default.createFile(atPath: dest.path, contents: nil)
        let handle = try FileHandle(forWritingTo: dest)
        defer { try? handle.close() }

        var buffer = Data()
        buffer.reserveCapacity(1 << 16)
        var received = 0.0
        var lastShown = 0.0
        for try await byte in bytes {
            buffer.append(byte)
            if buffer.count >= 1 << 16 {
                try handle.write(contentsOf: buffer)
                received += Double(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                if total > 0, received / total - lastShown >= 0.01 {
                    lastShown = received / total
                    state = .downloading(lastShown)
                }
            }
        }
        try handle.write(contentsOf: buffer)
        return dest
    }

    /// Mounts the DMG, checks the app inside, and swaps it in for the running copy.
    /// This app's designated requirement, e.g. `identifier "…" and certificate leaf = H"…"`.
    /// nil when ad-hoc signed (the requirement is then a cdhash that no new build can match).
    private static func ownRequirement() -> String? {
        var code: SecCode?
        var staticCode: SecStaticCode?
        var req: SecRequirement?
        var text: CFString?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopyDesignatedRequirement(staticCode, [], &req) == errSecSuccess, let req,
              SecRequirementCopyString(req, [], &text) == errSecSuccess, let text else { return nil }
        let s = text as String
        return s.contains("cdhash") ? nil : s
    }

    nonisolated private static func replaceApp(at target: URL, fromDMG dmg: URL, work: URL, requirement: String?) throws {
        let mount = work.appendingPathComponent("mnt")
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        try run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path])
        defer { _ = try? run("/usr/bin/hdiutil", ["detach", mount.path, "-force"]) }

        let items = try FileManager.default.contentsOfDirectory(at: mount, includingPropertiesForKeys: nil)
        guard let newApp = items.first(where: { $0.pathExtension == "app" }) else {
            throw UpdateError(L("The download has no app inside."))
        }
        guard Bundle(url: newApp)?.bundleIdentifier == Bundle.main.bundleIdentifier else {
            throw UpdateError(L("The download is a different app."))
        }
        // Must be signed by the same certificate as this copy (when this copy has one).
        var verify = ["--verify", "--deep", "--strict"]
        if let requirement { verify.append("-R=\(requirement)") }
        do {
            try run("/usr/bin/codesign", verify + [newApp.path])
        } catch {
            throw UpdateError(L("The download isn't signed like this app, so it wasn't installed."))
        }

        // Copy out of the read-only image first, then swap in one step.
        let staged = work.appendingPathComponent(target.lastPathComponent)
        try run("/usr/bin/ditto", [newApp.path, staged.path])
        _ = try? run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", staged.path])
        _ = try FileManager.default.replaceItemAt(target, withItemAt: staged)
    }

    @discardableResult
    nonisolated private static func run(_ tool: String, _ args: [String]) throws -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = out
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let text = String(data: data, encoding: .utf8) ?? ""
        guard p.terminationStatus == 0 else {
            let name = (tool as NSString).lastPathComponent
            throw UpdateError("\(name) failed: \(text.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        return text
    }

    /// Quit, then open the new copy once this process has exited.
    private func relaunch() {
        let pid = ProcessInfo.processInfo.processIdentifier
        let path = Bundle.main.bundlePath
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done; open \"$0\"", path]
        try? p.run()
        NSApp.terminate(nil)
    }
}

struct UpdateError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
#endif
