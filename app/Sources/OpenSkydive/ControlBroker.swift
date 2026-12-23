import Darwin
import Foundation
import Security

/// Authorizes the socket peer using a requirement supplied by the administrator.
private enum ControlPeer {
    static func matches(_ fd: Int32, requirement: SecRequirement) -> Bool {
        var token = audit_token_t()
        var size = socklen_t(MemoryLayout.size(ofValue: token))
        guard getsockopt(fd, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &size) == 0,
              size == MemoryLayout.size(ofValue: token) else { return false }

        let audit = withUnsafeBytes(of: &token) { Data($0) }
        let attributes = [kSecGuestAttributeAudit as String: audit] as CFDictionary
        var guest: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &guest) == errSecSuccess,
              let guest else { return false }
        return SecCodeCheckValidity(guest, [], requirement) == errSecSuccess
    }
}

enum ControlBroker {
    static let appURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/OpenSkydive/Control/OpenSkydiveControl.app")
    static let policyPath = "/private/etc/openskydive-control.cdhash"
    static var enabled: Bool { FileManager.default.fileExists(atPath: policyPath) }

    static func descriptor() throws -> (child: FileHandle, broker: FileHandle) {
        var pair: [Int32] = [-1, -1]
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0 else {
            throw POSIXError(.EIO)
        }
        for fd in pair {
            _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
            var one: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
        }
        return (FileHandle(fileDescriptor: pair[0], closeOnDealloc: true),
                FileHandle(fileDescriptor: pair[1], closeOnDealloc: true))
    }

    static var trustedInstallation: Bool {
        let url = Bundle.main.bundleURL.resolvingSymlinksInPath()
        guard url.path == "/Library/OpenSkydive/OpenSkydive.app" else { return false }
        var code: SecStaticCode?
        return SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess
            && code.map { SecStaticCodeCheckValidity($0, [], nil) == errSecSuccess } == true
    }
    static let token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        + UUID().uuidString.replacingOccurrences(of: "-", with: "")
    static let session: URLSession = {
        guard enabled else { return .shared }
        let config = URLSessionConfiguration.ephemeral
        config.httpAdditionalHeaders = ["Authorization": "Bearer " + token]
        return URLSession(configuration: config)
    }()

    static func start(_ broker: FileHandle) {
        DispatchQueue.global(qos: .userInitiated).async {
            do { try broker.write(contentsOf: Data(token.utf8)) }
            catch { NSLog("OpenSkydive: control handshake failed: %@", error.localizedDescription); try? broker.close(); return }
            guard let remote = connectHelper() else {
                NSLog("OpenSkydive: no authenticated control helper connection")
                try? broker.close()
                return
            }
            let local = broker.fileDescriptor
            let group = DispatchGroup()
            for (input, output) in [(local, remote), (remote, local)] {
                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    copy(from: input, to: output)
                    shutdown(input, SHUT_RDWR)
                    shutdown(output, SHUT_RDWR)
                    group.leave()
                }
            }
            group.notify(queue: .global()) {
                try? broker.close()
                close(remote)
            }
        }
    }

    private static func connectHelper() -> Int32? {
        let fd = open(policyPath, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_uid == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_mode & 0o022 == 0, (40...41).contains(info.st_size),
              let data = try? FileHandle(fileDescriptor: fd, closeOnDealloc: false).read(upToCount: 42),
              let hash = String(data: data, encoding: .ascii)?.trimmingCharacters(in: .newlines),
              hash.utf8.count == 40, hash.utf8.allSatisfy({
                  (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
              }) else { return nil }
        let expression = "identifier \"fun.brezza.openskydive.control\" and cdhash H\"\(hash)\""
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(expression as CFString, [], &requirement) == errSecSuccess,
              let requirement else { return nil }

        let home = FileManager.default.homeDirectoryForCurrentUser
        let primary = home.appendingPathComponent(".local/state/openskydive")
        let fallback = home.appendingPathComponent("Library/Application Support/OpenSkydive/state")
        let fm = FileManager.default
        try? fm.createDirectory(at: primary, withIntermediateDirectories: true)
        let dir = fm.isWritableFile(atPath: primary.path) ? primary : fallback
        let path = dir.appendingPathComponent("control.sock").path

        let launcher = Process()
        launcher.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        launcher.arguments = ["-g", "-j", "-a", appURL.path]
        try? launcher.run()
        for _ in 0..<60 {
            if let socket = dial(path, requirement: requirement) { return socket }
            Thread.sleep(forTimeInterval: 0.15)
        }
        return nil
    }

    private static func dial(_ path: String, requirement: SecRequirement) -> Int32? {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = path.utf8CString
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { close(fd); return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            for (index, byte) in bytes.enumerated() { buffer[index] = UInt8(bitPattern: byte) }
        }
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0, ControlPeer.matches(fd, requirement: requirement) else { close(fd); return nil }
        return fd
    }

    private static func copy(from source: Int32, to destination: Int32) {
        var bytes = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = read(source, &bytes, bytes.count)
            if count < 0 && errno == EINTR { continue }
            guard count > 0 else { return }
            let complete = bytes.withUnsafeBytes { buffer in
                var offset = 0
                while offset < count {
                    let written = write(destination, buffer.baseAddress! + offset, count - offset)
                    if written < 0 && errno == EINTR { continue }
                    guard written > 0 else { return false }
                    offset += written
                }
                return true
            }
            if !complete { return }
        }
    }
}
