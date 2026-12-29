import AppKit
import CoreGraphics
import CrossDeskCore

public struct MacDisplayInfo: Identifiable, Equatable, Hashable, Sendable {
    public let id: CGDirectDisplayID
    public let vendorId: UInt32
    public let modelId: UInt32
    public let name: String
    public let logicalWidth: Int
    public let logicalHeight: Int
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let isBuiltIn: Bool
    public let isActive: Bool
    public let isMain: Bool

    public var resolutionSummary: String {
        "\(logicalWidth)x\(logicalHeight)"
    }

    public var hardwareTag: String {
        String(format: "0x%04X:0x%04X", vendorId, modelId)
    }
}

enum DisplayManager {
    private static let rememberedDisplayKey = "crossdesk.rememberedSharedDisplayID"

    static var rememberedDisplayID: CGDirectDisplayID {
        get { CGDirectDisplayID(UserDefaults.standard.integer(forKey: rememberedDisplayKey)) }
        set { UserDefaults.standard.set(Int(newValue), forKey: rememberedDisplayKey) }
    }

    static func listMacDisplays() -> [MacDisplayInfo] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &count)

        var screenByID: [CGDirectDisplayID: NSScreen] = [:]
        for screen in NSScreen.screens {
            if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                screenByID[CGDirectDisplayID(num.uint32Value)] = screen
            }
        }

        let mainID = CGMainDisplayID()
        return ids.prefix(Int(count)).map { id in
            let vendor = CGDisplayVendorNumber(id)
            let model = CGDisplayModelNumber(id)
            let builtIn = CGDisplayIsBuiltin(id) != 0
            let active = CGDisplayIsActive(id) != 0
            let bounds = CGDisplayBounds(id)
            let mode = CGDisplayCopyDisplayMode(id)
            let localizedName: String
            if let screen = screenByID[id], !screen.localizedName.isEmpty {
                localizedName = screen.localizedName
            } else if builtIn {
                localizedName = "Built-in Display"
            } else {
                localizedName = String(format: "External Display (%04X:%04X)", vendor, model)
            }
            return MacDisplayInfo(
                id: id,
                vendorId: vendor,
                modelId: model,
                name: localizedName,
                logicalWidth: Int(bounds.width),
                logicalHeight: Int(bounds.height),
                pixelWidth: mode?.pixelWidth ?? Int(bounds.width),
                pixelHeight: mode?.pixelHeight ?? Int(bounds.height),
                isBuiltIn: builtIn,
                isActive: active,
                isMain: id == mainID
            )
        }
    }

    static func demoDisplays() -> [MacDisplayInfo] {
        [
            MacDisplayInfo(
                id: 1,
                vendorId: 0x0610,
                modelId: 0xA050,
                name: "MacBook",
                logicalWidth: 1440,
                logicalHeight: 900,
                pixelWidth: 2880,
                pixelHeight: 1800,
                isBuiltIn: true,
                isActive: true,
                isMain: true
            ),
            MacDisplayInfo(
                id: 2,
                vendorId: 0x4C44,
                modelId: 0x2701,
                name: "Studio 27\" QHD",
                logicalWidth: 2560,
                logicalHeight: 1440,
                pixelWidth: 2560,
                pixelHeight: 1440,
                isBuiltIn: false,
                isActive: true,
                isMain: false
            )
        ]
    }

    static func resolveSharedDisplay(config: SharedMonitorConfig) -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &count)
        let online = Array(ids.prefix(Int(count)))
        let remembered = rememberedDisplayID
        let candidates = remembered != 0 && !online.contains(remembered) ? online + [remembered] : online

        // 1. Exact vendor + model match
        if config.macVendorId != 0 && config.macModelId != 0 {
            if let exact = candidates.first(where: {
                $0 != 0 &&
                CGDisplayVendorNumber($0) == config.macVendorId &&
                CGDisplayModelNumber($0) == config.macModelId
            }) {
                return exact
            }
        }

        // 2. Display name match on non-built-in displays
        let matchText = config.macDisplayNameMatch.trimmingCharacters(in: .whitespacesAndNewlines)
        if !matchText.isEmpty {
            let infos = listMacDisplays()
            if let byName = infos.first(where: {
                !$0.isBuiltIn && $0.name.localizedCaseInsensitiveContains(matchText)
            }) {
                return byName.id
            }
        }

        // 3. Fallback: single non-built-in external display
        let externals = online.filter { $0 != 0 && CGDisplayIsBuiltin($0) == 0 }
        if externals.count == 1 {
            return externals[0]
        }
        if remembered != 0 && CGDisplayIsBuiltin(remembered) == 0 {
            return remembered
        }
        return nil
    }

    static func isSharedExtended(config: SharedMonitorConfig) -> Bool {
        resolveSharedDisplay(config: config).map {
            CGDisplayIsActive($0) != 0 && CGDisplayIsInMirrorSet($0) == 0
        } ?? false
    }

    static func setSharedDisplayEnabled(
        _ on: Bool,
        config: SharedMonitorConfig,
        l10n: L10n,
        completion: @escaping (String?) -> Void
    ) {
        let main = CGMainDisplayID()
        guard CGDisplayIsBuiltin(main) != 0 else {
            completion(l10n.errMacMainNotBuiltIn)
            return
        }
        guard let id = resolveSharedDisplay(config: config) else {
            completion(l10n.errSharedDisplayNotFound)
            return
        }
        rememberedDisplayID = id
        let originalMode = CGDisplayCopyDisplayMode(main)

        if (CGDisplayIsActive(id) != 0) != on {
            typealias ToggleFn = @convention(c) (CGDisplayConfigRef, UInt32, Bool) -> Int32
            var cfg: CGDisplayConfigRef?
            guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGSConfigureDisplayEnabled"),
                  CGBeginDisplayConfiguration(&cfg) == .success,
                  let configRef = cfg else {
                completion(l10n.errMacDisplayInit)
                return
            }
            guard unsafeBitCast(sym, to: ToggleFn.self)(configRef, id, on) == 0 else {
                CGCancelDisplayConfiguration(configRef)
                completion(l10n.errMacDisplayToggle)
                return
            }
            guard CGCompleteDisplayConfiguration(configRef, .forSession) == .success else {
                completion(l10n.errMacDisplayApply)
                return
            }
        }

        let sharedOnRightInDual = config.positionInDualMode.lowercased() == "right"

        func verify(_ remaining: Int) {
            if (CGDisplayIsActive(id) != 0) != on {
                if remaining > 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { verify(remaining - 1) }
                } else {
                    completion(l10n.errMacDisplayTimeout)
                }
                return
            }

            // Preserve built-in logical scaling when macOS toggles single/dual screen mode.
            if let mode = originalMode,
               CGDisplayBounds(main).width != CGFloat(mode.width),
               let choices = CGDisplayCopyAllDisplayModes(main, nil) as? [CGDisplayMode],
               let match = choices.first(where: { $0.width == mode.width && $0.pixelWidth == mode.pixelWidth }) {
                CGDisplaySetDisplayMode(main, match, nil)
            }

            if on {
                // Windows sits physically between the shared monitor and MacBook.
                // When shared monitor is physically on the left of Windows, Windows's left edge
                // wraps to Mac's right virtual edge, so the shared monitor sits at +mainWidth.
                // When shared monitor is physically on the right of Windows, it sits at -sharedWidth.
                let targetX: Int32 = sharedOnRightInDual
                    ? -Int32(CGDisplayBounds(id).width)
                    : Int32(CGDisplayBounds(main).width)

                if CGDisplayBounds(id).minX != CGFloat(targetX) || CGDisplayBounds(id).minY != 0 {
                    var cfg: CGDisplayConfigRef?
                    if CGBeginDisplayConfiguration(&cfg) == .success, let configRef = cfg {
                        if CGConfigureDisplayOrigin(configRef, id, targetX, 0) == .success {
                            CGCompleteDisplayConfiguration(configRef, .forSession)
                        } else {
                            CGCancelDisplayConfiguration(configRef)
                        }
                    }
                }
            }

            let expectedX: CGFloat = sharedOnRightInDual
                ? -CGDisplayBounds(id).width
                : CGDisplayBounds(main).width
            let ok = on
                ? (isSharedExtended(config: config) && CGDisplayBounds(id).minX == expectedX)
                : (CGDisplayIsActive(id) == 0)
            completion(ok ? nil : l10n.errMacDisplayOrigin)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { verify(15) }
    }
}
