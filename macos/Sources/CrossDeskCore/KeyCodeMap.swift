import Foundation

/// Modifier bitmask matching CrossDesk v2.0 wire protocol (`EnterMac.modifiers`):
/// bit0=Shift, bit1=Ctrl, bit2=Alt(Option), bit3=Super(Command), bit4=CapsLock.
public struct KvmModifierBit: OptionSet, Hashable, Sendable {
    public let rawValue: UInt16

    public init(rawValue: UInt16) {
        self.rawValue = rawValue
    }

    public static let shift    = KvmModifierBit(rawValue: 1 << 0)
    public static let control  = KvmModifierBit(rawValue: 1 << 1)
    public static let option   = KvmModifierBit(rawValue: 1 << 2)
    public static let command  = KvmModifierBit(rawValue: 1 << 3)
    public static let capsLock = KvmModifierBit(rawValue: 1 << 4)
}

/// Pure-Swift PS/2 Set 1 (`scanCode`, `extended`) -> macOS virtual key code (`CGKeyCode` / `kVK_*`) mapper.
/// Verified against Apple HIToolbox `<HIToolbox/Events.h>` so it runs and unit-tests without AppKit/Carbon.
public enum KeyCodeMap {
    // MARK: - Apple macOS Virtual Key Codes (HIToolbox/Events.h)
    public static let kVK_ANSI_A: UInt16              = 0x00
    public static let kVK_ANSI_S: UInt16              = 0x01
    public static let kVK_ANSI_D: UInt16              = 0x02
    public static let kVK_ANSI_F: UInt16              = 0x03
    public static let kVK_ANSI_H: UInt16              = 0x04
    public static let kVK_ANSI_G: UInt16              = 0x05
    public static let kVK_ANSI_Z: UInt16              = 0x06
    public static let kVK_ANSI_X: UInt16              = 0x07
    public static let kVK_ANSI_C: UInt16              = 0x08
    public static let kVK_ANSI_V: UInt16              = 0x09
    public static let kVK_ISO_Section: UInt16         = 0x0A
    public static let kVK_ANSI_B: UInt16              = 0x0B
    public static let kVK_ANSI_Q: UInt16              = 0x0C
    public static let kVK_ANSI_W: UInt16              = 0x0D
    public static let kVK_ANSI_E: UInt16              = 0x0E
    public static let kVK_ANSI_R: UInt16              = 0x0F
    public static let kVK_ANSI_Y: UInt16              = 0x10
    public static let kVK_ANSI_T: UInt16              = 0x11
    public static let kVK_ANSI_1: UInt16              = 0x12
    public static let kVK_ANSI_2: UInt16              = 0x13
    public static let kVK_ANSI_3: UInt16              = 0x14
    public static let kVK_ANSI_4: UInt16              = 0x15
    public static let kVK_ANSI_6: UInt16              = 0x16
    public static let kVK_ANSI_5: UInt16              = 0x17
    public static let kVK_ANSI_Equal: UInt16          = 0x18
    public static let kVK_ANSI_9: UInt16              = 0x19
    public static let kVK_ANSI_7: UInt16              = 0x1A
    public static let kVK_ANSI_Minus: UInt16          = 0x1B
    public static let kVK_ANSI_8: UInt16              = 0x1C
    public static let kVK_ANSI_0: UInt16              = 0x1D
    public static let kVK_ANSI_RightBracket: UInt16   = 0x1E
    public static let kVK_ANSI_O: UInt16              = 0x1F
    public static let kVK_ANSI_U: UInt16              = 0x20
    public static let kVK_ANSI_LeftBracket: UInt16    = 0x21
    public static let kVK_ANSI_I: UInt16              = 0x22
    public static let kVK_ANSI_P: UInt16              = 0x23
    public static let kVK_Return: UInt16              = 0x24
    public static let kVK_ANSI_L: UInt16              = 0x25
    public static let kVK_ANSI_J: UInt16              = 0x26
    public static let kVK_ANSI_Quote: UInt16          = 0x27
    public static let kVK_ANSI_K: UInt16              = 0x28
    public static let kVK_ANSI_Semicolon: UInt16      = 0x29
    public static let kVK_ANSI_Backslash: UInt16      = 0x2A
    public static let kVK_ANSI_Comma: UInt16          = 0x2B
    public static let kVK_ANSI_Slash: UInt16          = 0x2C
    public static let kVK_ANSI_N: UInt16              = 0x2D
    public static let kVK_ANSI_M: UInt16              = 0x2E
    public static let kVK_ANSI_Period: UInt16         = 0x2F
    public static let kVK_Tab: UInt16                 = 0x30
    public static let kVK_Space: UInt16               = 0x31
    public static let kVK_ANSI_Grave: UInt16          = 0x32
    public static let kVK_Delete: UInt16              = 0x33
    public static let kVK_Escape: UInt16              = 0x35
    public static let kVK_RightCommand: UInt16        = 0x36
    public static let kVK_Command: UInt16             = 0x37
    public static let kVK_Shift: UInt16               = 0x38
    public static let kVK_CapsLock: UInt16            = 0x39
    public static let kVK_Option: UInt16              = 0x3A
    public static let kVK_Control: UInt16             = 0x3B
    public static let kVK_RightShift: UInt16          = 0x3C
    public static let kVK_RightOption: UInt16         = 0x3D
    public static let kVK_RightControl: UInt16        = 0x3E
    public static let kVK_Function: UInt16            = 0x3F
    public static let kVK_F17: UInt16                 = 0x40
    public static let kVK_ANSI_KeypadDecimal: UInt16  = 0x41
    public static let kVK_ANSI_KeypadMultiply: UInt16 = 0x43
    public static let kVK_ANSI_KeypadPlus: UInt16     = 0x45
    public static let kVK_ANSI_KeypadClear: UInt16    = 0x47
    public static let kVK_VolumeUp: UInt16            = 0x48
    public static let kVK_VolumeDown: UInt16          = 0x49
    public static let kVK_Mute: UInt16                = 0x4A
    public static let kVK_ANSI_KeypadDivide: UInt16   = 0x4B
    public static let kVK_ANSI_KeypadEnter: UInt16    = 0x4C
    public static let kVK_ANSI_KeypadMinus: UInt16    = 0x4E
    public static let kVK_F18: UInt16                 = 0x4F
    public static let kVK_F19: UInt16                 = 0x50
    public static let kVK_ANSI_KeypadEquals: UInt16   = 0x51
    public static let kVK_ANSI_Keypad0: UInt16        = 0x52
    public static let kVK_ANSI_Keypad1: UInt16        = 0x53
    public static let kVK_ANSI_Keypad2: UInt16        = 0x54
    public static let kVK_ANSI_Keypad3: UInt16        = 0x55
    public static let kVK_ANSI_Keypad4: UInt16        = 0x56
    public static let kVK_ANSI_Keypad5: UInt16        = 0x57
    public static let kVK_ANSI_Keypad6: UInt16        = 0x58
    public static let kVK_ANSI_Keypad7: UInt16        = 0x59
    public static let kVK_F20: UInt16                 = 0x5A
    public static let kVK_ANSI_Keypad8: UInt16        = 0x5B
    public static let kVK_ANSI_Keypad9: UInt16        = 0x5C
    public static let kVK_JIS_Yen: UInt16             = 0x5D
    public static let kVK_JIS_Underscore: UInt16      = 0x5E
    public static let kVK_JIS_KeypadComma: UInt16     = 0x5F
    public static let kVK_F5: UInt16                  = 0x60
    public static let kVK_F6: UInt16                  = 0x61
    public static let kVK_F7: UInt16                  = 0x62
    public static let kVK_F3: UInt16                  = 0x63
    public static let kVK_F8: UInt16                  = 0x64
    public static let kVK_F9: UInt16                  = 0x65
    public static let kVK_JIS_Eisu: UInt16            = 0x66
    public static let kVK_F11: UInt16                 = 0x67
    public static let kVK_JIS_Kana: UInt16            = 0x68
    public static let kVK_F13: UInt16                 = 0x69
    public static let kVK_F16: UInt16                 = 0x6A
    public static let kVK_F14: UInt16                 = 0x6B
    public static let kVK_F10: UInt16                 = 0x6D
    public static let kVK_ContextualMenu: UInt16      = 0x6E
    public static let kVK_F12: UInt16                 = 0x6F
    public static let kVK_F15: UInt16                 = 0x71
    public static let kVK_Help: UInt16                = 0x72
    public static let kVK_Home: UInt16                = 0x73
    public static let kVK_PageUp: UInt16              = 0x74
    public static let kVK_ForwardDelete: UInt16       = 0x75
    public static let kVK_F4: UInt16                  = 0x76
    public static let kVK_End: UInt16                 = 0x77
    public static let kVK_F2: UInt16                  = 0x78
    public static let kVK_PageDown: UInt16            = 0x79
    public static let kVK_F1: UInt16                  = 0x7A
    public static let kVK_LeftArrow: UInt16           = 0x7B
    public static let kVK_RightArrow: UInt16          = 0x7C
    public static let kVK_DownArrow: UInt16           = 0x7D
    public static let kVK_UpArrow: UInt16             = 0x7E

    /// Maps a Windows PS/2 Set 1 hardware scan code (`scanCode & 0xFF`) and `extended` flag
    /// to a macOS virtual key code and optional modifier bit.
    public static func mapKey(
        scanCode: UInt16,
        extended: Bool,
        swapCtrlCmd: Bool = false
    ) -> (keyCode: UInt16, modifierBit: KvmModifierBit?)? {
        let sc = scanCode & 0xFF

        if extended {
            switch sc {
            case 0x1C: return (kVK_ANSI_KeypadEnter, nil)
            case 0x1D:
                // Right Control (swaps to Right Command when swapCtrlCmd is enabled)
                return swapCtrlCmd ? (kVK_RightCommand, .command) : (kVK_RightControl, .control)
            case 0x20: return (kVK_Mute, nil)
            case 0x2E: return (kVK_VolumeDown, nil)
            case 0x30: return (kVK_VolumeUp, nil)
            case 0x35: return (kVK_ANSI_KeypadDivide, nil)
            case 0x36: return (kVK_RightShift, .shift)
            case 0x37: return (kVK_F13, nil) // PrintScreen -> F13
            case 0x38: return (kVK_RightOption, .option) // Right Alt / AltGr
            case 0x45: return (kVK_ANSI_KeypadClear, nil) // NumLock
            case 0x47: return (kVK_Home, nil)
            case 0x48: return (kVK_UpArrow, nil)
            case 0x49: return (kVK_PageUp, nil)
            case 0x4B: return (kVK_LeftArrow, nil)
            case 0x4D: return (kVK_RightArrow, nil)
            case 0x4F: return (kVK_End, nil)
            case 0x50: return (kVK_DownArrow, nil)
            case 0x51: return (kVK_PageDown, nil)
            case 0x52: return (kVK_Help, nil) // Insert -> Help
            case 0x53: return (kVK_ForwardDelete, nil)
            case 0x5B:
                // Left Super / Win (swaps to Left Control when swapCtrlCmd is enabled)
                return swapCtrlCmd ? (kVK_Control, .control) : (kVK_Command, .command)
            case 0x5C:
                // Right Super / Win (swaps to Right Control when swapCtrlCmd is enabled)
                return swapCtrlCmd ? (kVK_RightControl, .control) : (kVK_RightCommand, .command)
            case 0x5D: return (kVK_ContextualMenu, nil) // Apps / Menu
            default:
                return nil
            }
        }

        switch sc {
        case 0x01: return (kVK_Escape, nil)
        case 0x02: return (kVK_ANSI_1, nil)
        case 0x03: return (kVK_ANSI_2, nil)
        case 0x04: return (kVK_ANSI_3, nil)
        case 0x05: return (kVK_ANSI_4, nil)
        case 0x06: return (kVK_ANSI_5, nil)
        case 0x07: return (kVK_ANSI_6, nil)
        case 0x08: return (kVK_ANSI_7, nil)
        case 0x09: return (kVK_ANSI_8, nil)
        case 0x0A: return (kVK_ANSI_9, nil)
        case 0x0B: return (kVK_ANSI_0, nil)
        case 0x0C: return (kVK_ANSI_Minus, nil)
        case 0x0D: return (kVK_ANSI_Equal, nil)
        case 0x0E: return (kVK_Delete, nil) // Backspace
        case 0x0F: return (kVK_Tab, nil)
        case 0x10: return (kVK_ANSI_Q, nil)
        case 0x11: return (kVK_ANSI_W, nil)
        case 0x12: return (kVK_ANSI_E, nil)
        case 0x13: return (kVK_ANSI_R, nil)
        case 0x14: return (kVK_ANSI_T, nil)
        case 0x15: return (kVK_ANSI_Y, nil)
        case 0x16: return (kVK_ANSI_U, nil)
        case 0x17: return (kVK_ANSI_I, nil)
        case 0x18: return (kVK_ANSI_O, nil)
        case 0x19: return (kVK_ANSI_P, nil)
        case 0x1A: return (kVK_ANSI_LeftBracket, nil)
        case 0x1B: return (kVK_ANSI_RightBracket, nil)
        case 0x1C: return (kVK_Return, nil)
        case 0x1D:
            // Left Control (swaps to Left Command when swapCtrlCmd is enabled)
            return swapCtrlCmd ? (kVK_Command, .command) : (kVK_Control, .control)
        case 0x1E: return (kVK_ANSI_A, nil)
        case 0x1F: return (kVK_ANSI_S, nil)
        case 0x20: return (kVK_ANSI_D, nil)
        case 0x21: return (kVK_ANSI_F, nil)
        case 0x22: return (kVK_ANSI_G, nil)
        case 0x23: return (kVK_ANSI_H, nil)
        case 0x24: return (kVK_ANSI_J, nil)
        case 0x25: return (kVK_ANSI_K, nil)
        case 0x26: return (kVK_ANSI_L, nil)
        case 0x27: return (kVK_ANSI_Semicolon, nil)
        case 0x28: return (kVK_ANSI_Quote, nil)
        case 0x29: return (kVK_ANSI_Grave, nil)
        case 0x2A: return (kVK_Shift, .shift)
        case 0x2B: return (kVK_ANSI_Backslash, nil)
        case 0x2C: return (kVK_ANSI_Z, nil)
        case 0x2D: return (kVK_ANSI_X, nil)
        case 0x2E: return (kVK_ANSI_C, nil)
        case 0x2F: return (kVK_ANSI_V, nil)
        case 0x30: return (kVK_ANSI_B, nil)
        case 0x31: return (kVK_ANSI_N, nil)
        case 0x32: return (kVK_ANSI_M, nil)
        case 0x33: return (kVK_ANSI_Comma, nil)
        case 0x34: return (kVK_ANSI_Period, nil)
        case 0x35: return (kVK_ANSI_Slash, nil)
        case 0x36: return (kVK_RightShift, .shift)
        case 0x37: return (kVK_ANSI_KeypadMultiply, nil)
        case 0x38: return (kVK_Option, .option) // Left Alt
        case 0x39: return (kVK_Space, nil)
        case 0x3A: return (kVK_CapsLock, .capsLock)
        case 0x3B: return (kVK_F1, nil)
        case 0x3C: return (kVK_F2, nil)
        case 0x3D: return (kVK_F3, nil)
        case 0x3E: return (kVK_F4, nil)
        case 0x3F: return (kVK_F5, nil)
        case 0x40: return (kVK_F6, nil)
        case 0x41: return (kVK_F7, nil)
        case 0x42: return (kVK_F8, nil)
        case 0x43: return (kVK_F9, nil)
        case 0x44: return (kVK_F10, nil)
        case 0x45: return (kVK_ANSI_KeypadClear, nil) // NumLock
        case 0x46: return (kVK_F14, nil) // ScrollLock -> F14
        case 0x47: return (kVK_ANSI_Keypad7, nil)
        case 0x48: return (kVK_ANSI_Keypad8, nil)
        case 0x49: return (kVK_ANSI_Keypad9, nil)
        case 0x4A: return (kVK_ANSI_KeypadMinus, nil)
        case 0x4B: return (kVK_ANSI_Keypad4, nil)
        case 0x4C: return (kVK_ANSI_Keypad5, nil)
        case 0x4D: return (kVK_ANSI_Keypad6, nil)
        case 0x4E: return (kVK_ANSI_KeypadPlus, nil)
        case 0x4F: return (kVK_ANSI_Keypad1, nil)
        case 0x50: return (kVK_ANSI_Keypad2, nil)
        case 0x51: return (kVK_ANSI_Keypad3, nil)
        case 0x52: return (kVK_ANSI_Keypad0, nil)
        case 0x53: return (kVK_ANSI_KeypadDecimal, nil)
        case 0x56: return (kVK_ISO_Section, nil)
        case 0x57: return (kVK_F11, nil)
        case 0x58: return (kVK_F12, nil)
        case 0x59: return (kVK_ANSI_KeypadEquals, nil)
        case 0x64: return (kVK_F13, nil)
        case 0x65: return (kVK_F14, nil)
        case 0x66: return (kVK_F15, nil)
        case 0x67: return (kVK_F16, nil)
        case 0x68: return (kVK_F17, nil)
        case 0x69: return (kVK_F18, nil)
        case 0x6A: return (kVK_F19, nil)
        case 0x6B: return (kVK_F20, nil)
        case 0x70: return (kVK_JIS_Kana, nil)
        case 0x73: return (kVK_JIS_Underscore, nil)
        case 0x7D: return (kVK_JIS_Yen, nil)
        case 0x7E: return (kVK_JIS_KeypadComma, nil)
        default:
            return nil
        }
    }

    /// Returns true if `keyCode` is one of the four directional arrow keys.
    public static func isArrowKey(_ keyCode: UInt16) -> Bool {
        keyCode >= kVK_LeftArrow && keyCode <= kVK_UpArrow
    }

    /// Returns true if `keyCode` belongs to the numeric keypad block.
    public static func isNumpadKey(_ keyCode: UInt16) -> Bool {
        switch keyCode {
        case kVK_ANSI_KeypadDecimal,
             kVK_ANSI_KeypadMultiply,
             kVK_ANSI_KeypadPlus,
             kVK_ANSI_KeypadClear,
             kVK_ANSI_KeypadDivide,
             kVK_ANSI_KeypadEnter,
             kVK_ANSI_KeypadMinus,
             kVK_ANSI_KeypadEquals,
             kVK_ANSI_Keypad0...kVK_ANSI_Keypad7,
             kVK_ANSI_Keypad8,
             kVK_ANSI_Keypad9,
             kVK_JIS_KeypadComma:
            return true
        default:
            return false
        }
    }

    /// Returns true if `keyCode` is a function or navigation cluster key requiring the secondary Fn flag.
    public static func isFunctionOrNavKey(_ keyCode: UInt16) -> Bool {
        switch keyCode {
        case kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6,
             kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
             kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
             kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown, kVK_ForwardDelete, kVK_Help:
            return true
        default:
            return false
        }
    }
}

/// Pure-Swift rectangle for unit-testable per-display edge clamping & return-to-Windows math.
public struct KvmDisplayRect: Equatable, Sendable {
    public let minX: Double
    public let minY: Double
    public let width: Double
    public let height: Double

    public var maxX: Double { minX + width }
    public var maxY: Double { minY + height }
    public var midX: Double { minX + width * 0.5 }
    public var midY: Double { minY + height * 0.5 }

    public init(minX: Double, minY: Double, width: Double, height: Double) {
        self.minX = minX
        self.minY = minY
        self.width = max(1, width)
        self.height = max(1, height)
    }
}

public enum ActiveMacDisplay: Equatable, Sendable {
    case builtIn
    case shared
}

public enum KvmCursorStepResult: Equatable, Sendable {
    case moved(x: Double, y: Double)
    case returnToWindows(exitEdge: UInt8, normY: UInt16)
}

/// Pure-Swift physical screen-by-screen edge topology calculations matching CrossDesk v2.0 Spec Section 3C.
public enum KvmEdgeTopology {
    public static func computeEntryPoint(
        entryEdge: UInt8,
        normY: UInt16,
        builtIn: KvmDisplayRect,
        shared: KvmDisplayRect?
    ) -> (display: ActiveMacDisplay, x: Double, y: Double) {
        let frac = Double(normY) / 65535.0
        switch entryEdge {
        case 1:
            if let sh = shared {
                let x = max(sh.minX, sh.maxX - 2.0)
                let y = min(max(sh.minY + frac * max(0, sh.height - 1.0), sh.minY), sh.maxY - 1.0)
                return (.shared, x, y)
            }
            // Fallback to built-in left edge if shared display is inactive.
            let x = min(builtIn.maxX - 1.0, builtIn.minX + 2.0)
            let y = min(max(builtIn.minY + frac * max(0, builtIn.height - 1.0), builtIn.minY), builtIn.maxY - 1.0)
            return (.builtIn, x, y)

        case 2:
            return (.builtIn, builtIn.midX, builtIn.midY)

        default:
            // entryEdge == 0: entered from Windows Primary right edge -> Mac Built-In left edge.
            let x = min(builtIn.maxX - 1.0, builtIn.minX + 2.0)
            let y = min(max(builtIn.minY + frac * max(0, builtIn.height - 1.0), builtIn.minY), builtIn.maxY - 1.0)
            return (.builtIn, x, y)
        }
    }

    public static func computeNormY(y: Double, in rect: KvmDisplayRect) -> UInt16 {
        let span = max(1.0, rect.height - 1.0)
        let frac = min(1.0, max(0.0, (y - rect.minY) / span))
        return UInt16((frac * 65535.0).rounded())
    }

    /// Evaluates one relative mouse motion step against the CURRENT active Mac display.
    /// - On `.builtIn`: crossing `minX` outside the corner guard returns to Windows (`exitEdge: 0`);
    ///   all other edges (including `maxX`) clamp cleanly inside `.builtIn` so the cursor NEVER teleports
    ///   across Windows onto the Shared Monitor.
    /// - On `.shared`: crossing `>= maxX` outside the corner guard returns to Windows (`exitEdge: 1`);
    ///   all other edges (including `minX`) clamp cleanly inside `.shared`.
    public static func stepCursor(
        activeDisplay: ActiveMacDisplay,
        currentX: Double,
        currentY: Double,
        dx: Double,
        dy: Double,
        bounds: KvmDisplayRect,
        cornerSize: Int
    ) -> KvmCursorStepResult {
        let rawX = currentX + dx
        let clampedY = min(max(currentY + dy, bounds.minY), bounds.maxY - 1.0)
        let guardPx = min(Double(max(0, cornerSize)), bounds.height * 0.4)
        let inCornerGuard = (clampedY < bounds.minY + guardPx) || (clampedY > (bounds.maxY - 1.0) - guardPx)

        switch activeDisplay {
        case .builtIn:
            if rawX < bounds.minX && !inCornerGuard {
                return .returnToWindows(exitEdge: 0, normY: computeNormY(y: clampedY, in: bounds))
            }
            let clampedX = min(max(rawX, bounds.minX), bounds.maxX - 1.0)
            return .moved(x: clampedX, y: clampedY)

        case .shared:
            if rawX >= bounds.maxX && !inCornerGuard {
                return .returnToWindows(exitEdge: 1, normY: computeNormY(y: clampedY, in: bounds))
            }
            let clampedX = min(max(rawX, bounds.minX), bounds.maxX - 1.0)
            return .moved(x: clampedX, y: clampedY)
        }
    }
}
