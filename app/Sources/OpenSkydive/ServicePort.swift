// When another program holds the service port, the service exits with PORT_IN_USE (src/http.js). The app then
// keeps working without asking the user anything: it picks the next free port, remembers it (UserDefaults
// "servicePort", read by AppSettings.servicePort) and reopens itself, so every page and client uses the new port.
// Agents connected over MCP see the new address in Settings > Connected agents.
import AppKit
import Darwin

extension ServiceSupervisor {
    /// Exit status of a service whose port another program holds (src/http.js PORT_IN_USE).
    static let portInUse: Int32 = 98

    /// Moves the service to a free port and reopens the app. False when the port is pinned by OPENSKYDIVE_PORT
    /// (a developer's choice) or no free port is found, so the usual restart backoff applies.
    func moveToFreePort() -> Bool {
        guard ProcessInfo.processInfo.environment["OPENSKYDIVE_PORT"] == nil,
              let free = Self.freePort(after: port) else { return false }
        UserDefaults.standard.set(free, forKey: "servicePort")
        NSLog("OpenSkydive: port \(port) is held by another program; moving the service to \(free)")
        Self.reopenApp()
        return true
    }

    /// The first port after `port` (up to 100 further) that nobody listens on at 127.0.0.1.
    nonisolated static func freePort(after port: Int, span: Int = 100) -> Int? {
        let start = port < 18790 || port > 65_000 ? 18790 : port
        return (start + 1...start + span).first(where: isFree)
    }

    /// Whether 127.0.0.1:`port` can be bound right now.
    nonisolated static func isFree(_ port: Int) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(UInt16(port).bigEndian)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        return bound == 0
    }

    /// Quits and opens the app again a second later, so every client is built with the new port.
    private static func reopenApp() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
        try? p.run()
        NSApp.terminate(nil)
    }
}
