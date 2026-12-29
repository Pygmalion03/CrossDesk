import Foundation
import Darwin

public enum DiscoveryPacket {
    public static func makeRequest(id: String) -> Data {
        Data((WireConstants.discoveryRequestPrefix + id).utf8)
    }

    public static func expectedReply(id: String) -> Data {
        Data((WireConstants.discoveryReplyPrefix + id).utf8)
    }

    public static func isValidReply(_ data: Data, expectedId: String) -> Bool {
        let prefix = Data(WireConstants.discoveryReplyPrefix.utf8)
        guard data.count == prefix.count + expectedId.utf8.count,
              data.starts(with: prefix) else {
            return false
        }
        let replyId = String(decoding: data.dropFirst(prefix.count), as: UTF8.self)
        return replyId.caseInsensitiveCompare(expectedId) == .orderedSame
    }
}

public struct LocalLAN: Equatable, Sendable {
    public let name: String
    public let address: UInt32 // network byte order
    public let mask: UInt32    // network byte order

    public init(name: String, address: UInt32, mask: UInt32) {
        self.name = name
        self.address = address
        self.mask = mask
    }

    public var broadcast: UInt32 { address | ~mask }

    public var addressString: String {
        Self.ipv4String(from: address)
    }

    /// Checks whether a network-byte-order IPv4 address belongs to RFC 1918 private space.
    public static func isPrivate(_ raw: UInt32) -> Bool {
        let a = UInt32(bigEndian: raw)
        return (a >> 24) == 10 || (a >> 20) == 0xAC1 || (a >> 16) == 0xC0A8
    }

    public func allows(_ other: UInt32) -> Bool {
        Self.isPrivate(other) &&
        other != address &&
        other != broadcast &&
        (other & mask) == (address & mask)
    }

    public static func parseIPv4(_ dotted: String) -> UInt32? {
        var addr = in_addr()
        guard dotted.withCString({ inet_pton(AF_INET, $0, &addr) }) == 1 else {
            return nil
        }
        return addr.s_addr
    }

    public static func ipv4String(from networkOrder: UInt32) -> String {
        var addr = in_addr(s_addr: networkOrder)
        var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        guard inet_ntop(AF_INET, &addr, &buf, socklen_t(INET_ADDRSTRLEN)) != nil else {
            return ""
        }
        return String(cString: buf)
    }

    public static func active(preferWiredLan: Bool = true) -> [LocalLAN] {
        var ptr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ptr) == 0, let first = ptr else { return [] }
        defer { freeifaddrs(first) }
        var result: [LocalLAN] = []
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let iface = entry.pointee
            let name = String(cString: iface.ifa_name)
            guard name.hasPrefix("en"),
                  iface.ifa_flags & UInt32(IFF_UP) != 0,
                  iface.ifa_flags & UInt32(IFF_BROADCAST) != 0,
                  let ip = iface.ifa_addr,
                  Int32(ip.pointee.sa_family) == AF_INET,
                  let mask = iface.ifa_netmask else { continue }
            let a = UnsafeRawPointer(ip).assumingMemoryBound(to: sockaddr_in.self).pointee.sin_addr.s_addr
            let m = UnsafeRawPointer(mask).assumingMemoryBound(to: sockaddr_in.self).pointee.sin_addr.s_addr
            if Self.isPrivate(a) && m != 0 && m != UInt32.max {
                result.append(LocalLAN(name: name, address: a, mask: m))
            }
        }
        if preferWiredLan {
            // Secondary USB/Thunderbolt Ethernet adapters typically appear as en1+ while Wi-Fi is en0 on laptops;
            // keep deterministic ordering so interface diffing remains stable.
            result.sort { lhs, rhs in
                let lhsWifi = lhs.name == "en0"
                let rhsWifi = rhs.name == "en0"
                if lhsWifi != rhsWifi { return !lhsWifi }
                return lhs.name < rhs.name
            }
        }
        return result
    }

    private func endpoint(_ addr: UInt32, _ port: UInt16) -> sockaddr_in {
        var v = sockaddr_in()
        v.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        v.sin_family = sa_family_t(AF_INET)
        v.sin_addr.s_addr = addr
        v.sin_port = port.bigEndian
        return v
    }

    /// Sends one short UDP broadcast probe while disconnected.
    /// Replies provide a candidate LAN peer IP only; mTLS handshake still verifies identity.
    public func discover(port: UInt16 = 24802, timeoutSeconds: TimeInterval = 1.0) -> String? {
        let fd = Darwin.socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }

        var yes: Int32 = 1
        var index = if_nametoindex(name)
        let intSize = socklen_t(MemoryLayout<Int32>.size)
        guard index != 0,
              setsockopt(fd, IPPROTO_IP, IP_BOUND_IF, &index, intSize) == 0,
              setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, intSize) == 0 else {
            return nil
        }

        var local = endpoint(address, 0)
        var target = endpoint(broadcast, port)
        let length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafePointer(to: &local) {
            Darwin.bind(fd, UnsafeRawPointer($0).assumingMemoryBound(to: sockaddr.self), length)
        }
        guard bound == 0 else { return nil }

        let id = UUID().uuidString.lowercased()
        let request = DiscoveryPacket.makeRequest(id: id)
        let sent = withUnsafePointer(to: &target) { dest in
            request.withUnsafeBytes { buf in
                Darwin.sendto(
                    fd,
                    buf.baseAddress,
                    buf.count,
                    0,
                    UnsafeRawPointer(dest).assumingMemoryBound(to: sockaddr.self),
                    length
                )
            }
        }
        guard sent == request.count else { return nil }

        var poller = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let until = ProcessInfo.processInfo.systemUptime + timeoutSeconds
        while true {
            let left = until - ProcessInfo.processInfo.systemUptime
            guard left > 0,
                  poll(&poller, 1, Int32(left * 1000)) > 0,
                  poller.revents & Int16(POLLIN) != 0 else {
                return nil
            }
            var from = sockaddr_in()
            var size = length
            var bytes = [UInt8](repeating: 0, count: 64)
            let n = withUnsafeMutablePointer(to: &from) { src in
                bytes.withUnsafeMutableBytes { buf in
                    Darwin.recvfrom(
                        fd,
                        buf.baseAddress,
                        buf.count,
                        MSG_DONTWAIT,
                        UnsafeMutableRawPointer(src).assumingMemoryBound(to: sockaddr.self),
                        &size
                    )
                }
            }
            if n > 0,
               DiscoveryPacket.isValidReply(Data(bytes.prefix(n)), expectedId: id),
               from.sin_port == target.sin_port,
               allows(from.sin_addr.s_addr) {
                return Self.ipv4String(from: from.sin_addr.s_addr)
            }
        }
    }
}

public enum DeskflowConfigError: Error, Equatable, Sendable {
    case missingTLSRequirement
    case missingRemoteHostKey
}

public enum DeskflowConfigPatcher {
    public static var defaultConfigURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Deskflow/Deskflow.conf")
    }

    public static func resolveConfigURL(customPath: String) -> URL {
        let trimmed = customPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return defaultConfigURL
        }
        let expanded = (trimmed as NSString).expandingTildeInPath
        return URL(fileURLWithPath: expanded)
    }

    public static func patch(content: String, host: String) throws -> (updated: String, changed: Bool) {
        let lineEnding = content.contains("\r\n") ? "\r\n" : "\n"
        var lines = content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")

        let trimmedLines = lines.map { $0.trimmingCharacters(in: .whitespaces) }
        guard trimmedLines.contains("tlsEnabled=true"),
              trimmedLines.contains("checkPeerFingerprints=true") else {
            throw DeskflowConfigError.missingTLSRequirement
        }

        guard let index = trimmedLines.firstIndex(where: { $0.hasPrefix("remoteHost=") }) else {
            throw DeskflowConfigError.missingRemoteHostKey
        }

        let desired = "remoteHost=\(host)"
        if trimmedLines[index] == desired {
            return (content, false)
        }
        lines[index] = desired
        return (lines.joined(separator: lineEnding), true)
    }

    public static func update(host: String, in url: URL, beforeWrite: () -> Void) throws {
        let content = try String(contentsOf: url, encoding: .utf8)
        let result = try patch(content: content, host: host)
        guard result.changed else { return }
        beforeWrite()
        try result.updated.write(to: url, atomically: true, encoding: .utf8)
    }
}
