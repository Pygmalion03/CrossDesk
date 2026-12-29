import Foundation
import Testing
@testable import CrossDeskCore

@Suite("KeyCodeMap & EdgeTopology")
struct KeyCodeMapTests {
    @Test("All 26 letters and 10 digits map to exact macOS kVK virtual key codes")
    func lettersAndDigitsMapping() throws {
        let letters: [(UInt16, UInt16)] = [
            (0x1E, KeyCodeMap.kVK_ANSI_A),
            (0x30, KeyCodeMap.kVK_ANSI_B),
            (0x2E, KeyCodeMap.kVK_ANSI_C),
            (0x20, KeyCodeMap.kVK_ANSI_D),
            (0x12, KeyCodeMap.kVK_ANSI_E),
            (0x21, KeyCodeMap.kVK_ANSI_F),
            (0x22, KeyCodeMap.kVK_ANSI_G),
            (0x23, KeyCodeMap.kVK_ANSI_H),
            (0x17, KeyCodeMap.kVK_ANSI_I),
            (0x24, KeyCodeMap.kVK_ANSI_J),
            (0x25, KeyCodeMap.kVK_ANSI_K),
            (0x26, KeyCodeMap.kVK_ANSI_L),
            (0x32, KeyCodeMap.kVK_ANSI_M),
            (0x31, KeyCodeMap.kVK_ANSI_N),
            (0x18, KeyCodeMap.kVK_ANSI_O),
            (0x19, KeyCodeMap.kVK_ANSI_P),
            (0x10, KeyCodeMap.kVK_ANSI_Q),
            (0x13, KeyCodeMap.kVK_ANSI_R),
            (0x1F, KeyCodeMap.kVK_ANSI_S),
            (0x14, KeyCodeMap.kVK_ANSI_T),
            (0x16, KeyCodeMap.kVK_ANSI_U),
            (0x2F, KeyCodeMap.kVK_ANSI_V),
            (0x11, KeyCodeMap.kVK_ANSI_W),
            (0x2D, KeyCodeMap.kVK_ANSI_X),
            (0x15, KeyCodeMap.kVK_ANSI_Y),
            (0x2C, KeyCodeMap.kVK_ANSI_Z)
        ]
        for (sc, expected) in letters {
            let mapped = try #require(KeyCodeMap.mapKey(scanCode: sc, extended: false))
            #expect(mapped.keyCode == expected)
            #expect(mapped.modifierBit == nil)
        }

        let digits: [(UInt16, UInt16)] = [
            (0x02, KeyCodeMap.kVK_ANSI_1),
            (0x03, KeyCodeMap.kVK_ANSI_2),
            (0x04, KeyCodeMap.kVK_ANSI_3),
            (0x05, KeyCodeMap.kVK_ANSI_4),
            (0x06, KeyCodeMap.kVK_ANSI_5),
            (0x07, KeyCodeMap.kVK_ANSI_6),
            (0x08, KeyCodeMap.kVK_ANSI_7),
            (0x09, KeyCodeMap.kVK_ANSI_8),
            (0x0A, KeyCodeMap.kVK_ANSI_9),
            (0x0B, KeyCodeMap.kVK_ANSI_0)
        ]
        for (sc, expected) in digits {
            let mapped = try #require(KeyCodeMap.mapKey(scanCode: sc, extended: false))
            #expect(mapped.keyCode == expected)
            #expect(mapped.modifierBit == nil)
        }
    }

    @Test("Punctuation, control keys, F1-F12, numpad, and extended arrows/delete map accurately")
    func controlFunctionNumpadAndExtendedKeys() throws {
        // Core control & punctuation keys
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x01, extended: false)).keyCode == KeyCodeMap.kVK_Escape)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x0E, extended: false)).keyCode == KeyCodeMap.kVK_Delete)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x0F, extended: false)).keyCode == KeyCodeMap.kVK_Tab)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x1C, extended: false)).keyCode == KeyCodeMap.kVK_Return)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x39, extended: false)).keyCode == KeyCodeMap.kVK_Space)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x0C, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Minus)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x0D, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Equal)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x1A, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_LeftBracket)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x1B, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_RightBracket)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x27, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Semicolon)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x28, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Quote)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x29, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Grave)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x2B, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Backslash)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x33, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Comma)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x34, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Period)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x35, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Slash)

        // Function keys F1-F12
        let fKeys: [(UInt16, UInt16)] = [
            (0x3B, KeyCodeMap.kVK_F1), (0x3C, KeyCodeMap.kVK_F2),
            (0x3D, KeyCodeMap.kVK_F3), (0x3E, KeyCodeMap.kVK_F4),
            (0x3F, KeyCodeMap.kVK_F5), (0x40, KeyCodeMap.kVK_F6),
            (0x41, KeyCodeMap.kVK_F7), (0x42, KeyCodeMap.kVK_F8),
            (0x43, KeyCodeMap.kVK_F9), (0x44, KeyCodeMap.kVK_F10),
            (0x57, KeyCodeMap.kVK_F11), (0x58, KeyCodeMap.kVK_F12)
        ]
        for (sc, expected) in fKeys {
            let mapped = try #require(KeyCodeMap.mapKey(scanCode: sc, extended: false))
            #expect(mapped.keyCode == expected)
            #expect(KeyCodeMap.isFunctionOrNavKey(mapped.keyCode))
        }

        // Extended arrows & nav keys vs non-extended numpad sharing same scan codes
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x48, extended: true)).keyCode == KeyCodeMap.kVK_UpArrow)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x48, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Keypad8)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x50, extended: true)).keyCode == KeyCodeMap.kVK_DownArrow)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x50, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Keypad2)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x4B, extended: true)).keyCode == KeyCodeMap.kVK_LeftArrow)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x4B, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Keypad4)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x4D, extended: true)).keyCode == KeyCodeMap.kVK_RightArrow)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x4D, extended: false)).keyCode == KeyCodeMap.kVK_ANSI_Keypad6)

        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x47, extended: true)).keyCode == KeyCodeMap.kVK_Home)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x4F, extended: true)).keyCode == KeyCodeMap.kVK_End)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x49, extended: true)).keyCode == KeyCodeMap.kVK_PageUp)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x51, extended: true)).keyCode == KeyCodeMap.kVK_PageDown)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x53, extended: true)).keyCode == KeyCodeMap.kVK_ForwardDelete)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x52, extended: true)).keyCode == KeyCodeMap.kVK_Help)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x1C, extended: true)).keyCode == KeyCodeMap.kVK_ANSI_KeypadEnter)
        #expect(try #require(KeyCodeMap.mapKey(scanCode: 0x35, extended: true)).keyCode == KeyCodeMap.kVK_ANSI_KeypadDivide)

        #expect(KeyCodeMap.isArrowKey(KeyCodeMap.kVK_UpArrow))
        #expect(!KeyCodeMap.isArrowKey(KeyCodeMap.kVK_ANSI_A))
        #expect(KeyCodeMap.isNumpadKey(KeyCodeMap.kVK_ANSI_KeypadEnter))
        #expect(KeyCodeMap.isNumpadKey(KeyCodeMap.kVK_ANSI_Keypad0))
        #expect(KeyCodeMap.isFunctionOrNavKey(KeyCodeMap.kVK_ForwardDelete))
    }

    @Test("Modifier keys and swapCtrlCmd toggle map accurately for both left and right keys")
    func modifiersAndSwapCtrlCmd() throws {
        // Shifts, Alts, CapsLock unaffected by swapCtrlCmd
        let lShift = try #require(KeyCodeMap.mapKey(scanCode: 0x2A, extended: false, swapCtrlCmd: false))
        #expect(lShift.keyCode == KeyCodeMap.kVK_Shift && lShift.modifierBit == .shift)
        let rShift = try #require(KeyCodeMap.mapKey(scanCode: 0x36, extended: false, swapCtrlCmd: true))
        #expect(rShift.keyCode == KeyCodeMap.kVK_RightShift && rShift.modifierBit == .shift)
        let lAlt = try #require(KeyCodeMap.mapKey(scanCode: 0x38, extended: false, swapCtrlCmd: true))
        #expect(lAlt.keyCode == KeyCodeMap.kVK_Option && lAlt.modifierBit == .option)
        let rAlt = try #require(KeyCodeMap.mapKey(scanCode: 0x38, extended: true, swapCtrlCmd: true))
        #expect(rAlt.keyCode == KeyCodeMap.kVK_RightOption && rAlt.modifierBit == .option)
        let caps = try #require(KeyCodeMap.mapKey(scanCode: 0x3A, extended: false, swapCtrlCmd: false))
        #expect(caps.keyCode == KeyCodeMap.kVK_CapsLock && caps.modifierBit == .capsLock)

        // Default (swapCtrlCmd == false)
        let lCtrlDefault = try #require(KeyCodeMap.mapKey(scanCode: 0x1D, extended: false, swapCtrlCmd: false))
        #expect(lCtrlDefault.keyCode == KeyCodeMap.kVK_Control && lCtrlDefault.modifierBit == .control)
        let rCtrlDefault = try #require(KeyCodeMap.mapKey(scanCode: 0x1D, extended: true, swapCtrlCmd: false))
        #expect(rCtrlDefault.keyCode == KeyCodeMap.kVK_RightControl && rCtrlDefault.modifierBit == .control)
        let lWinDefault = try #require(KeyCodeMap.mapKey(scanCode: 0x5B, extended: true, swapCtrlCmd: false))
        #expect(lWinDefault.keyCode == KeyCodeMap.kVK_Command && lWinDefault.modifierBit == .command)
        let rWinDefault = try #require(KeyCodeMap.mapKey(scanCode: 0x5C, extended: true, swapCtrlCmd: false))
        #expect(rWinDefault.keyCode == KeyCodeMap.kVK_RightCommand && rWinDefault.modifierBit == .command)

        // Swapped (swapCtrlCmd == true)
        let lCtrlSwapped = try #require(KeyCodeMap.mapKey(scanCode: 0x1D, extended: false, swapCtrlCmd: true))
        #expect(lCtrlSwapped.keyCode == KeyCodeMap.kVK_Command && lCtrlSwapped.modifierBit == .command)
        let rCtrlSwapped = try #require(KeyCodeMap.mapKey(scanCode: 0x1D, extended: true, swapCtrlCmd: true))
        #expect(rCtrlSwapped.keyCode == KeyCodeMap.kVK_RightCommand && rCtrlSwapped.modifierBit == .command)
        let lWinSwapped = try #require(KeyCodeMap.mapKey(scanCode: 0x5B, extended: true, swapCtrlCmd: true))
        #expect(lWinSwapped.keyCode == KeyCodeMap.kVK_Control && lWinSwapped.modifierBit == .control)
        let rWinSwapped = try #require(KeyCodeMap.mapKey(scanCode: 0x5C, extended: true, swapCtrlCmd: true))
        #expect(rWinSwapped.keyCode == KeyCodeMap.kVK_RightControl && rWinSwapped.modifierBit == .control)
    }

    @Test("Per-display physical edge clamping prevents built-in right edge from jumping to shared monitor")
    func perDisplayEdgeTopologyAndCornerGuard() {
        // Daily 3-Screen Mac virtual layout: builtIn [0..1440, 0..900], shared [1440..4000, 0..1440]
        let builtIn = KvmDisplayRect(minX: 0, minY: 0, width: 1440, height: 900)
        let shared = KvmDisplayRect(minX: 1440, minY: 0, width: 2560, height: 1440)

        // 1. Entry edge 0 -> Mac built-in left edge
        let e0 = KvmEdgeTopology.computeEntryPoint(entryEdge: 0, normY: 32768, builtIn: builtIn, shared: shared)
        #expect(e0.display == .builtIn)
        #expect(e0.x == 2.0)
        #expect(abs(e0.y - 449.5) < 1.0)

        // 2. Entry edge 1 -> Mac shared right edge
        let e1 = KvmEdgeTopology.computeEntryPoint(entryEdge: 1, normY: 32768, builtIn: builtIn, shared: shared)
        #expect(e1.display == .shared)
        #expect(e1.x == 3998.0)
        #expect(abs(e1.y - 719.5) < 1.0)

        // 3. Entry edge 1 falls back to builtIn if shared monitor is inactive
        let e1Fallback = KvmEdgeTopology.computeEntryPoint(entryEdge: 1, normY: 0, builtIn: builtIn, shared: nil)
        #expect(e1Fallback.display == .builtIn)
        #expect(e1Fallback.x == 2.0)

        // 4. Entry edge 2 -> builtIn center
        let e2 = KvmEdgeTopology.computeEntryPoint(entryEdge: 2, normY: 0, builtIn: builtIn, shared: shared)
        #expect(e2.display == .builtIn && e2.x == 720.0 && e2.y == 450.0)

        // 5. On builtIn: pushing far right clamps cleanly at builtIn.maxX - 1 (NEVER teleports to shared!)
        let clampRight = KvmEdgeTopology.stepCursor(
            activeDisplay: .builtIn,
            currentX: 1435,
            currentY: 450,
            dx: 80,
            dy: 0,
            bounds: builtIn,
            cornerSize: 48
        )
        #expect(clampRight == .moved(x: 1439, y: 450))

        // 6. On builtIn: crossing left edge in middle returns to Windows (exitEdge 0)
        let exitBuiltIn = KvmEdgeTopology.stepCursor(
            activeDisplay: .builtIn,
            currentX: 2,
            currentY: 450,
            dx: -10,
            dy: 0,
            bounds: builtIn,
            cornerSize: 48
        )
        if case .returnToWindows(let edge, let normY) = exitBuiltIn {
            #expect(edge == 0)
            #expect(abs(Int(normY) - 32804) < 50)
        } else {
            Issue.record("Expected returnToWindows(exitEdge: 0)")
        }

        // 7. On builtIn: crossing left edge INSIDE top corner guard (y = 20 < 48) clamps instead of exiting
        let cornerGuarded = KvmEdgeTopology.stepCursor(
            activeDisplay: .builtIn,
            currentX: 2,
            currentY: 20,
            dx: -15,
            dy: 0,
            bounds: builtIn,
            cornerSize: 48
        )
        #expect(cornerGuarded == .moved(x: 0, y: 20))

        // 8. On shared: pushing far left clamps at shared.minX (NEVER jumps to builtIn!)
        let clampSharedLeft = KvmEdgeTopology.stepCursor(
            activeDisplay: .shared,
            currentX: 1445,
            currentY: 700,
            dx: -100,
            dy: 0,
            bounds: shared,
            cornerSize: 48
        )
        #expect(clampSharedLeft == .moved(x: 1440, y: 700))

        // 9. On shared: crossing right edge (>= shared.maxX) outside corner guard returns to Windows (exitEdge 1)
        let exitShared = KvmEdgeTopology.stepCursor(
            activeDisplay: .shared,
            currentX: 3995,
            currentY: 720,
            dx: 20,
            dy: 0,
            bounds: shared,
            cornerSize: 48
        )
        if case .returnToWindows(let edge, let normY) = exitShared {
            #expect(edge == 1)
            #expect(abs(Int(normY) - 32790) < 50)
        } else {
            Issue.record("Expected returnToWindows(exitEdge: 1)")
        }
    }
}
