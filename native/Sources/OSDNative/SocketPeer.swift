import Darwin
import Foundation
import Security

/// Authorizes the socket peer using a requirement supplied by the administrator.
enum SocketPeer {
    /// The parent directory is system-owned. Reject links and mutable or malformed policy files.
    static func brokerRequirement() throws -> SecRequirement {
        let fd = open("/private/etc/openskydive-broker.cdhash", O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw NativeError.failed("The control broker has not been enrolled") }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_uid == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_mode & 0o022 == 0, (40...41).contains(info.st_size) else {
            throw NativeError.failed("The control broker policy is invalid")
        }
        let bytes = try FileHandle(fileDescriptor: fd, closeOnDealloc: false).read(upToCount: 42)
        let hash = bytes.flatMap { String(data: $0, encoding: .ascii) }?.trimmingCharacters(in: .newlines)
        guard let hash, hash.utf8.count == 40, hash.utf8.allSatisfy({
            (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
        }) else { throw NativeError.failed("The control broker policy is invalid") }

        var requirement: SecRequirement?
        let expression = "identifier \"fun.brezza.openskydive.app\" and cdhash H\"\(hash)\""
        guard SecRequirementCreateWithString(expression as CFString, [], &requirement) == errSecSuccess,
              let requirement else { throw NativeError.failed("The control broker policy is invalid") }
        return requirement
    }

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
