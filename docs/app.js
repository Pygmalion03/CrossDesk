(function () {
  'use strict';

  var TRANSLATIONS = {
    en: {
      pageTitle: 'CrossDesk 2.0 | One desk. Two OSes. Built-in native KVM.',
      'nav.topology': 'Topology',
      'nav.audio': 'Audio',
      'nav.nativeUi': 'Native UI',
      'nav.architecture': 'Architecture',
      'nav.install': 'Install',
      'nav.github': 'GitHub',
      'hero.title': 'One desk. Two OSes. Zero friction.',
      'hero.subtitle': 'CrossDesk v2.0 is a 100% standalone native app with built-in KVM, bidirectional clipboard sync, DDC/CI display switching, and split-speaker stereo over one mTLS port. Zero Deskflow required.',
      'hero.cta': 'Download & Setup',
      'sim.modeDaily': 'Daily 3-Screen',
      'sim.modeDual': 'Windows Dual-Screen',
      'sim.radarBtn': 'Trigger Cursor Radar (Ctrl+Alt+F)',
      'sim.kvmRouteKey': 'KVM & clipboard',
      'sim.audioRouteKey': 'Audio & DDC/CI',
      'sim.focusPrefix': 'Active cursor: ',
      'sim.focusHintSharedDaily': ' (right edge -> Windows Primary, left edge clamps)',
      'sim.focusHintSharedDual': ' (native Windows dual-monitor)',
      'sim.focusHintPrimaryDaily': ' (left -> Shared Mac, right -> MacBook)',
      'sim.focusHintPrimaryDual': ' (left -> Win32 Dual, right -> MacBook)',
      'sim.focusHintMacBook': ' (left -> Windows Primary, right edge clamps cleanly)',
      'sim.sharedMacOwner': 'macOS Extended',
      'sim.sharedWinOwner': 'Windows Extended (Left)',
      'sim.primaryOwner': 'Windows Primary',
      'sim.macbookOwner': 'macOS Host',
      'sim.macbookEdgeLabel': 'Right Clamp',
      'sim.sharedMacAudio': 'Left Stereo (L)',
      'sim.sharedWinAudio': 'Direct DP Stereo',
      'sim.primaryDailyAudio': 'WASAPI + Raw Input',
      'sim.primaryDualAudio': 'Direct DP + Raw Input',
      'sim.macbookDailyAudio': 'Right Stereo (R +6 dB)',
      'sim.macbookDualAudio': 'Local macOS Audio',
      'sim.bridgeDaily': 'Native KVM',
      'sim.bridgeDual': 'Win32 Native',
      'sim.bridgeRight': 'mTLS :24801',
      'sim.kvmRouteDaily': 'Built-In Native KVM over mTLS :24801 · Bidirectional Clipboard Sync · MacBook right edge clamps cleanly',
      'sim.kvmRouteDual': 'Built-In Native KVM over mTLS :24801 · Bidirectional Clipboard Sync · Win32 Dual Left + MacBook Right',
      'sim.audioRouteDaily': 'WASAPI 48 kHz -> Split Stereo (Studio 27" L + MacBook R) · VCP 0x60 = 0x12 · Ctrl+Alt+Home Escape',
      'sim.audioRouteDual': 'Direct DP -> Studio 27" QHD Speakers · VCP 0x60 = 0x0F · Ctrl+Alt+Home Escape',
      'audio.title': 'Balanced stereo from two mismatched speakers',
      'audio.desc': 'CrossDesk captures 48 kHz Windows audio via event-driven WASAPI loopback, streams it over mTLS, and combines your left monitor speaker with the right MacBook speaker inside one CoreAudio aggregate stage.',
      'audio.stageLabel': 'Live acoustic field simulation',
      'audio.testBtn': 'Test Left -> Right',
      'audio.testing': 'Sweeping L -> R...',
      'audio.sweetSpotCentered': 'Centered acoustic image',
      'audio.sweetSpotLeft': 'Acoustic image shifted left',
      'audio.sweetSpotRight': 'Acoustic image shifted right',
      'audio.volLabel': 'Unified master volume',
      'audio.muteBtn': 'Mute',
      'audio.mutedBtn': 'Muted',
      'audio.volHint': 'Adjusting volume on macOS syncs Windows automatically via command V, pausing cleanly when Windows switches to headphones.',
      'audio.panLabel': 'Stereo pan balance',
      'audio.boostLabel': 'MacBook right-channel boost',
      'audio.boostHint': 'Compensates for smaller laptop acoustics relative to the left 27-inch display speaker.',
      'audio.bufferLabel': 'Jitter buffer latency',
      'audio.panCenter': 'Center (0.00)',
      'nativeUi.title': 'Built natively in SwiftUI, never Electron',
      'nativeUi.desc': 'CrossDesk v2.0 runs as a standalone macOS menu bar utility paired with a native Windows tray companion. Switch themes or inspect the hardware discovery sheet below.',
      'nativeUi.tabLight': 'Light Popover',
      'nativeUi.tabDark': 'Dark Popover',
      'nativeUi.tabSetup': 'Setup Sheet',
      'nativeUi.f1Title': 'Silent menu bar resident',
      'nativeUi.f1Desc': 'Stays out of your Dock and Cmd+Tab switcher while keeping layout toggles, volume sync, clipboard sync, and cursor radar one click away.',
      'nativeUi.f2Title': 'Zero hardcoded displays',
      'nativeUi.f2Desc': 'Enumerates connected macOS and Windows monitors, VCP input codes, and audio devices into one portable profile.json file.',
      'nativeUi.f3Title': 'Built-in native KVM & clipboard',
      'nativeUi.f3Desc': 'Windows Raw Input hooks and macOS CGEvent injection share mouse, keyboard, and clipboard over the same mTLS 1.2 channel with zero third-party KVM apps.',
      'arch.title': 'One pinned mTLS channel for everything',
      'arch.desc': 'Every display switch, 48 kHz stereo audio frame, mouse delta, scan code, and clipboard update travels strictly inside your RFC1918 local network over one pinned mTLS 1.2 connection with zero Deskflow and zero cloud relay.',
      'arch.p1Title': 'Single-port pinned mTLS 1.2',
      'arch.p1Desc': 'Windows and macOS verify mutually pinned X.509 certificates before exchanging audio PCM, binary KVM frames (-101), clipboard text, or JSON control on TCP port 24801. UDP discovery on 24802 stays strictly on the local subnet.',
      'arch.p2Title': 'Hardware-agnostic DeskProfile',
      'arch.p2Desc': 'Monitor identifiers, DDC/CI VCP 0x60 codes, audio endpoints, and native KVM preferences live in profile.json and sync live from macOS to Windows in a single control frame.',
      'arch.p3Title': 'Per-display native KVM & safety failsafes',
      'arch.p3Desc': 'Windows Raw Input captures unclamped deltas and PS/2 Set 1 scan codes, macOS clamps outer CGDirectDisplayID boundaries cleanly, anti-echo clipboard stays in sync, and Ctrl+Alt+Home always returns focus to Windows.',
      'arch.p4Title': '100% standalone native footprint',
      'arch.p4Desc': 'Compiled SwiftUI, CoreGraphics, CoreAudio, and CGEvent on macOS paired with a native .NET 8 Windows tray companion driving SetDisplayConfig, DDC/CI, WASAPI, and Raw Input. Zero Electron, zero Deskflow.',
      'install.title': 'Build and pair in minutes',
      'install.desc': 'Build the standalone native binaries on both machines, generate your local pinned certificates once, and complete hardware mapping inside the setup sheet. No third-party KVM installation needed.',
      'install.tabMac': 'macOS Build & DMG',
      'install.tabWin': 'Windows Companion',
      'install.tabPair': 'Pair Both Machines',
      'install.copy': 'Copy commands',
      'install.copied': 'Copied',
      'install.requirements': 'Requires macOS 14+ (Apple Silicon or Intel) with Accessibility permission granted to CrossDesk, and Windows 10/11 with DDC/CI enabled on the shared monitor. Zero third-party KVM or Deskflow required.',
      'footer.tagline': 'Open-source standalone macOS and Windows desktop bridge',
      'footer.releases': 'Releases',
      'footer.top': 'Back to top'
    },
    zh: {
      pageTitle: 'CrossDesk 2.0 | 一张桌，双系统，内置原生键鼠。',
      'nav.topology': '桌面拓扑',
      'nav.audio': '分体音频',
      'nav.nativeUi': '原生界面',
      'nav.architecture': '协议架构',
      'nav.install': '快速部署',
      'nav.github': 'GitHub',
      'hero.title': '一张桌，双系统，丝滑联动。',
      'hero.subtitle': 'CrossDesk v2.0 是一款 100% 独立的原生双端应用：内置跨屏键鼠、双向剪贴板同步、DDC/CI 显示器切换与分体立体声，单端口 mTLS 1.2 直连，彻底免装 Deskflow。',
      'hero.cta': '下载与配置',
      'sim.modeDaily': '日常三屏',
      'sim.modeDual': 'Windows 双屏',
      'sim.radarBtn': '触发光标雷达 (Ctrl+Alt+F)',
      'sim.kvmRouteKey': '内置键鼠与剪贴板',
      'sim.audioRouteKey': '音频与硬件状态',
      'sim.focusPrefix': '当前光标：',
      'sim.focusHintSharedDaily': '（右边缘 -> Windows 主屏，左外缘自然限位）',
      'sim.focusHintSharedDual': '（Windows 原生多屏扩展）',
      'sim.focusHintPrimaryDaily': '（左 -> Mac 共享屏，右 -> MacBook）',
      'sim.focusHintPrimaryDual': '（左 -> Windows 双屏，右 -> MacBook）',
      'sim.focusHintMacBook': '（左 -> Windows 主屏，右边缘干净限位不误跳）',
      'sim.sharedMacOwner': 'macOS 扩展屏',
      'sim.sharedWinOwner': 'Windows 左侧扩展屏',
      'sim.primaryOwner': 'Windows 主屏',
      'sim.macbookOwner': 'macOS 主机',
      'sim.macbookEdgeLabel': '右缘限位',
      'sim.sharedMacAudio': '左声道 (L)',
      'sim.sharedWinAudio': 'DP 直出立体声',
      'sim.primaryDailyAudio': 'WASAPI + Raw Input',
      'sim.primaryDualAudio': 'DP 直出 + Raw Input',
      'sim.macbookDailyAudio': '右声道 (R +6 dB)',
      'sim.macbookDualAudio': '仅 macOS 本地音频',
      'sim.bridgeDaily': '原生 KVM',
      'sim.bridgeDual': '原生扩展',
      'sim.bridgeRight': 'mTLS :24801',
      'sim.kvmRouteDaily': '内置原生 KVM 经由 mTLS :24801 直连 · 双向剪贴板同步 · MacBook 右边缘干净限位',
      'sim.kvmRouteDual': '内置原生 KVM 经由 mTLS :24801 直连 · 双向剪贴板同步 · 左侧 Windows 双屏 + 右侧 MacBook',
      'sim.audioRouteDaily': 'WASAPI 48 kHz -> 分体立体声 (Studio 27" 左 + MacBook 右) · VCP 0x60 = 0x12 · Ctrl+Alt+Home 一键归位',
      'sim.audioRouteDual': 'DP 直出 -> Studio 27" QHD 扬声器 · VCP 0x60 = 0x0F · Ctrl+Alt+Home 一键归位',
      'audio.title': '左右异构扬声器，调出居中声场',
      'audio.desc': 'CrossDesk 通过事件驱动的 WASAPI 回环采集 48 kHz Windows 音频，经由 mTLS 传输至 macOS，将左侧外接显示器扬声器与右侧 MacBook 扬声器融合为单一 CoreAudio 聚合立体声场。',
      'audio.stageLabel': '实时声场与声道模拟',
      'audio.testBtn': '测试左 -> 右声道',
      'audio.testing': '正在扫频 L -> R...',
      'audio.sweetSpotCentered': '居中听音甜点',
      'audio.sweetSpotLeft': '声像略微偏左',
      'audio.sweetSpotRight': '声像略微偏右',
      'audio.volLabel': '统一主音量',
      'audio.muteBtn': '静音',
      'audio.mutedBtn': '已静音',
      'audio.volHint': '在 macOS 端调节音量即可经由 V 指令实时同步至 Windows；当 Windows 切换耳机时自动暂停同步。',
      'audio.panLabel': '立体声声像平衡',
      'audio.boostLabel': 'MacBook 右声道增益补偿',
      'audio.boostHint': '补偿笔记本内置扬声器与左侧 27 英寸显示器扬声器之间的声压差异。',
      'audio.bufferLabel': '抖动缓冲延迟',
      'audio.panCenter': '居中 (0.00)',
      'nativeUi.title': '原生 SwiftUI 打造，拒绝 Electron 冗余',
      'nativeUi.desc': 'CrossDesk v2.0 以独立的 macOS 菜单栏原生应用运行，搭配轻量 Windows 系统托盘伴侣端。下方可切换浅色、深色面板与硬件向导视图。',
      'nativeUi.tabLight': '浅色主面板',
      'nativeUi.tabDark': '深色主面板',
      'nativeUi.tabSetup': '硬件向导',
      'nativeUi.f1Title': '常驻菜单栏，零打扰',
      'nativeUi.f1Desc': '不占用程序坞与 Cmd+Tab 切换列表，一键完成屏幕归属切换、音量同步、剪贴板开关与光标定位。',
      'nativeUi.f2Title': '零硬件硬编码',
      'nativeUi.f2Desc': '自动枚举 macOS 与 Windows 的 EDID 显示器、DDC/CI 输入源与音频端点，统一保存至 profile.json。',
      'nativeUi.f3Title': '内置原生键鼠与双向剪贴板',
      'nativeUi.f3Desc': 'Windows Raw Input 底层钩子与 macOS CGEvent 原生注入共用同一条 mTLS 1.2 通道，免装任何第三方 KVM 软件。',
      'arch.title': '一条双向钉扎 mTLS 通道，承载全部联动',
      'arch.desc': '所有切屏指令、48 kHz 立体声音频帧、鼠标位移、硬件扫描码与剪贴板文本均严格在 RFC1918 私有局域网内经由单一 mTLS 1.2 通道传输，零 Deskflow、零云端中转。',
      'arch.p1Title': '单端口双向固定 mTLS 1.2',
      'arch.p1Desc': 'Windows 与 macOS 在 TCP 24801 建立会话前先校验彼此叶证书，统一复用同一加密通道承载 PCM 音频、-101 二进制 KVM 帧与剪贴板同步，UDP 24802 仅用于同子网发现。',
      'arch.p2Title': '硬件无关的 DeskProfile 配置',
      'arch.p2Desc': '显示器标识、DDC/CI VCP 0x60 输入代码、音频设备与原生 KVM 参数均保存在 profile.json，可通过 J 指令帧实时同步至 Windows。',
      'arch.p3Title': '按物理屏限位的原生 KVM 与防卡键保护',
      'arch.p3Desc': 'Windows Raw Input 采集无截断相对位移与 PS/2 Set 1 扫描码，macOS 按物理 CGDirectDisplayID 边界干净限位，抗回环剪贴板实时同步，Ctrl+Alt+Home 随时强制归位 Windows。',
      'arch.p4Title': '100% 独立双端原生低占用实现',
      'arch.p4Desc': 'macOS 端采用原生 SwiftUI、CoreGraphics、CoreAudio 与 CGEvent，Windows 端采用原生 .NET 8 托盘伴侣驱动 SetDisplayConfig、DDC/CI、WASAPI 与 Raw Input，零 Electron、零 Deskflow。',
      'install.title': '几分钟完成构建与双机配对',
      'install.desc': '在双机分别构建独立原生程序，一次性生成本地双向证书，并在硬件向导中绑定您的显示器与音频端点。无需安装任何第三方 KVM 软件。',
      'install.tabMac': 'macOS 构建与打包',
      'install.tabWin': 'Windows 伴侣端',
      'install.tabPair': '双机配对流程',
      'install.copy': '复制命令',
      'install.copied': '已复制',
      'install.requirements': '需要 macOS 14+（Apple Silicon 或 Intel，并在系统设置中授予 CrossDesk 辅助功能权限）与 Windows 10/11（共享显示器开启 DDC/CI）。100% 独立运行，无需安装 Deskflow 或第三方 KVM。',
      'footer.tagline': '开源独立双端 macOS 与 Windows 桌面联动工具',
      'footer.releases': '版本发布',
      'footer.top': '回到顶部'
    }
  };

  var state = {
    lang: 'en',
    theme: 'light',
    deskMode: 'daily',
    focusedDisplay: 'primary',
    volume: 62,
    muted: false,
    pan: 0,
    boostDb: 6,
    bufferMs: 48,
    shotView: 'light',
    installTab: 'macos',
    sweeping: false
  };

  var SHOT_MAP = {
    light: 'assets/main-panel-light.png',
    dark: 'assets/main-panel-dark.png',
    setup: 'assets/setup-sheet-light.png'
  };

  var DISPLAY_NAMES = {
    shared: 'Studio 27" QHD',
    primary: 'ProDisplay 27" 4K',
    macbook: 'MacBook'
  };

  function t(key) {
    var dict = TRANSLATIONS[state.lang] || TRANSLATIONS.en;
    return dict[key] !== undefined ? dict[key] : (TRANSLATIONS.en[key] || key);
  }

  /* ==================== HEADER SCROLL & MOBILE NAV ==================== */

  var siteHeader = document.getElementById('siteHeader');
  var mobileMenuBtn = document.getElementById('mobileMenuBtn');
  var mobileNav = document.getElementById('mobileNav');

  function updateHeaderScroll() {
    if (!siteHeader) return;
    siteHeader.classList.toggle('is-scrolled', window.scrollY > 10);
  }

  window.addEventListener('scroll', updateHeaderScroll, { passive: true });
  updateHeaderScroll();

  if (mobileMenuBtn && mobileNav) {
    mobileMenuBtn.addEventListener('click', function () {
      var expanded = mobileMenuBtn.getAttribute('aria-expanded') === 'true';
      mobileMenuBtn.setAttribute('aria-expanded', String(!expanded));
      mobileNav.hidden = expanded;
    });

    mobileNav.querySelectorAll('a').forEach(function (link) {
      link.addEventListener('click', function () {
        mobileMenuBtn.setAttribute('aria-expanded', 'false');
        mobileNav.hidden = true;
      });
    });
  }

  /* ==================== THEME & LANGUAGE ==================== */

  var themeToggle = document.getElementById('themeToggle');
  var langButtons = document.querySelectorAll('[data-lang-btn]');
  var metaTheme = document.querySelector('meta[name="theme-color"]');

  function applyTheme(theme) {
    state.theme = theme === 'dark' ? 'dark' : 'light';
    document.documentElement.setAttribute('data-theme', state.theme);
    if (metaTheme) {
      metaTheme.setAttribute('content', state.theme === 'dark' ? '#111317' : '#F5F6F8');
    }
    try {
      localStorage.setItem('crossdesk_theme', state.theme);
    } catch (_) {}
  }

  function applyLanguage(lang) {
    state.lang = lang === 'zh' ? 'zh' : 'en';
    document.documentElement.lang = state.lang === 'zh' ? 'zh-CN' : 'en';
    document.title = t('pageTitle');

    document.querySelectorAll('[data-i18n]').forEach(function (el) {
      var key = el.getAttribute('data-i18n');
      if (key) el.textContent = t(key);
    });

    langButtons.forEach(function (btn) {
      var active = btn.getAttribute('data-lang-btn') === state.lang;
      btn.classList.toggle('is-active', active);
      btn.setAttribute('aria-pressed', String(active));
    });

    renderDeskSimulator();
    renderAudioStage();

    try {
      localStorage.setItem('crossdesk_lang', state.lang);
    } catch (_) {}
  }

  if (themeToggle) {
    themeToggle.addEventListener('click', function () {
      applyTheme(state.theme === 'light' ? 'dark' : 'light');
    });
  }

  langButtons.forEach(function (btn) {
    btn.addEventListener('click', function () {
      applyLanguage(btn.getAttribute('data-lang-btn'));
    });
  });

  /* ==================== INTERACTIVE 3-MONITOR DESK SIMULATOR ==================== */

  var deskSimulator = document.getElementById('deskSimulator');
  var modeButtons = document.querySelectorAll('[data-desk-mode]');
  var displayShared = document.getElementById('displayShared');
  var displayPrimary = document.getElementById('displayPrimary');
  var displayMacBook = document.getElementById('displayMacBook');
  var sharedInputCode = document.getElementById('sharedInputCode');
  var sharedOwnerLabel = document.getElementById('sharedOwnerLabel');
  var primaryOwnerLabel = document.getElementById('primaryOwnerLabel');
  var macbookOwnerLabel = document.getElementById('macbookOwnerLabel');
  var macbookEdgeLabel = document.getElementById('macbookEdgeLabel');
  var sharedAudioRole = document.getElementById('sharedAudioRole');
  var primaryAudioRole = document.getElementById('primaryAudioRole');
  var macbookAudioRole = document.getElementById('macbookAudioRole');
  var bridgeLeftLabel = document.getElementById('bridgeLeftLabel');
  var bridgeRightLabel = document.getElementById('bridgeRightLabel');
  var simKvmRouteVal = document.getElementById('simKvmRouteVal');
  var simAudioRouteVal = document.getElementById('simAudioRouteVal');
  var simFocusDot = document.getElementById('simFocusDot');
  var simFocusText = document.getElementById('simFocusText');
  var radarTriggerBtn = document.getElementById('radarTriggerBtn');

  var displayMap = {
    shared: {
      el: displayShared,
      cursor: document.getElementById('cursorShared'),
      radar: document.getElementById('radarShared')
    },
    primary: {
      el: displayPrimary,
      cursor: document.getElementById('cursorPrimary'),
      radar: document.getElementById('radarPrimary')
    },
    macbook: {
      el: displayMacBook,
      cursor: document.getElementById('cursorMacBook'),
      radar: document.getElementById('radarMacBook')
    }
  };

  function getDisplayOwnerOs(displayKey) {
    if (displayKey === 'primary') return 'win';
    if (displayKey === 'macbook') return 'mac';
    return state.deskMode === 'daily' ? 'mac' : 'win';
  }

  function getFocusEdgeHint(displayKey, isDaily) {
    if (displayKey === 'macbook') return t('sim.focusHintMacBook');
    if (displayKey === 'shared') {
      return isDaily ? t('sim.focusHintSharedDaily') : t('sim.focusHintSharedDual');
    }
    return isDaily ? t('sim.focusHintPrimaryDaily') : t('sim.focusHintPrimaryDual');
  }

  function renderDeskSimulator() {
    var isDaily = state.deskMode === 'daily';
    if (deskSimulator) {
      deskSimulator.setAttribute('data-mode', state.deskMode);
    }

    modeButtons.forEach(function (btn) {
      var active = btn.getAttribute('data-desk-mode') === state.deskMode;
      btn.classList.toggle('is-active', active);
      btn.setAttribute('aria-selected', String(active));
    });

    if (displayShared) {
      displayShared.classList.toggle('is-mac', isDaily);
      displayShared.classList.toggle('is-win', !isDaily);
    }

    if (sharedInputCode) sharedInputCode.textContent = isDaily ? 'HDMI 2 (0x12)' : 'DP 1 (0x0F)';
    if (sharedOwnerLabel) sharedOwnerLabel.textContent = isDaily ? t('sim.sharedMacOwner') : t('sim.sharedWinOwner');
    if (primaryOwnerLabel) primaryOwnerLabel.textContent = t('sim.primaryOwner');
    if (macbookOwnerLabel) macbookOwnerLabel.textContent = t('sim.macbookOwner');
    if (macbookEdgeLabel) macbookEdgeLabel.textContent = t('sim.macbookEdgeLabel');

    if (sharedAudioRole) sharedAudioRole.textContent = isDaily ? t('sim.sharedMacAudio') : t('sim.sharedWinAudio');
    if (primaryAudioRole) primaryAudioRole.textContent = isDaily ? t('sim.primaryDailyAudio') : t('sim.primaryDualAudio');
    if (macbookAudioRole) macbookAudioRole.textContent = isDaily ? t('sim.macbookDailyAudio') : t('sim.macbookDualAudio');

    if (bridgeLeftLabel) bridgeLeftLabel.textContent = isDaily ? t('sim.bridgeDaily') : t('sim.bridgeDual');
    if (bridgeRightLabel) bridgeRightLabel.textContent = t('sim.bridgeRight');
    if (simKvmRouteVal) simKvmRouteVal.textContent = isDaily ? t('sim.kvmRouteDaily') : t('sim.kvmRouteDual');
    if (simAudioRouteVal) simAudioRouteVal.textContent = isDaily ? t('sim.audioRouteDaily') : t('sim.audioRouteDual');

    Object.keys(displayMap).forEach(function (key) {
      var entry = displayMap[key];
      var isFocused = key === state.focusedDisplay;
      if (entry.el) entry.el.classList.toggle('is-focused', isFocused);
      if (entry.cursor) entry.cursor.classList.toggle('is-visible', isFocused);
    });

    var focusOs = getDisplayOwnerOs(state.focusedDisplay);
    if (simFocusDot) {
      simFocusDot.classList.toggle('is-mac', focusOs === 'mac');
      simFocusDot.classList.toggle('is-win', focusOs === 'win');
    }
    if (simFocusText) {
      simFocusText.textContent = t('sim.focusPrefix') + DISPLAY_NAMES[state.focusedDisplay] + getFocusEdgeHint(state.focusedDisplay, isDaily);
    }
  }

  function triggerCursorRadar(targetKey) {
    var key = targetKey || state.focusedDisplay;
    var entry = displayMap[key];
    if (!entry || !entry.radar) return;
    entry.radar.classList.remove('is-pulsing');
    void entry.radar.offsetWidth;
    entry.radar.classList.add('is-pulsing');
    setTimeout(function () {
      entry.radar.classList.remove('is-pulsing');
    }, 1250);
  }

  modeButtons.forEach(function (btn) {
    btn.addEventListener('click', function () {
      state.deskMode = btn.getAttribute('data-desk-mode') === 'dual' ? 'dual' : 'daily';
      renderDeskSimulator();
    });
  });

  Object.keys(displayMap).forEach(function (key) {
    var el = displayMap[key].el;
    if (!el) return;
    el.addEventListener('click', function () {
      state.focusedDisplay = key;
      renderDeskSimulator();
      triggerCursorRadar(key);
    });
  });

  if (radarTriggerBtn) {
    radarTriggerBtn.addEventListener('click', function () {
      triggerCursorRadar(state.focusedDisplay);
    });
  }

  document.addEventListener('keydown', function (event) {
    if (event.ctrlKey && event.altKey && (event.key === 'f' || event.key === 'F')) {
      event.preventDefault();
      triggerCursorRadar(state.focusedDisplay);
    } else if (event.ctrlKey && event.altKey && (event.key === 'm' || event.key === 'M')) {
      event.preventDefault();
      state.deskMode = state.deskMode === 'daily' ? 'dual' : 'daily';
      renderDeskSimulator();
    } else if (event.ctrlKey && event.altKey && event.key === 'Home') {
      event.preventDefault();
      state.focusedDisplay = 'primary';
      renderDeskSimulator();
      triggerCursorRadar('primary');
    }
  });

  /* ==================== SPLIT-SPEAKER STEREO & UNIFIED VOLUME ==================== */

  var volumeSlider = document.getElementById('volumeSlider');
  var panSlider = document.getElementById('panSlider');
  var boostSlider = document.getElementById('boostSlider');
  var muteToggleBtn = document.getElementById('muteToggleBtn');
  var bufferButtons = document.querySelectorAll('[data-buffer]');
  var stereoTestBtn = document.getElementById('stereoTestBtn');

  var volumeReadout = document.getElementById('volumeReadout');
  var panReadout = document.getElementById('panReadout');
  var boostReadout = document.getElementById('boostReadout');
  var bufferReadout = document.getElementById('bufferReadout');
  var leftGainReadout = document.getElementById('leftGainReadout');
  var rightGainReadout = document.getElementById('rightGainReadout');
  var meterLeftBar = document.getElementById('meterLeftBar');
  var meterRightBar = document.getElementById('meterRightBar');
  var meterLeftPct = document.getElementById('meterLeftPct');
  var meterRightPct = document.getElementById('meterRightPct');
  var waveLeft = document.getElementById('waveLeft');
  var waveRight = document.getElementById('waveRight');
  var sweetSpotMarker = document.getElementById('sweetSpotMarker');
  var sweetSpotLabel = document.getElementById('sweetSpotLabel');
  var audioSyncStatus = document.getElementById('audioSyncStatus');
  var speakerLeft = document.getElementById('speakerLeft');
  var speakerRight = document.getElementById('speakerRight');

  function renderAudioStage() {
    var effectiveVol = state.muted ? 0 : state.volume;
    var panNorm = state.pan / 100; // -1..1
    var leftPanFactor = panNorm > 0 ? (1 - panNorm * 0.65) : 1;
    var rightPanFactor = panNorm < 0 ? (1 + panNorm * 0.65) : 1;
    var boostFactor = 1 + (state.boostDb / 12) * 0.42;

    var leftLevel = Math.min(100, Math.round(effectiveVol * leftPanFactor));
    var rightLevel = Math.min(100, Math.round(effectiveVol * rightPanFactor * boostFactor));

    if (volumeReadout) {
      volumeReadout.textContent = state.muted ? '0% (Muted)' : state.volume + '%';
    }
    if (muteToggleBtn) {
      muteToggleBtn.setAttribute('aria-pressed', String(state.muted));
      muteToggleBtn.textContent = state.muted ? t('audio.mutedBtn') : t('audio.muteBtn');
    }

    if (panReadout) {
      if (state.pan === 0) {
        panReadout.textContent = t('audio.panCenter');
      } else {
        var side = state.pan < 0 ? 'L' : 'R';
        panReadout.textContent = side + ' ' + Math.abs(panNorm).toFixed(2);
      }
    }

    if (boostReadout) {
      boostReadout.textContent = '+' + state.boostDb.toFixed(1) + ' dB';
    }

    var frames = Math.round(48 * state.bufferMs);
    if (bufferReadout) {
      bufferReadout.textContent = state.bufferMs + ' ms · ' + frames.toLocaleString('en-US') + ' frames';
    }

    bufferButtons.forEach(function (btn) {
      var active = Number(btn.getAttribute('data-buffer')) === state.bufferMs;
      btn.classList.toggle('is-active', active);
      btn.setAttribute('aria-checked', String(active));
    });

    if (leftGainReadout) {
      var leftDb = panNorm > 0 ? (-panNorm * 9).toFixed(1) : '0.0';
      leftGainReadout.textContent = leftDb + ' dB';
    }
    if (rightGainReadout) {
      var netRightDb = state.boostDb + (panNorm < 0 ? panNorm * 9 : 0);
      rightGainReadout.textContent = (netRightDb >= 0 ? '+' : '') + netRightDb.toFixed(1) + ' dB';
    }

    if (meterLeftBar) meterLeftBar.style.width = leftLevel + '%';
    if (meterRightBar) meterRightBar.style.width = rightLevel + '%';
    if (meterLeftPct) meterLeftPct.textContent = leftLevel + '%';
    if (meterRightPct) meterRightPct.textContent = rightLevel + '%';

    if (waveLeft) {
      waveLeft.style.setProperty('--wave-scale', (0.65 + (leftLevel / 100) * 0.65).toFixed(2));
      waveLeft.style.setProperty('--wave-opacity', (0.14 + (leftLevel / 100) * 0.72).toFixed(2));
    }
    if (waveRight) {
      waveRight.style.setProperty('--wave-scale', (0.65 + (rightLevel / 100) * 0.65).toFixed(2));
      waveRight.style.setProperty('--wave-opacity', (0.14 + (rightLevel / 100) * 0.72).toFixed(2));
    }

    var markerPct = 50 + panNorm * 38;
    if (sweetSpotMarker) {
      sweetSpotMarker.style.left = markerPct.toFixed(1) + '%';
    }
    if (sweetSpotLabel) {
      if (Math.abs(state.pan) <= 5) {
        sweetSpotLabel.textContent = t('audio.sweetSpotCentered');
      } else if (state.pan < 0) {
        sweetSpotLabel.textContent = t('audio.sweetSpotLeft');
      } else {
        sweetSpotLabel.textContent = t('audio.sweetSpotRight');
      }
    }

    if (audioSyncStatus) {
      if (state.lang === 'zh') {
        audioSyncStatus.textContent = state.muted
          ? '主音量已静音 · Windows 与 macOS 同步静音 · 缓冲 ' + state.bufferMs + ' ms (' + frames + ' 帧)'
          : '音量追踪同步中：Windows ' + state.volume + '% <-> macOS 聚合输出 · 缓冲 ' + state.bufferMs + ' ms (' + frames + ' 帧)';
      } else {
        audioSyncStatus.textContent = state.muted
          ? 'Master volume muted on Windows and macOS Aggregate · Buffer ' + state.bufferMs + ' ms (' + frames.toLocaleString('en-US') + ' frames)'
          : 'Volume tracking active: Windows ' + state.volume + '% synced to macOS Aggregate · Buffer ' + state.bufferMs + ' ms (' + frames.toLocaleString('en-US') + ' frames)';
      }
    }
  }

  function playSubtleStereoTone(panValue, frequency) {
    try {
      var AudioCtx = window.AudioContext || window.webkitAudioContext;
      if (!AudioCtx) return;
      var ctx = new AudioCtx();
      var osc = ctx.createOscillator();
      var gain = ctx.createGain();
      var panner = ctx.createStereoPanner ? ctx.createStereoPanner() : null;

      osc.type = 'sine';
      osc.frequency.setValueAtTime(frequency, ctx.currentTime);
      gain.gain.setValueAtTime(0.0001, ctx.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.06, ctx.currentTime + 0.04);
      gain.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + 0.36);

      osc.connect(gain);
      if (panner) {
        panner.pan.setValueAtTime(panValue, ctx.currentTime);
        gain.connect(panner);
        panner.connect(ctx.destination);
      } else {
        gain.connect(ctx.destination);
      }

      osc.start();
      osc.stop(ctx.currentTime + 0.38);
      setTimeout(function () {
        if (ctx.close) ctx.close();
      }, 450);
    } catch (_) {}
  }

  if (volumeSlider) {
    volumeSlider.addEventListener('input', function () {
      state.volume = Number(volumeSlider.value);
      if (state.volume > 0 && state.muted) state.muted = false;
      renderAudioStage();
    });
  }

  if (panSlider) {
    panSlider.addEventListener('input', function () {
      state.pan = Number(panSlider.value);
      renderAudioStage();
    });
  }

  if (boostSlider) {
    boostSlider.addEventListener('input', function () {
      state.boostDb = Number(boostSlider.value);
      renderAudioStage();
    });
  }

  if (muteToggleBtn) {
    muteToggleBtn.addEventListener('click', function () {
      state.muted = !state.muted;
      renderAudioStage();
    });
  }

  bufferButtons.forEach(function (btn) {
    btn.addEventListener('click', function () {
      state.bufferMs = Number(btn.getAttribute('data-buffer')) || 48;
      renderAudioStage();
    });
  });

  if (stereoTestBtn) {
    stereoTestBtn.addEventListener('click', function () {
      if (state.sweeping) return;
      state.sweeping = true;
      var labelSpan = stereoTestBtn.querySelector('span');
      if (labelSpan) labelSpan.textContent = t('audio.testing');

      if (speakerLeft) speakerLeft.classList.add('is-sweeping');
      if (!state.muted) playSubtleStereoTone(-0.9, 440);

      setTimeout(function () {
        if (speakerLeft) speakerLeft.classList.remove('is-sweeping');
        if (speakerRight) speakerRight.classList.add('is-sweeping');
        if (!state.muted) playSubtleStereoTone(0.9, 554.37);
      }, 440);

      setTimeout(function () {
        if (speakerRight) speakerRight.classList.remove('is-sweeping');
        state.sweeping = false;
        if (labelSpan) labelSpan.textContent = t('audio.testBtn');
      }, 920);
    });
  }

  /* ==================== NATIVE MACOS APP SHOWCASE ==================== */

  var macosShowcase = document.getElementById('macosShowcase');
  var shotButtons = document.querySelectorAll('[data-shot-view]');
  var nativeScreenshotImg = document.getElementById('nativeScreenshotImg');
  var nativeFallback = document.getElementById('nativeFallback');
  var fallbackPopover = document.getElementById('fallbackPopover');
  var fallbackSetup = document.getElementById('fallbackSetup');

  function showFallbackView() {
    if (nativeScreenshotImg) nativeScreenshotImg.hidden = true;
    if (nativeFallback) nativeFallback.hidden = false;
    if (fallbackPopover) fallbackPopover.hidden = state.shotView === 'setup';
    if (fallbackSetup) fallbackSetup.hidden = state.shotView !== 'setup';
  }

  function showRealScreenshot() {
    if (nativeScreenshotImg) nativeScreenshotImg.hidden = false;
    if (nativeFallback) nativeFallback.hidden = true;
  }

  function applyShotView(viewKey) {
    state.shotView = SHOT_MAP[viewKey] ? viewKey : 'light';
    if (macosShowcase) {
      macosShowcase.setAttribute('data-view', state.shotView);
    }

    shotButtons.forEach(function (btn) {
      var active = btn.getAttribute('data-shot-view') === state.shotView;
      btn.classList.toggle('is-active', active);
      btn.setAttribute('aria-selected', String(active));
    });

    showFallbackView();

    if (nativeScreenshotImg) {
      var nextSrc = SHOT_MAP[state.shotView];
      var probe = new Image();
      probe.onload = function () {
        if (state.shotView === viewKey && probe.naturalWidth > 0) {
          nativeScreenshotImg.src = nextSrc;
          showRealScreenshot();
        }
      };
      probe.onerror = function () {
        if (state.shotView === viewKey) {
          showFallbackView();
        }
      };
      probe.src = nextSrc;
    }
  }

  if (nativeScreenshotImg) {
    nativeScreenshotImg.addEventListener('error', showFallbackView);
    nativeScreenshotImg.addEventListener('load', function () {
      if (nativeScreenshotImg.naturalWidth > 0) {
        showRealScreenshot();
      }
    });
  }

  shotButtons.forEach(function (btn) {
    btn.addEventListener('click', function () {
      applyShotView(btn.getAttribute('data-shot-view'));
    });
  });

  /* ==================== INSTALL TABS & CLIPBOARD ==================== */

  var installButtons = document.querySelectorAll('[data-install-tab]');
  var copyCodeBtn = document.getElementById('copyCodeBtn');
  var copyCodeLabel = document.getElementById('copyCodeLabel');
  var codePanels = {
    macos: document.getElementById('codePanelMac'),
    windows: document.getElementById('codePanelWin'),
    pair: document.getElementById('codePanelPair')
  };

  function applyInstallTab(tabKey) {
    state.installTab = codePanels[tabKey] ? tabKey : 'macos';
    installButtons.forEach(function (btn) {
      var active = btn.getAttribute('data-install-tab') === state.installTab;
      btn.classList.toggle('is-active', active);
      btn.setAttribute('aria-selected', String(active));
    });
    Object.keys(codePanels).forEach(function (key) {
      if (codePanels[key]) {
        codePanels[key].hidden = key !== state.installTab;
      }
    });
  }

  installButtons.forEach(function (btn) {
    btn.addEventListener('click', function () {
      applyInstallTab(btn.getAttribute('data-install-tab'));
    });
  });

  if (copyCodeBtn) {
    copyCodeBtn.addEventListener('click', function () {
      var activePanel = codePanels[state.installTab];
      var text = activePanel ? activePanel.textContent.trim() : '';
      if (!text) return;

      var onSuccess = function () {
        if (copyCodeLabel) copyCodeLabel.textContent = t('install.copied');
        setTimeout(function () {
          if (copyCodeLabel) copyCodeLabel.textContent = t('install.copy');
        }, 1600);
      };

      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text).then(onSuccess).catch(function () {});
      } else {
        var area = document.createElement('textarea');
        area.value = text;
        area.setAttribute('readonly', '');
        area.style.position = 'fixed';
        area.style.opacity = '0';
        document.body.appendChild(area);
        area.select();
        try {
          document.execCommand('copy');
          onSuccess();
        } catch (_) {}
        document.body.removeChild(area);
      }
    });
  }

  /* ==================== INITIAL HYDRATION ==================== */

  var savedTheme = 'light';
  var savedLang = 'en';
  try {
    savedTheme = localStorage.getItem('crossdesk_theme') || 'light';
    savedLang = localStorage.getItem('crossdesk_lang') || 'en';
  } catch (_) {}

  applyTheme(savedTheme);
  applyLanguage(savedLang);
  applyShotView('light');
  applyInstallTab('macos');
})();
