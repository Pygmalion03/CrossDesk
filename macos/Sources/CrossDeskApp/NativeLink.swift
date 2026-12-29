import Foundation
import CryptoKit
import Network
import Security
import CrossDeskCore

public struct PairingStatus: Equatable, Sendable {
    public let directoryURL: URL
    public let serverCertExists: Bool
    public let clientIdentityExists: Bool
    public let serverFingerprintSHA256: String?

    public var isReady: Bool {
        serverCertExists && clientIdentityExists
    }

    public static func demo() -> PairingStatus {
        PairingStatus(
            directoryURL: DeskProfileStore.defaultPairingDirectory,
            serverCertExists: true,
            clientIdentityExists: true,
            serverFingerprintSHA256: "4A:9F:2C:81:E7:04:B3:6D:18:55:92:CF:70:AE:3B:12"
        )
    }
}

final class NativeLink {
    let mix = PCMBuffer()
    var onControlCode: ((Int) -> Void)?
    var onJSONControl: ((Data) -> Void)?
    var onKvmEvent: ((KvmEvent) -> Void)?

    private let io = DispatchQueue(label: "dev.crossdesk.link", qos: .userInteractive)
    private var connection: NWConnection?
    private var cachedParams: NWParameters?
    private var cachedPairingDir: URL?
    private var parser = WireStreamParser()

    private(set) var ready = false
    private(set) var candidate: String?
    var customPairingDirectory: URL?

    var pairingDirectory: URL {
        customPairingDirectory ?? DeskProfileStore.defaultPairingDirectory
    }

    var verifiedHost: String? {
        ready ? candidate : nil
    }

    func inspectPairingStatus() -> PairingStatus {
        let dir = pairingDirectory
        let serverURL = dir.appendingPathComponent("CrossDeskServer.cer")
        let clientURL = dir.appendingPathComponent("CrossDeskClient.identity")
        let fm = FileManager.default
        let hasServer = fm.fileExists(atPath: serverURL.path)
        let hasClient = fm.fileExists(atPath: clientURL.path)
        var fingerprint: String?
        if hasServer, let der = try? Data(contentsOf: serverURL) {
            let digest = SHA256.hash(data: der)
            fingerprint = digest.prefix(16).map { String(format: "%02X", $0) }.joined(separator: ":")
        }
        return PairingStatus(
            directoryURL: dir,
            serverCertExists: hasServer,
            clientIdentityExists: hasClient,
            serverFingerprintSHA256: fingerprint
        )
    }

    func invalidateCachedTLSParameters() {
        cachedParams = nil
        cachedPairingDir = nil
    }

    private func parameters() throws -> NWParameters {
        let dir = pairingDirectory
        if let existing = cachedParams, cachedPairingDir == dir {
            return existing
        }

        let der = try Data(contentsOf: dir.appendingPathComponent("CrossDeskServer.cer"))
        let parts = try Data(contentsOf: dir.appendingPathComponent("CrossDeskClient.identity"))
            .split(separator: 10, maxSplits: 1)
        guard parts.count == 2 else { throw CocoaError(.fileReadCorruptFile) }

        let p12 = Data(parts[1])
        var options: [String: Any] = [
            kSecImportExportPassphrase as String: String(decoding: parts[0], as: UTF8.self)
        ]
        if #available(macOS 15.0, *) {
            options[kSecImportToMemoryOnly as String] = true
        }
        var list: CFArray?
        let code = SecPKCS12Import(p12 as CFData, options as CFDictionary, &list)
        guard code == errSecSuccess,
              let entries = list as? [[String: Any]],
              let item = entries.first?[kSecImportItemIdentity as String],
              let identity = sec_identity_create(item as! SecIdentity) else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(code))
        }

        let tls = NWProtocolTLS.Options()
        let opt = tls.securityProtocolOptions
        sec_protocol_options_set_min_tls_protocol_version(opt, .TLSv12)
        sec_protocol_options_set_local_identity(opt, identity)
        sec_protocol_options_set_verify_block(opt, { _, trust, complete in
            let t = sec_trust_copy_ref(trust).takeRetainedValue()
            guard let chain = SecTrustCopyCertificateChain(t) as? [SecCertificate],
                  let leaf = chain.first,
                  SecCertificateCopyData(leaf) as Data == der else {
                complete(false)
                return
            }
            SecTrustSetNetworkFetchAllowed(t, false)
            SecTrustSetAnchorCertificates(t, [leaf] as CFArray)
            SecTrustSetAnchorCertificatesOnly(t, true)
            SecTrustSetPolicies(t, SecPolicyCreateBasicX509())
            complete(SecTrustEvaluateWithError(t, nil))
        }, io)

        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.connectionTimeout = 5
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 10
        tcp.keepaliveInterval = 4
        tcp.keepaliveCount = 3

        let p = NWParameters(tls: tls, tcp: tcp)
        cachedParams = p
        cachedPairingDir = dir
        return p
    }

    func connect(to host: String, port: UInt16 = 24801) throws {
        guard connection == nil else { return }
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw CocoaError(.coderInvalidValue)
        }
        let params = try parameters()
        let c = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: params)
        connection = c
        candidate = host
        parser.reset()

        c.stateUpdateHandler = { [weak self, weak c] state in
            guard let self = self, let c = c else { return }
            switch state {
            case .ready:
                self.read(c)
            case .failed, .waiting, .cancelled:
                self.disconnected(c)
            default:
                break
            }
        }
        c.start(queue: io)
    }

    private func disconnected(_ c: NWConnection) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.connection === c else { return }
            self.close()
            self.onControlCode?(-4)
        }
    }

    private func read(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] chunk, _, _, _ in
            guard let self = self else { return }
            guard let chunk = chunk, !chunk.isEmpty else {
                self.disconnected(c)
                return
            }
            do {
                let frames = try self.parser.append(chunk)
                for frame in frames {
                    switch frame {
                    case .pcm(let pcmData):
                        self.mix.send(pcmData)
                    case .audioStreamStarted:
                        self.mix.clear()
                        DispatchQueue.main.async {
                            guard self.connection === c else { return }
                            self.onControlCode?(0)
                        }
                    case .controlCode(let code):
                        if code != -5 {
                            DispatchQueue.main.async {
                                guard self.connection === c else { return }
                                if code == -3 { self.ready = true }
                                self.onControlCode?(Int(code))
                            }
                        }
                    case .jsonControl(let jsonData):
                        DispatchQueue.main.async {
                            guard self.connection === c else { return }
                            self.onJSONControl?(jsonData)
                        }
                    case .kvmEvent(let payload):
                        if let event = try? KvmEvent.decode(from: payload) {
                            DispatchQueue.main.async {
                                guard self.connection === c else { return }
                                self.onKvmEvent?(event)
                            }
                        }
                    }
                }
                self.read(c)
            } catch {
                self.disconnected(c)
            }
        }
    }

    func sendCommand(_ command: WireOutboundCommand) {
        guard ready, let data = try? command.encode() else { return }
        sendBytes(data)
    }

    func sendBytes(_ data: Data) {
        guard ready, let c = connection else { return }
        c.send(content: data, completion: .contentProcessed { [weak self] err in
            if err != nil {
                self?.disconnected(c)
            }
        })
    }

    func close() {
        let c = connection
        connection = nil
        candidate = nil
        ready = false
        c?.stateUpdateHandler = nil
        c?.cancel()
        io.async { [weak self] in
            self?.parser.reset()
        }
    }
}
