import Foundation
import CoreServices

/// FSEvents watcher for ~/.claude/ directory changes.
final class FileWatcher: @unchecked Sendable {
    private var stream: FSEventStreamRef?
    private var onChange: ((String) -> Void)?
    private let watchPath: String

    init(path: String = Constants.claudeDir.path) {
        self.watchPath = path
    }

    func start(onChange: @escaping (String) -> Void) {
        self.onChange = onChange

        let pathsToWatch = [watchPath] as CFArray
        var context = FSEventStreamContext()
        context.info = Unmanaged.passUnretained(self).toOpaque()

        let callback: FSEventStreamCallback = { _, info, numEvents, eventPaths, _, _ in
            guard let info = info else { return }
            let watcher = Unmanaged<FileWatcher>.fromOpaque(info).takeUnretainedValue()

            let paths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue()
            for i in 0..<numEvents {
                if let path = CFArrayGetValueAtIndex(paths, i) {
                    let pathStr = Unmanaged<CFString>.fromOpaque(path).takeUnretainedValue() as String
                    DispatchQueue.main.async {
                        watcher.onChange?(pathStr)
                    }
                }
            }
        }

        stream = FSEventStreamCreate(
            nil,
            callback,
            &context,
            pathsToWatch,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            1.0,  // 1 second latency
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes)
        )

        if let stream = stream {
            FSEventStreamSetDispatchQueue(stream, DispatchQueue.main)
            FSEventStreamStart(stream)
        }
    }

    func stop() {
        if let stream = stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            self.stream = nil
        }
    }

    deinit {
        stop()
    }
}
