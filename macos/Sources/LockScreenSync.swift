// Lock screen follows the wallpaper. macOS animates only Apple's aerial videos on the lock screen, and the
// menu bar takes its tint from the real wallpaper under the pond. So each scene is also rendered, outside the
// app, as a looping movie (Lock Videos/<scene>.mov); the one for the scene showing replaces the video of one
// downloaded aerial ("Tahoe Day"), and that aerial is chosen as both the desktop wallpaper and the screen
// saver. The lock screen then plays the scene, and the menu bar tints from it.
//
// It works whether or not the pond itself is shown. All file work runs on a serial background queue: the
// movies are about 140 MB. A normal launch, with the slot and the choice already right, changes nothing.

import Foundation

final class LockScreenSync {
    /// The aerial whose video is replaced: "Tahoe Day".
    static let assetID = "4C108785-A7BA-422E-9C79-B0129F1D5550"
    /// The ETag the wallpaper agent expects on that video; with any other it may fetch Apple's again.
    static let eTag = "\"74C6503CFA5DE24456E32D69E4A676E0-7\""
    static let provider = "com.apple.wallpaper.choice.aerials"
    /// How long a movie's size and date must hold still before it counts as written.
    static let settle: TimeInterval = 5

    struct Paths {
        let videos: URL
        /// Which scene's movie is in the slot, with the size and date it had.
        let marker: URL
        /// Index.plist as it was before the app first changed it.
        let backup: URL
        let log: URL
        let slot: URL
        let index: URL

        init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
            let support = home.appendingPathComponent("Library/Application Support")
            let ours = support.appendingPathComponent("Fish Pond Wallpaper")
            videos = ours.appendingPathComponent("Lock Videos")
            marker = ours.appendingPathComponent("Lock Screen Slot.plist")
            backup = ours.appendingPathComponent("Index.plist.before-lock-screen-sync")
            log = ours.appendingPathComponent("Lock Screen.log")
            let wallpaper = support.appendingPathComponent("com.apple.wallpaper")
            slot = wallpaper.appendingPathComponent("aerials/videos/\(LockScreenSync.assetID).mov")
            index = wallpaper.appendingPathComponent("Store/Index.plist")
        }

        func video(_ scene: Scene) -> URL { videos.appendingPathComponent("\(scene.rawValue).mov") }
    }

    enum Outcome: Equatable, CustomStringConvertible {
        case inSync
        case applied(video: Bool, selection: Bool)
        /// No movie for the scene yet.
        case missing
        /// A movie is there but may still be being written.
        case settling
        case failed(String)

        var description: String {
            switch self {
            case .inSync: "in sync, nothing to do"
            case let .applied(video, selection):
                "applied: " + [video ? "video placed in the aerial slot" : nil,
                               selection ? "aerial selected for Desktop and Idle" : nil]
                    .compactMap { $0 }.joined(separator: ", ") + "; wallpaper agent restarted"
            case .missing: "no lock-screen video for this scene yet"
            case .settling: "video still being written"
            case let .failed(why): "failed: \(why)"
            }
        }
    }

    let paths = Paths()
    private let queue = DispatchQueue(label: "KoiPond.LockScreenSync", qos: .utility)

    // The main thread's: what the settings last asked for.
    private var following: (on: Bool, scene: Scene)?

    // The rest is the queue's.
    private var scene: Scene?
    private var generation = 0
    private var pending: DispatchWorkItem?
    /// The choice of the aerial still has to be checked: after a launch, a scene change or turning it on.
    private var selectionOwed = false
    private var seen: (path: String, size: UInt64, modified: TimeInterval, at: Date)?
    private var watcher: DispatchSourceFileSystemObject?
    private var lastLogged: String?

    // MARK: Following the settings (main thread)

    func start() {
        NotificationCenter.default.addObserver(forName: Settings.changed, object: nil, queue: .main) { [weak self] _ in
            self?.settingsChanged()
        }
        settingsChanged()
    }

    private func settingsChanged() {
        let settings = Settings.shared
        let now = (on: settings.lockScreenFollows, scene: settings.current)
        if let following, following.on == now.on, following.scene == now.scene { return }
        following = now
        let target: Scene? = now.on ? now.scene : nil
        queue.async { self.follow(target) }
    }

    // MARK: Following, on the queue

    private func follow(_ target: Scene?) {
        scene = target
        generation += 1
        pending?.cancel()
        pending = nil
        seen = nil
        guard let target else {
            stopWatching()
            note("turned off")
            return
        }
        selectionOwed = true
        watch()
        check(target, generation: generation)
    }

    private func check(_ target: Scene, generation: Int) {
        guard generation == self.generation else { return }
        let outcome = sync(target, select: selectionOwed)
        switch outcome {
        case .inSync, .applied: selectionOwed = false
        default: break
        }
        note("\(target.rawValue): \(outcome)")
        if outcome == .missing { watch() }
        // Settling movies are looked at again soon; otherwise slowly, to catch a movie rendered again or
        // Apple's video put back. The folder watcher calls sooner when a movie appears.
        let delay: TimeInterval = switch outcome {
        case .settling: 2
        case .missing: 30
        case .failed: 120
        case .inSync, .applied: 60
        }
        schedule(after: delay)
    }

    private func schedule(after delay: TimeInterval) {
        guard let target = scene else { return }
        pending?.cancel()
        let generation = generation
        let work = DispatchWorkItem { [weak self] in self?.check(target, generation: generation) }
        pending = work
        queue.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Watches the Lock Videos folder, so a movie that appears after launch is taken without waiting
    /// for the slow timer.
    private func watch() {
        guard watcher == nil else { return }
        try? FileManager.default.createDirectory(at: paths.videos, withIntermediateDirectories: true)
        let fd = open(paths.videos.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete],
                                                               queue: queue)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            if !source.data.isDisjoint(with: [.rename, .delete]) {
                // The folder itself went; watch again on the next check.
                self.stopWatching()
            }
            self.schedule(after: 1)
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        watcher = source
    }

    private func stopWatching() {
        watcher?.cancel()
        watcher = nil
    }

    private func note(_ line: String) {
        guard line != lastLogged else { return }
        lastLogged = line
        let stamp = ISO8601DateFormatter().string(from: Date())
        let entry = Data("\(stamp) \(line)\n".utf8)
        FileHandle.standardError.write(entry)
        let fm = FileManager.default
        try? fm.createDirectory(at: paths.log.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: paths.log) {
            handle.seekToEndOfFile()
            handle.write(entry)
            try? handle.close()
        } else {
            try? entry.write(to: paths.log)
        }
    }

    // MARK: One pass

    /// Runs one pass for `scene` from the command line, waiting out a movie still being written, and
    /// returns the exit status: 0 done, 1 no movie yet, 2 failed.
    func runOnce(_ scene: Scene) -> Int32 {
        queue.sync {
            let start = Date()
            var outcome = sync(scene, select: true)
            while outcome == .settling && Date().timeIntervalSince(start) < 120 {
                Thread.sleep(forTimeInterval: 1)
                outcome = sync(scene, select: true)
            }
            note("\(scene.rawValue) (command line): \(outcome)")
            print("lock-screen: \(scene.rawValue): \(outcome)")
            switch outcome {
            case .inSync, .applied: return 0
            case .missing, .settling: return 1
            case .failed: return 2
            }
        }
    }

    /// Puts the scene's movie in the aerial slot unless it is there already, and, when `select` is set or
    /// the movie changed, makes sure the aerial is the desktop wallpaper and the screen saver. Restarts the
    /// wallpaper agent only when something changed. Only on the queue (or from `runOnce`).
    private func sync(_ scene: Scene, select: Bool) -> Outcome {
        let source = paths.video(scene)
        guard let info = Self.info(source) else {
            seen = nil
            return .missing
        }
        var placed = false
        if !holds(scene, info) {
            guard settled(source, info) else { return .settling }
            guard Self.isCompleteMovie(source, size: info.size) else {
                return .failed("\(source.lastPathComponent) is not a complete movie")
            }
            do {
                try place(source, size: info.size)
            } catch {
                return .failed("could not place the video: \(error.localizedDescription)")
            }
            writeMarker(scene, info)
            placed = true
        }
        var selected = false
        if select || placed {
            do {
                selected = try selectAerial()
            } catch {
                if placed { restartAgent() }
                return .failed("could not select the aerial: \(error.localizedDescription)")
            }
        }
        guard placed || selected else { return .inSync }
        restartAgent()
        return .applied(video: placed, selection: selected)
    }

    private struct FileInfo { let size: UInt64; let modified: TimeInterval }

    private static func info(_ url: URL) -> FileInfo? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = (attributes[.size] as? NSNumber)?.uint64Value, size > 0,
              let modified = attributes[.modificationDate] as? Date else { return nil }
        return FileInfo(size: size, modified: modified.timeIntervalSince1970)
    }

    /// The slot holds this scene's movie as it is now: the marker names the scene with the movie's size and
    /// date, and the slot is that size.
    private func holds(_ scene: Scene, _ info: FileInfo) -> Bool {
        guard let data = try? Data(contentsOf: paths.marker),
              let marker = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              marker["scene"] as? String == scene.rawValue,
              (marker["size"] as? NSNumber)?.uint64Value == info.size,
              let modified = (marker["modified"] as? NSNumber)?.doubleValue, abs(modified - info.modified) < 0.001,
              let slot = Self.info(paths.slot), slot.size == info.size else { return false }
        return true
    }

    private func writeMarker(_ scene: Scene, _ info: FileInfo) {
        let marker: [String: Any] = ["scene": scene.rawValue, "size": NSNumber(value: info.size),
                                     "modified": info.modified, "placed": Date()]
        if let data = try? PropertyListSerialization.data(fromPropertyList: marker, format: .xml, options: 0) {
            try? data.write(to: paths.marker, options: .atomic)
        }
    }

    /// The movie's size and date have held still for `settle` seconds.
    private func settled(_ url: URL, _ info: FileInfo) -> Bool {
        let now = Date()
        if let seen, seen.path == url.path, seen.size == info.size, seen.modified == info.modified {
            return now.timeIntervalSince(seen.at) >= Self.settle
        }
        seen = (url.path, info.size, info.modified, now)
        return false
    }

    /// The file is a whole QuickTime movie: its top-level atoms run exactly to the end and include the
    /// movie header, which a renderer writes last.
    static func isCompleteMovie(_ url: URL, size: UInt64) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        var offset: UInt64 = 0
        var types: Set<String> = []
        while offset < size {
            guard (try? handle.seek(toOffset: offset)) != nil,
                  let header = try? handle.read(upToCount: 16), header.count >= 8 else { return false }
            let bytes = [UInt8](header)
            var length = bytes[0..<4].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
            let type = String(decoding: bytes[4..<8], as: UTF8.self)
            if length == 1 {
                guard bytes.count >= 16 else { return false }
                length = bytes[8..<16].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
            } else if length == 0 {
                length = size - offset
            }
            guard length >= 8, length <= size - offset else { return false }
            types.insert(type)
            offset += length
        }
        return offset == size && types.contains("moov") && types.contains("mdat")
    }

    /// Copies the movie in next to the slot, gives it Apple's ETag and owner-only access, and renames it
    /// over the slot, so the slot is never half written.
    private func place(_ source: URL, size: UInt64) throws {
        let fm = FileManager.default
        let folder = paths.slot.deletingLastPathComponent()
        guard fm.fileExists(atPath: folder.path) else {
            throw Problem("the aerials folder is missing; download the Tahoe Day aerial in System Settings first")
        }
        let temp = folder.appendingPathComponent(".fish-pond-incoming.mov")
        try? fm.removeItem(at: temp)
        do {
            try fm.copyItem(at: source, to: temp)
            guard Self.info(temp)?.size == size else { throw Problem("the copy came out the wrong size") }
            guard chmod(temp.path, 0o600) == 0 else { throw Problem("chmod: \(String(cString: strerror(errno)))") }
            let tag = Array(Self.eTag.utf8)
            guard setxattr(temp.path, "LastETag", tag, tag.count, 0, 0) == 0 else {
                throw Problem("setxattr: \(String(cString: strerror(errno)))")
            }
            guard rename(temp.path, paths.slot.path) == 0 else {
                throw Problem("rename: \(String(cString: strerror(errno)))")
            }
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
    }

    // MARK: The wallpaper choice

    /// Makes Index.plist choose the aerial for Desktop and Idle, on all Spaces and displays and as the
    /// system default, with no per-Space or per-display choice left to win over it. Returns whether it
    /// had to change anything.
    private func selectAerial() throws -> Bool {
        let data = try Data(contentsOf: paths.index)
        guard let root = try PropertyListSerialization.propertyList(from: data, options: .mutableContainersAndLeaves,
                                                                    format: nil) as? NSMutableDictionary else {
            throw Problem("Index.plist is not a dictionary")
        }
        if Self.selectsAerial(root) { return false }
        if !FileManager.default.fileExists(atPath: paths.backup.path) {
            try? data.write(to: paths.backup)
        }

        let configuration = try PropertyListSerialization.data(fromPropertyList: ["assetID": Self.assetID],
                                                                format: .binary, options: 0)
        let idleOptions = try PropertyListSerialization.data(fromPropertyList: ["values": [String: Any]()],
                                                              format: .binary, options: 0)
        let now = Date()
        for name in ["AllSpacesAndDisplays", "SystemDefault"] {
            let section = root[name] as? NSMutableDictionary ?? NSMutableDictionary()
            section["Type"] = "individual"
            for kind in ["Desktop", "Idle"] {
                let entry = section[kind] as? NSMutableDictionary ?? NSMutableDictionary()
                let content = entry["Content"] as? NSMutableDictionary ?? NSMutableDictionary()
                let wasAerial = (content["Choices"] as? [NSDictionary])?.first?["Provider"] as? String == Self.provider
                content["Choices"] = [["Configuration": configuration, "Files": [Any](), "Provider": Self.provider]]
                // Another provider's options mean nothing to the aerials; use the ones the aerials write.
                if !wasAerial || content["EncodedOptionValues"] == nil {
                    content["EncodedOptionValues"] = kind == "Idle" ? idleOptions : "$null"
                }
                if content["Shuffle"] == nil { content["Shuffle"] = "$null" }
                entry["Content"] = content
                entry["LastSet"] = now
                if entry["LastUse"] == nil { entry["LastUse"] = now }
                section[kind] = entry
            }
            root[name] = section
        }
        root["Spaces"] = NSMutableDictionary()
        root["Displays"] = NSMutableDictionary()
        let out = try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
        try out.write(to: paths.index, options: .atomic)
        return true
    }

    static func selectsAerial(_ root: NSDictionary) -> Bool {
        if let spaces = root["Spaces"] as? NSDictionary, spaces.count > 0 { return false }
        if let displays = root["Displays"] as? NSDictionary, displays.count > 0 { return false }
        for name in ["AllSpacesAndDisplays", "SystemDefault"] {
            guard let section = root[name] as? NSDictionary, section["Type"] as? String == "individual" else { return false }
            for kind in ["Desktop", "Idle"] {
                guard let choices = (section[kind] as? NSDictionary)?
                        .value(forKeyPath: "Content.Choices") as? [NSDictionary],
                      choices.count == 1,
                      choices[0]["Provider"] as? String == provider,
                      let blob = choices[0]["Configuration"] as? Data,
                      let configuration = try? PropertyListSerialization.propertyList(from: blob, format: nil)
                        as? [String: Any],
                      configuration["assetID"] as? String == assetID else { return false }
            }
        }
        return true
    }

    /// The wallpaper agent reads Index.plist and the aerial's video when it starts; launchd starts it
    /// again at once.
    private func restartAgent() {
        let kill = Process()
        kill.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        kill.arguments = ["WallpaperAgent", "WallpaperAerialsExtension"]
        kill.standardOutput = FileHandle.nullDevice
        kill.standardError = FileHandle.nullDevice
        do {
            try kill.run()
            kill.waitUntilExit()
        } catch {
            note("could not restart the wallpaper agent: \(error.localizedDescription)")
        }
    }
}

private struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}
