import Foundation

/// Bilingual English / Simplified Chinese localization catalog for CrossDesk v2.0.
public struct L10n: Equatable, Sendable {
    public let isChinese: Bool

    public init(language: AppLanguage, preferredLanguages: [String] = Locale.preferredLanguages) {
        switch language {
        case .en:
            self.isChinese = false
        case .zh:
            self.isChinese = true
        case .auto:
            let first = preferredLanguages.first?.lowercased() ?? "en"
            self.isChinese = first.hasPrefix("zh")
        }
    }

    public init(isChinese: Bool) {
        self.isChinese = isChinese
    }

    // MARK: - Brand & Top Bar
    public var appName: String { "CrossDesk" }
    public var appTitleChinese: String { "跨屏桌面联动" }
    public var windowTitle: String { isChinese ? "CrossDesk 跨屏桌面联动" : "CrossDesk" }
    public var menuBarTitle: String { "CrossDesk" }
    public var menuBarTooltip: String {
        isChinese ? "CrossDesk · 多屏切换、统一音量与内置跨屏键鼠" : "CrossDesk · Multi-host displays, unified volume, and built-in KVM"
    }
    public var languageBadge: String { isChinese ? "EN" : "中文" }
    public var demoBadge: String { isChinese ? "演示模式" : "Demo" }
    public var setupButton: String { isChinese ? "硬件配置" : "Setup" }

    // MARK: - Accessibility Banner
    public var axTitle: String {
        isChinese ? "开启「辅助功能」即可启用内置跨屏键鼠" : "Enable Accessibility for Built-in KVM"
    }
    public var axBody: String {
        isChinese
            ? "点击右侧按钮后，将 Finder 中高亮的 CrossDesk 拖入辅助功能列表并打开开关。若系统未立即生效，点击「重启」即可。"
            : "Click Open Settings & Reveal, drag the highlighted CrossDesk app into Accessibility and turn it on. Click Restart if macOS requires a relaunch."
    }
    public var axButton: String { isChinese ? "打开设置并定位" : "Open Settings & Reveal" }
    public var restartAppButton: String { isChinese ? "重启 CrossDesk" : "Restart CrossDesk" }
    public var restartShortButton: String { isChinese ? "重启" : "Restart" }
    public var menuGrantAx: String {
        isChinese ? "开启辅助功能以启用内置跨屏键鼠…" : "Enable Accessibility for Built-in KVM…"
    }

    // MARK: - Topology & Desktop Modes
    public var deskModeHeading: String { isChinese ? "桌面拓扑与显示切换" : "Desk Topology" }
    public var dailyModeTitle: String { isChinese ? "日常三屏" : "Daily 3-Screen" }
    public var dualModeTitle: String { isChinese ? "Windows 双屏" : "Windows Dual-Screen" }
    public var macTag: String { "macOS" }
    public var winTag: String { "Windows" }
    public var primaryBadge: String { isChinese ? "主屏" : "Primary" }
    public var sharedBadge: String { isChinese ? "共享屏" : "Shared" }
    public var kvmBridgeLabel: String { isChinese ? "键鼠穿屏" : "Built-in KVM" }
    public var dualLinkLabel: String { isChinese ? "扩展双屏" : "Extended" }

    public func dailyModeSubtitle(shared: String, ddcInput: String) -> String {
        isChinese ? "\(shared) · \(ddcInput) 归 Mac" : "\(shared) · \(ddcInput) on Mac"
    }

    public func dualModeSubtitle(shared: String, ddcInput: String) -> String {
        isChinese ? "\(shared) · \(ddcInput) 归 Windows" : "\(shared) · \(ddcInput) on Windows"
    }

    public func layoutDailySummary(shared: String, ddcInput: String) -> String {
        isChinese ? "日常三屏 · \(shared) (\(ddcInput))" : "Daily 3-Screen · \(shared) (\(ddcInput))"
    }

    public func layoutDualSummary(shared: String, ddcInput: String) -> String {
        isChinese ? "Windows 双屏 · \(shared) (\(ddcInput))" : "Windows Dual-Screen · \(shared) (\(ddcInput))"
    }

    public var layoutChecking: String { isChinese ? "正在核对桌面" : "Checking layout" }
    public var layoutMismatch: String {
        isChinese ? "布局不一致，请点击目标模式重新同步" : "Layout out of sync, click a mode to resync"
    }
    public var switchingToDual: String { isChinese ? "正在切到 Windows 双屏…" : "Switching to Windows Dual-Screen…" }
    public var switchingToDaily: String { isChinese ? "正在恢复日常三屏…" : "Restoring Daily 3-Screen…" }
    public var switchTimeout: String { isChinese ? "切换超时，请重新选择模式" : "Mode switch timed out, please retry" }

    // MARK: - Unified Volume
    public var volumeHeading: String { isChinese ? "统一音量" : "Unified Volume" }
    public var volumeSyncToggle: String { isChinese ? "双机联动" : "Dual-Host Sync" }
    public var mutedLabel: String { isChinese ? "静音" : "Muted" }
    public var muteTooltip: String { isChinese ? "全部静音" : "Mute both hosts" }
    public var unmuteTooltip: String { isChinese ? "取消静音" : "Unmute both hosts" }
    public var volumeHintSyncOff: String {
        isChinese ? "音量同步已关闭 · 两台电脑各自独立调节" : "Dual-host volume sync is off · Each computer adjusts independently"
    }
    public var volumeHintWaitingPeer: String {
        isChinese ? "等待 Windows 连接后自动开启双向音量同步" : "Waiting for Windows peer to resume bidirectional volume sync"
    }
    public var volumeHintWinHeadphones: String {
        isChinese ? "Windows 正在使用耳机 · 已暂停跨机音量同步" : "Windows is on headphones · Cross-host sync paused"
    }
    public var volumeHintMacExternal: String {
        isChinese ? "Mac 正在使用耳机或外接输出 · 已暂停跨机音量同步" : "Mac is on headphones or external output · Cross-host sync paused"
    }
    public var volumeHintActive: String {
        isChinese ? "已与 Windows 任务栏双向联动 · 调任一边两边同步" : "Synced bidirectionally with Windows taskbar · Adjust from either host"
    }

    // MARK: - Windows Audio & Split Stereo
    public var audioHeading: String { isChinese ? "Windows 音频与分体立体声" : "Windows Audio & Split Stereo" }
    public var pauseForwarding: String { isChinese ? "暂停转发" : "Pause Stream" }
    public var resumeForwarding: String { isChinese ? "开启转发" : "Start Stream" }
    public var splitStereoRoute: String { isChinese ? "左右立体声" : "Split Stereo" }
    public var directSuffix: String { isChinese ? "直出" : "Direct" }
    public var testStereoButton: String { isChinese ? "试听 L → R" : "Test L -> R" }
    public var testingStereoButton: String { isChinese ? "正在试听…" : "Testing…" }
    public var advancedCalibrationTitle: String {
        isChinese ? "高级音频校准（增益 / 平衡 / 缓冲）" : "Audio Calibration (Gain, Balance, Buffer)"
    }
    public var relativeGainLabel: String { isChinese ? "Windows 相对增益" : "Windows Relative Gain" }
    public var panLeftLabel: String { isChinese ? "偏左" : "Left" }
    public var panRightLabel: String { isChinese ? "偏右" : "Right" }
    public var centerButton: String { isChinese ? "居中" : "Center" }
    public var rightBoostLabel: String { isChinese ? "右侧扬声器增益" : "Mac Right Boost" }
    public var resetZeroButton: String { isChinese ? "归零" : "Reset" }
    public var bufferLabel: String { isChinese ? "缓冲" : "Buffer" }
    public var latencyLow: String { isChinese ? "低延迟 24 ms" : "24 ms Low" }
    public var latencyBalanced: String { isChinese ? "均衡 48 ms" : "48 ms Balanced" }
    public var latencyStable: String { isChinese ? "稳定 96 ms" : "96 ms Stable" }

    public func routeSummaryDirect(shared: String, ddcInput: String) -> String {
        isChinese
            ? "Windows → \(shared) (\(ddcInput)) · 调节任务栏或 Mac 音量键同步生效"
            : "Windows -> \(shared) (\(ddcInput)) · Unified volume stays synced"
    }

    public func routeSummaryDualForward(capture: String, macRight: String) -> String {
        let cap = capture.isEmpty ? (isChinese ? "采集屏" : "Capture Display") : capture
        return isChinese
            ? "Windows → \(cap) → \(macRight) 扬声器"
            : "Windows -> \(cap) -> \(macRight) speakers"
    }

    public func routeSummarySplit(shared: String, macRight: String) -> String {
        isChinese
            ? "左声道 → \(shared) · 右声道 → \(macRight)（自动音量平衡）"
            : "Left -> \(shared) · Right -> \(macRight) (auto-balanced)"
    }

    public func routeSummarySingle(speaker: String) -> String {
        isChinese
            ? "\(speaker) 单独播放 Windows 音频"
            : "Windows audio playing on \(speaker)"
    }

    // MARK: - Built-in KVM, Clipboard & Cursor Radar
    public var kvmHeading: String { isChinese ? "内置跨屏键鼠与剪贴板" : "Built-in KVM & Clipboard" }
    public var findCursorButton: String { isChinese ? "找指针" : "Find Cursor" }
    public var centerPrimaryButton: String { isChinese ? "居中回主屏" : "Center Primary" }
    public var disconnectKeys: String { isChinese ? "暂停键鼠" : "Pause KVM" }
    public var connectKeys: String { isChinese ? "恢复键鼠" : "Resume KVM" }
    public var clipboardSyncLabel: String { isChinese ? "剪贴板同步" : "Clipboard Sync" }
    public var clipboardSyncFullLabel: String {
        isChinese ? "双机剪贴板双向同步" : "Bidirectional Clipboard Sync"
    }
    public var enableBuiltinKvmLabel: String {
        isChinese ? "启用内置原生跨屏键鼠" : "Enable Built-in KVM"
    }
    public var naturalScrollLabel: String {
        isChinese ? "自然滚动方向" : "Natural Scrolling"
    }
    public var mouseSensitivityLabel: String {
        isChinese ? "鼠标移动速度" : "Mouse Speed"
    }
    public var swapCtrlCmdLabel: String {
        isChinese ? "Mac 屏交换 Ctrl 与 Command 键" : "Swap Ctrl and Command on Mac"
    }
    public var swapCtrlCmdShortLabel: String {
        isChinese ? "交换 Ctrl/Cmd" : "Swap Ctrl/Cmd"
    }
    public var cursorLockedBanner: String {
        isChinese ? "光标已锁定在当前屏幕 · 按 Ctrl+Alt+F10 解锁" : "Cursor locked to current screen · Press Ctrl+Alt+F10 to unlock"
    }
    public var shortcutLegend: String {
        isChinese
            ? "Ctrl+Alt+F 找指针 · Ctrl+Alt+M 切桌面 · Ctrl+Alt+Home 回 Win · Ctrl+Alt+F10 锁屏"
            : "Ctrl+Alt+F Find · Ctrl+Alt+M Switch · Ctrl+Alt+Home Back to Win · Ctrl+Alt+F10 Lock"
    }

    // MARK: - Footer
    public var launchAtLogin: String { isChinese ? "登录时启动" : "Launch at login" }
    public var hideButton: String { isChinese ? "收起" : "Hide" }
    public var quitButton: String { isChinese ? "退出" : "Quit" }
    public var footerNativeActive: String {
        isChinese ? "内置跨屏键鼠与剪贴板已通过 mTLS 就绪，收起后在菜单栏低功耗运行。" : "Built-in KVM and clipboard active over mTLS. Runs quietly in the menu bar when closed."
    }
    public var footerStandardNote: String {
        isChinese ? "收起后在菜单栏继续运行。切换输入源时共享屏可能短暂黑屏。" : "Runs in the menu bar when closed. Display input switching may briefly blank."
    }
    public var loginItemApproveHint: String {
        isChinese ? "请在系统设置的「登录项与扩展」中允许 CrossDesk。" : "Approve CrossDesk in System Settings > General > Login Items."
    }

    // MARK: - Connection & Operational Status
    public var statusWaitingWindows: String { isChinese ? "等待 Windows" : "Waiting for Windows" }
    public var statusChecking: String { isChinese ? "检查中" : "Checking" }
    public var statusConnected: String { isChinese ? "已连接" : "Connected" }
    public var statusKvmReady: String { isChinese ? "已就绪" : "Ready" }
    public var statusNeedsAccessibility: String { isChinese ? "需要辅助功能权限" : "Needs Accessibility" }
    public var statusConnecting: String { isChinese ? "连接中" : "Connecting" }
    public var statusSearchingLAN: String { isChinese ? "正在查找 Windows" : "Searching LAN" }
    public var statusWaitingLAN: String { isChinese ? "等待局域网" : "Waiting for LAN" }
    public var statusPaused: String { isChinese ? "已暂停" : "Paused" }
    public var statusSwitchingAudio: String { isChinese ? "正在切换声音" : "Switching audio" }
    public var statusSwitchingCheck: String { isChinese ? "切换后核对中" : "Verifying link" }
    public var statusAudioChanged: String { isChinese ? "输出设备已变化" : "Audio device changed" }
    public var statusSleeping: String { isChinese ? "休眠中" : "Sleeping" }
    public var statusExited: String { isChinese ? "已退出" : "Stopped" }
    public var statusCheckPairingCerts: String { isChinese ? "请检查配对证书" : "Check pairing certificates" }
    public var statusWinHeadphonesAudio: String {
        isChinese ? "Windows 正在使用耳机或其他输出" : "Windows audio on headphones or other output"
    }
    public var statusAudioInterrupted: String { isChinese ? "音频流中断，等待重连" : "Audio stream interrupted, reconnecting" }
    public var statusAudioFormatMismatch: String {
        isChinese ? "请将 Windows 采集设备设为 48 kHz 双声道" : "Set Windows capture endpoint to 48 kHz 2-channel"
    }
    public func statusDirectPlaybackActive(shared: String) -> String {
        isChinese ? "\(shared) 直出 · 统一音量同步中" : "\(shared) direct · Unified volume synced"
    }
    public func statusWaitingSharedInput(shared: String, ddcInput: String) -> String {
        isChinese ? "等待 \(shared) (\(ddcInput))" : "Waiting for \(shared) (\(ddcInput))"
    }

    // MARK: - Protocol & Hardware Errors
    public var errWinDisplayLayout: String {
        isChinese ? "Windows 显示布局应用失败，请重试" : "Windows display layout failed, please retry"
    }
    public var errSharedDDCRejected: String {
        isChinese ? "共享屏未接受 DDC/CI 切换，请检查显示器菜单" : "Shared monitor rejected DDC/CI input switch"
    }
    public var errWinAudioRoute: String {
        isChinese ? "Windows 默认音频切换失败" : "Windows default audio routing failed"
    }
    public var errKvmSync: String {
        isChinese ? "内置键鼠拓扑同步失败" : "Built-in KVM topology sync failed"
    }
    public var errMacMainNotBuiltIn: String {
        isChinese ? "请先在 macOS 系统设置中将内置屏幕设为主显示器" : "Set the Mac built-in screen as the main display in System Settings"
    }
    public var errSharedDisplayNotFound: String {
        isChinese ? "未检测到共享显示器，请检查连接与配置" : "Shared monitor not detected, check cable and Setup"
    }
    public var errMacDisplayInit: String {
        isChinese ? "Mac 显示配置初始化失败" : "Failed to initialize macOS display configuration"
    }
    public var errMacDisplayToggle: String {
        isChinese ? "Mac 无法切换共享屏启用状态" : "macOS could not toggle the shared display"
    }
    public var errMacDisplayApply: String {
        isChinese ? "Mac 应用显示配置失败" : "Failed to apply macOS display configuration"
    }
    public var errMacDisplayTimeout: String {
        isChinese ? "Mac 切换共享屏超时，请检查输入源" : "Timed out toggling shared display on macOS"
    }
    public var errMacDisplayOrigin: String {
        isChinese ? "Mac 屏幕位置核对失败，请重试" : "Failed to verify macOS display arrangement"
    }
    public var errNoBuiltInSpeaker: String {
        isChinese ? "未识别到 Mac 内置扬声器" : "Built-in Mac speakers not found"
    }
    public var errNoSharedSpeaker: String {
        isChinese ? "未识别到共享显示器扬声器，请在硬件配置中绑定" : "Shared display speaker not found, bind it in Setup"
    }
    public var errAggregateInit: String {
        isChinese ? "分体立体声聚合设备初始化失败" : "Failed to create CoreAudio aggregate device"
    }
    public var errAggregateChannels: String {
        isChinese ? "双扬声器声道映射未就绪" : "Split-speaker channels are not ready"
    }
    public var errSampleRate48k: String {
        isChinese ? "请将输出设备采样率设为 48 kHz" : "Output audio device requires 48 kHz sample rate"
    }
    public var errAudioBind: String { isChinese ? "音频输出回调绑定失败" : "Failed to bind CoreAudio IOProc" }
    public var errAudioStart: String { isChinese ? "音频设备未能启动" : "Failed to start audio output device" }

    // MARK: - Menu Bar Items
    public var menuOpenPanel: String { isChinese ? "打开 CrossDesk…" : "Open CrossDesk…" }
    public var menuOpenSetup: String { isChinese ? "硬件配置与配对…" : "Hardware Setup & Pairing…" }
    public var menuFindCursorHighlight: String {
        isChinese ? "找指针 · 高亮雷达（Ctrl+Alt+F）" : "Find Cursor · Radar Pulse (Ctrl+Alt+F)"
    }
    public func menuFindCursorPrimary(primary: String) -> String {
        isChinese ? "找指针 · 居中回 \(primary)" : "Find Cursor · Center on \(primary)"
    }
    public func menuVolumeSummary(percent: Int, muted: Bool) -> String {
        if isChinese {
            return muted ? "统一音量 · 已静音（点此取消静音）" : "统一音量 · \(percent)%（点此静音）"
        }
        return muted ? "Unified Volume · Muted (Unmute)" : "Unified Volume · \(percent)% (Mute)"
    }

    // MARK: - Setup Sheet
    public var setupTitle: String { isChinese ? "硬件配置与配对" : "Hardware Setup & Pairing" }
    public var tabDisplays: String { isChinese ? "显示器" : "Displays" }
    public var tabAudio: String { isChinese ? "音频" : "Audio" }
    public var tabKVM: String { isChinese ? "键鼠与热键" : "KVM & Hotkeys" }
    public var tabPairing: String { isChinese ? "配对与语言" : "Pairing & Language" }

    public var refreshHardware: String { isChinese ? "重新扫描" : "Rescan" }
    public var refreshFromWindows: String { isChinese ? "拉取 Windows 设备" : "Refresh Windows" }
    public var sectionSharedMonitor: String { isChinese ? "共享显示器（双机切换）" : "Shared Monitor (Dual-Host)" }
    public var sectionWindowsPrimary: String { isChinese ? "Windows 主显示器" : "Windows Primary Display" }
    public var sectionMacBuiltIn: String { isChinese ? "Mac 内置显示器" : "Mac Built-in Display" }
    public var fieldDisplayLabel: String { isChinese ? "显示名称" : "Display Label" }
    public var fieldMacDisplayPicker: String { isChinese ? "Mac 检测到的外屏" : "Detected Mac Display" }
    public var fieldWinDisplayPicker: String { isChinese ? "Windows 检测到的显示器" : "Detected Windows Display" }
    public var fieldMacMatchText: String { isChinese ? "Mac 名称匹配词" : "Mac Name Match" }
    public var fieldWinHardwareId: String { isChinese ? "Windows 硬件 ID 匹配" : "Windows Hardware ID Match" }
    public var fieldDDCMacInput: String { isChinese ? "Mac 输入源 (VCP 0x60)" : "Mac Input (VCP 0x60)" }
    public var fieldDDCWinInput: String { isChinese ? "Windows 输入源 (VCP 0x60)" : "Windows Input (VCP 0x60)" }
    public var fieldCustomDDCCode: String { isChinese ? "自定义十进制码" : "Custom VCP Code" }
    public var fieldDualPosition: String { isChinese ? "共享屏相对主屏位置" : "Shared Position vs Primary" }
    public var positionLeft: String { isChinese ? "主屏左侧" : "Left of Primary" }
    public var positionRight: String { isChinese ? "主屏右侧" : "Right of Primary" }
    public var noneSelected: String { isChinese ? "自动 / 手动填写" : "Auto / Manual" }
    public func edgeOverlapHint(percent: Int, macH: Int, sharedH: Int) -> String {
        isChinese
            ? "物理分屏边界比例：\(percent)%（Mac \(macH)pt / 共享屏 \(sharedH)pt）"
            : "Per-display edge scale: \(percent)% (Mac \(macH)pt / Shared \(sharedH)pt)"
    }

    public var sectionMacAudio: String { isChinese ? "Mac 输出扬声器" : "macOS Output Speakers" }
    public var sectionWinAudio: String { isChinese ? "Windows WASAPI 端点" : "Windows WASAPI Endpoints" }
    public var fieldMacSharedSpeaker: String { isChinese ? "共享屏扬声器匹配" : "Shared Monitor Speaker" }
    public var fieldMacRightName: String { isChinese ? "Mac 右声道名称" : "Mac Right Speaker Label" }
    public var fieldWinCaptureEndpoint: String { isChinese ? "转发采集端点" : "Loopback Capture Endpoint" }
    public var fieldWinDirectEndpoint: String { isChinese ? "双屏直出端点" : "Dual-Mode Direct Endpoint" }
    public var fieldDefaultDailyRoute: String { isChinese ? "日常模式默认路由" : "Default Daily Route" }

    public var sectionNativeKvm: String { isChinese ? "内置原生键鼠与剪贴板" : "Built-in Native KVM & Clipboard" }
    public var fieldSwitchDelay: String { isChinese ? "穿屏延迟 (ms)" : "Edge Switch Delay (ms)" }
    public var fieldCornerSize: String { isChinese ? "四角防误触 (px)" : "Corner Guard (px)" }
    public var sectionNetworkPorts: String { isChinese ? "单通道局域网端口" : "Single-Channel LAN Ports" }
    public var fieldControlPort: String { isChinese ? "mTLS 控制、键鼠与音频端口" : "mTLS Control, KVM & Audio" }
    public var fieldDiscoveryPort: String { isChinese ? "UDP 局域网发现端口" : "UDP Discovery Port" }
    public var fieldPreferWired: String { isChinese ? "优先使用有线局域网" : "Prefer wired Ethernet LAN" }

    public var sectionPairingStatus: String { isChinese ? "双向 TLS 1.2 证书配对" : "Mutual TLS 1.2 Pairing" }
    public var pairingReadyLabel: String { isChinese ? "配对证书就绪" : "Pairing Certificates Ready" }
    public var pairingMissingLabel: String { isChinese ? "尚未完成证书配对" : "Pairing Certificates Missing" }
    public var serverCertLabel: String { "CrossDeskServer.cer" }
    public var clientIdentityLabel: String { "CrossDeskClient.identity" }
    public var installedTag: String { isChinese ? "已安装" : "Installed" }
    public var missingTag: String { isChinese ? "缺失" : "Missing" }
    public var openPairingFolder: String { isChinese ? "打开证书目录" : "Open Pairing Folder" }
    public var copyCommandButton: String { isChinese ? "复制命令" : "Copy" }
    public var copiedBadge: String { isChinese ? "已复制" : "Copied" }
    public var pairingCommandHint: String {
        isChinese ? "在终端运行配对工具生成本机证书并导入 Windows 证书：" : "Generate client identity and import the Windows server certificate:"
    }
    public var sectionLanguage: String { isChinese ? "界面语言" : "Interface Language" }
    public var langAuto: String { isChinese ? "跟随系统" : "System Default" }
    public var langEnglish: String { "English" }
    public var langChinese: String { "简体中文" }

    public var cancelButton: String { isChinese ? "取消" : "Cancel" }
    public var saveOnlyButton: String { isChinese ? "仅保存" : "Save" }
    public var saveAndSyncButton: String { isChinese ? "保存并同步到 Windows" : "Save & Sync to Windows" }
    public var savedToast: String { isChinese ? "配置已保存" : "Profile saved" }
    public var syncedToast: String { isChinese ? "配置已保存并同步到 Windows" : "Profile saved and synced to Windows" }
}
