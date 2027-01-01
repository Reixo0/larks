// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get shellPresentationDesktop => '桌面视图';

  @override
  String get shellPresentationMobile => '移动视图';

  @override
  String get homeResizeWidget => '调整小组件大小';

  @override
  String get homeFolderDefaultName => '文件夹';

  @override
  String get homeFolderGames => '游戏';

  @override
  String get homeFolderInternet => '网络';

  @override
  String get homeFolderOffice => '办公';

  @override
  String get homeFolderGraphics => '图形';

  @override
  String get homeFolderMedia => '影音';

  @override
  String get homeFolderDevelopment => '开发';

  @override
  String get homeFolderEducation => '教育';

  @override
  String get homeFolderScience => '科学';

  @override
  String get homeFolderSystem => '系统';

  @override
  String get homeFolderUtilities => '工具';

  @override
  String get homeFolderSettings => '设置';

  @override
  String get homeFolderRename => '重命名文件夹';

  @override
  String homeFolderApps(String name, int count) {
    return '$name，$count 个应用';
  }

  @override
  String get actionCancel => '取消';

  @override
  String get actionDismiss => '关闭';

  @override
  String get screenshotSelectionHint => '拖动以选择区域 · 按 Esc 取消';

  @override
  String get batteryCapacityUnavailable => '--';

  @override
  String get batteryCharging => '正在充电';

  @override
  String get batteryDischarging => '正在放电';

  @override
  String get batteryIdle => '空闲';

  @override
  String batteryLowNotificationBody(int percent) {
    return '电池电量仅剩 $percent%。请连接充电器。';
  }

  @override
  String get batteryLowNotificationTitle => '电池电量低';

  @override
  String get batteryCriticalNotificationTitle => '电池电量严重不足';

  @override
  String batteryStateAndPercent(String state, int percent) {
    return '$state $percent%';
  }

  @override
  String get batteryTitle => '电池';

  @override
  String get bluetoothAllow => '允许';

  @override
  String bluetoothAllowPairing(String deviceName) {
    return '允许 $deviceName 配对吗？';
  }

  @override
  String get bluetoothAllowService => '允许蓝牙服务吗？';

  @override
  String bluetoothAvailableSignal(int signal) {
    return '可用 · $signal dBm';
  }

  @override
  String get bluetoothBlocked => '已阻止';

  @override
  String get bluetoothCloseDetails => '关闭蓝牙详情';

  @override
  String get bluetoothCodeDisplayed => '已显示代码';

  @override
  String bluetoothConfirmCode(String code) {
    return '请确认两台设备均显示 $code。';
  }

  @override
  String bluetoothConfirmDevice(String deviceName) {
    return '确认 $deviceName';
  }

  @override
  String bluetoothConnectDeviceStatus(String deviceName, String status) {
    return '连接 $deviceName，$status';
  }

  @override
  String get bluetoothConnectedConfiguring => '已连接 · 正在配置服务';

  @override
  String bluetoothDevicesConnected(int count) {
    return '已连接设备：$count';
  }

  @override
  String get bluetoothDismissError => '关闭蓝牙错误';

  @override
  String bluetoothEnterPasskey(String deviceName) {
    return '输入 $deviceName 的配对密钥';
  }

  @override
  String bluetoothEnterPasskeyOnDevice(String deviceName) {
    return '在 $deviceName 上输入此配对密钥';
  }

  @override
  String bluetoothEnterPin(String deviceName) {
    return '输入 $deviceName 的 PIN';
  }

  @override
  String bluetoothEnterPinOnDevice(String deviceName) {
    return '在 $deviceName 上输入此 PIN';
  }

  @override
  String get bluetoothLoadingService => '正在加载蓝牙服务…';

  @override
  String get bluetoothNoAdapter => '没有蓝牙适配器';

  @override
  String get bluetoothNoAdapterDescription => '检测到适配器后，Larks 将启用这些控件。';

  @override
  String get bluetoothNoAdapterShort => '无适配器';

  @override
  String get bluetoothNoDevices => '未找到设备';

  @override
  String get bluetoothNoDevicesDescription => '开始扫描，并将另一台设备设为可发现。';

  @override
  String get bluetoothOff => '蓝牙已关闭';

  @override
  String get bluetoothOffDescription => '开启蓝牙以查看已配对和附近的设备。';

  @override
  String get bluetoothOperationFailed => '蓝牙无法完成请求。';

  @override
  String bluetoothPairDevice(String deviceName) {
    return '与 $deviceName 配对';
  }

  @override
  String get bluetoothPairedTrusted => '已配对 · 已信任';

  @override
  String get bluetoothPasskey => '蓝牙配对密钥';

  @override
  String get bluetoothPasskeyPrivacy => '配对密钥仅发送一次给 BlueZ，Larks 不会保留。';

  @override
  String bluetoothPasskeyProgress(String code, int enteredDigits) {
    return '$code · 已输入 6 位中的 $enteredDigits 位。';
  }

  @override
  String get bluetoothPasskeyRequirements => '请输入最多 6 位的数字配对密钥。';

  @override
  String get bluetoothPinCode => '蓝牙 PIN 码';

  @override
  String get bluetoothPinPrivacy => 'PIN 仅发送一次给 BlueZ，Larks 不会保留。';

  @override
  String get bluetoothPinRequirements => '请输入包含 1–16 个字符的 PIN。';

  @override
  String get bluetoothRecognizeDevice => '仅在你确认认识此设备时继续。';

  @override
  String get bluetoothReject => '拒绝';

  @override
  String bluetoothRemoveDevice(String deviceName) {
    return '移除 $deviceName';
  }

  @override
  String get bluetoothSameCode => '相同代码';

  @override
  String get bluetoothScanningDescription => '附近的设备将自动出现。';

  @override
  String get bluetoothServiceUnavailable => 'BlueZ 不可用';

  @override
  String get bluetoothServiceUnavailableDescription => '服务启动后，蓝牙控件将恢复。';

  @override
  String get bluetoothServiceUnavailableShort => '蓝牙不可用';

  @override
  String get bluetoothStopScanning => '停止扫描蓝牙设备';

  @override
  String bluetoothStopTrustingDevice(String deviceName) {
    return '不再信任 $deviceName';
  }

  @override
  String get bluetoothSubmit => '提交';

  @override
  String bluetoothTrustDevice(String deviceName) {
    return '信任 $deviceName';
  }

  @override
  String bluetoothTrustServiceDevice(String deviceName) {
    return '仅在你信任 $deviceName 时继续。';
  }

  @override
  String bluetoothWaitingForDevice(String code) {
    return '$code · 正在等待另一台设备。';
  }

  @override
  String get celsiusUnit => '°C';

  @override
  String get chargeProtocolFast => '快速';

  @override
  String get chargeProtocolPowerDelivery => 'PD';

  @override
  String get chargeProtocolPps => 'PPS';

  @override
  String get chargeProtocolVooc => 'VOOC';

  @override
  String get clipboardCloseHistory => '关闭剪贴板历史';

  @override
  String get clipboardClearAll => '全部清除';

  @override
  String get clipboardDelete => '删除';

  @override
  String get clipboardDeleteItem => '删除剪贴板项目';

  @override
  String get clipboardDragToClose => '将剪贴板托盘拖向屏幕边缘以关闭';

  @override
  String get clipboardEmptyDescription => '复制文本、图像或文件后，它们会出现在这里。';

  @override
  String get clipboardEmptyTitle => '尚未捕获任何内容';

  @override
  String get clipboardFileSelection => '文件选择';

  @override
  String get clipboardHistoryLockedDescription => '会话锁定时，剪贴板内容会保持隐藏。';

  @override
  String get clipboardHistoryLockedTitle => '历史记录已封存';

  @override
  String get clipboardImageFileThumbnail => '图像文件缩略图';

  @override
  String get clipboardImagePreview => '剪贴板图像预览';

  @override
  String get clipboardItemHint => '激活以粘贴到当前应用。拖动以投放。';

  @override
  String clipboardItemSemantics(String type, String preview) {
    return '$type剪贴板项目。$preview';
  }

  @override
  String get clipboardPin => '固定';

  @override
  String get clipboardPinItem => '固定剪贴板项目';

  @override
  String get clipboardNoSearchResultsDescription => '请尝试其他词语、文件类型或应用。';

  @override
  String get clipboardNoSearchResultsTitle => '未找到匹配项';

  @override
  String get clipboardPreviewUnavailable => '预览不可用';

  @override
  String get clipboardTypeFiles => '文件';

  @override
  String get clipboardTypeImage => '图像';

  @override
  String get clipboardTypeText => '文本';

  @override
  String get clipboardUnpin => '取消固定';

  @override
  String get clipboardUnpinItem => '取消固定剪贴板项目';

  @override
  String get clipboardUnavailableDescription => '原生历史记录服务没有响应。';

  @override
  String get clipboardUnavailableTitle => '剪贴板桥接不可用';

  @override
  String get commonBluetooth => '蓝牙';

  @override
  String get commonCancel => '取消';

  @override
  String get commonConnecting => '正在连接…';

  @override
  String get commonError => '错误';

  @override
  String get commonLimited => '受限';

  @override
  String get commonNotConnected => '未连接';

  @override
  String get commonOff => '关闭';

  @override
  String get commonOn => '开启';

  @override
  String get commonOnline => '在线';

  @override
  String get commonRetry => '重试';

  @override
  String get commonScanning => '正在扫描…';

  @override
  String commonTitleAndBody(String title, String body) {
    return '$title。$body';
  }

  @override
  String get commonUnavailable => '不可用';

  @override
  String get commonVolume => '音量';

  @override
  String get commonWifi => 'Wi-Fi';

  @override
  String desktopActivateWindow(String windowTitle) {
    return '激活 $windowTitle';
  }

  @override
  String get desktopAudioOutputDevicesUnavailable => '音频输出设备不可用。';

  @override
  String get desktopAudioOutputDeviceNotConnected => '未连接';

  @override
  String get desktopApplicationAudioUnavailable => '应用音频不可用。';

  @override
  String get desktopApplicationSuggestionsTitle => '建议';

  @override
  String get desktopCurrentUser => '用户';

  @override
  String get desktopMixerTitle => '混音器';

  @override
  String get desktopClearApplicationSearch => '清除应用搜索';

  @override
  String desktopConnectDevice(String deviceName) {
    return '连接 $deviceName';
  }

  @override
  String desktopDisconnectDevice(String deviceName) {
    return '断开 $deviceName';
  }

  @override
  String get desktopLoadingAudioOutputDevices => '正在加载输出设备…';

  @override
  String get desktopEnableBluetoothForDevices => '开启蓝牙以查看设备。';

  @override
  String get desktopGpuLabel => 'GPU';

  @override
  String get desktopGpuPresetAutomatic => '自动';

  @override
  String get desktopGpuPresetHigh => '高';

  @override
  String get desktopGpuPresetLow => '低';

  @override
  String desktopLaunchApplication(String applicationName) {
    return '启动 $applicationName';
  }

  @override
  String get desktopLoadingApplications => '正在加载应用…';

  @override
  String get desktopNoApplicationAudio => '没有应用正在播放音频。';

  @override
  String get desktopNoAudioOutputDevices => '未找到音频输出设备。';

  @override
  String get desktopNoApplicationsFound => '未找到应用';

  @override
  String get desktopOpenNotificationCenter => '打开通知中心';

  @override
  String desktopOpenNotificationCenterUnread(int count) {
    return '打开通知中心 · $count 条未读';
  }

  @override
  String get desktopOpenPowerControls => '打开电源控件';

  @override
  String get desktopPboBalanced => '均衡';

  @override
  String get desktopPboLabel => 'PBO';

  @override
  String get desktopPboPerformance => '性能';

  @override
  String get desktopPboSilent => '静音';

  @override
  String get desktopPowerModesTitle => '电源模式';

  @override
  String get desktopPowerModesUnavailable => '电源模式不可用。';

  @override
  String get desktopRefreshBluetooth => '刷新蓝牙设备';

  @override
  String get desktopRefreshPowerModes => '刷新电源模式';

  @override
  String desktopRestoreWindow(String windowTitle) {
    return '还原 $windowTitle';
  }

  @override
  String get desktopScanBluetooth => '扫描蓝牙设备';

  @override
  String get desktopSelectAudioOutputDevice => '选择音频输出设备';

  @override
  String get desktopScanningBluetoothDevices => '正在扫描蓝牙设备…';

  @override
  String get desktopSearchApplications => '搜索应用';

  @override
  String get desktopSystemProfile => '系统配置';

  @override
  String get desktopSystemProfileBalanced => '均衡';

  @override
  String get desktopSystemProfilePerformance => '性能';

  @override
  String get desktopSystemProfilePowerSaver => '节能';

  @override
  String get desktopTurnBluetoothOff => '关闭蓝牙';

  @override
  String get desktopTurnBluetoothOn => '开启蓝牙';

  @override
  String desktopVolumeForApplication(String applicationName) {
    return '$applicationName 的音量';
  }

  @override
  String frameMilliseconds(String value) {
    return '约 $value 毫秒';
  }

  @override
  String get frameMillisecondsUnavailable => '--.- 毫秒';

  @override
  String frameShellPhases(String build, String raster, String gap) {
    return 'UI $build  光栅 $raster  间隔 $gap';
  }

  @override
  String frameShellRendering(int refreshRate) {
    return 'SHELL · $refreshRate HZ · 渲染';
  }

  @override
  String frameShellStats(String average, String maximum, int overBudget) {
    return '平均 $average  最大 $maximum  超预算 $overBudget';
  }

  @override
  String get frameShellWaiting => 'SHELL · 等待';

  @override
  String launchOpeningApplication(String applicationName) {
    return '正在打开 $applicationName';
  }

  @override
  String localApplicationNotRegistered(String appId) {
    return '本地应用“$appId”未注册。';
  }

  @override
  String get lockAuthenticating => '正在验证…';

  @override
  String get lockAuthenticationResponse => '验证响应';

  @override
  String get lockAuthenticationUnavailable => '验证不可用。';

  @override
  String get lockCpuLabel => 'CPU';

  @override
  String get lockDesktopModeEnabled => '桌面模式已开启';

  @override
  String get lockDesktopPromptDescription => '输入密码以解锁此桌面会话。';

  @override
  String get lockIndicationCharged => '已充满';

  @override
  String lockIndicationCharging(int percent) {
    return '$percent% • 正在充电';
  }

  @override
  String lockIndicationChargingRapidly(int percent) {
    return '$percent% • 正在快速充电';
  }

  @override
  String lockIndicationChargingWirelessly(int percent) {
    return '$percent% • 正在无线充电';
  }

  @override
  String lockIndicationChargingTime(int percent, String time) {
    return '$percent% • 正在充电 • $time后充满';
  }

  @override
  String lockIndicationChargingRapidlyTime(int percent, String time) {
    return '$percent% • 正在快速充电 • $time后充满';
  }

  @override
  String lockIndicationChargingWirelesslyTime(int percent, String time) {
    return '$percent% • 正在无线充电 • $time后充满';
  }

  @override
  String durationShortHoursMinutes(int hours, int minutes) {
    return '$hours小时$minutes分钟';
  }

  @override
  String durationShortHours(int hours) {
    return '$hours小时';
  }

  @override
  String durationShortMinutes(int minutes) {
    return '$minutes分钟';
  }

  @override
  String get dynamicBarSaver => '省电';

  @override
  String get lockIndicationSwipeUp => '向上滑动即可打开';

  @override
  String get lockMetricUnavailable => '--';

  @override
  String get lockPamVerified => '身份已验证';

  @override
  String get lockPasswordObscured => '密码，已隐藏';

  @override
  String lockPerformanceMetric(String label, String value) {
    return '$label：$value';
  }

  @override
  String get lockPerformanceStatusLabel => '桌面性能状态';

  @override
  String get lockPleaseWait => '请稍候…';

  @override
  String lockRetryInSeconds(int seconds) {
    return '请在 $seconds 秒后重试';
  }

  @override
  String get lockScreenSemanticsLabel => '桌面锁屏';

  @override
  String get lockSignInSemantics => '登录 Larks';

  @override
  String lockTemperature(int temperature) {
    return '$temperature°C';
  }

  @override
  String get lockTryAgain => '重试';

  @override
  String get lockUnlock => '解锁';

  @override
  String get lockUnlockLarks => '解锁 Larks';

  @override
  String get lockWaitingForAuthentication => '正在等待验证…';

  @override
  String get lockWelcomeBack => '欢迎回来';

  @override
  String longDate(String weekday, int day, String month) {
    return '$month$day日 $weekday';
  }

  @override
  String get mediaControls => '媒体控件';

  @override
  String get mediaNext => '下一首';

  @override
  String get mediaNowPlaying => '正在播放';

  @override
  String get mediaPause => '暂停';

  @override
  String get mediaPlay => '播放';

  @override
  String get mediaPrevious => '上一首';

  @override
  String get metricCpu => 'CPU';

  @override
  String get monthApril => '四月';

  @override
  String get monthAugust => '八月';

  @override
  String get monthDecember => '十二月';

  @override
  String get monthFebruary => '二月';

  @override
  String get monthJanuary => '一月';

  @override
  String get monthJuly => '七月';

  @override
  String get monthJune => '六月';

  @override
  String get monthMarch => '三月';

  @override
  String get monthMay => '五月';

  @override
  String get monthNovember => '十一月';

  @override
  String get monthOctober => '十月';

  @override
  String get monthSeptember => '九月';

  @override
  String get notificationDismiss => '关闭通知';

  @override
  String get notificationGeneric => '通知';

  @override
  String notificationGroupCollapse(String applicationName) {
    return '收起$applicationName的通知';
  }

  @override
  String notificationGroupExpand(int count, String applicationName) {
    return '显示$applicationName的 $count 条通知';
  }

  @override
  String notificationGroupHeader(String applicationName, int count) {
    return '$applicationName · $count';
  }

  @override
  String notificationMessage(String sender, String text) {
    return '$sender：$text';
  }

  @override
  String get notificationNew => '新通知';

  @override
  String notificationOpen(String summary) {
    return '打开 $summary';
  }

  @override
  String notificationProgress(int percent) {
    return '进度：$percent%';
  }

  @override
  String notificationSemantics(String applicationName, String summary) {
    return '$applicationName：$summary';
  }

  @override
  String notificationSemanticsWithBody(
    String applicationName,
    String summary,
    String body,
  ) {
    return '$applicationName：$summary。$body';
  }

  @override
  String get notificationsAllQuiet => '一切安静';

  @override
  String get notificationsClearAll => '清除所有通知';

  @override
  String get notificationsCloseCenter => '关闭通知中心';

  @override
  String get notificationsDisableDoNotDisturb => '关闭免打扰';

  @override
  String get notificationsDoNotDisturbSemantics => '免打扰已开启。普通横幅将保持静默，重要通知仍可显示。';

  @override
  String get notificationsEmptyDescription => '新通知会出现在这里。';

  @override
  String get notificationsEnableDoNotDisturb => '开启免打扰';

  @override
  String get notificationsLoadingPolicy => '正在加载免打扰策略';

  @override
  String get notificationsLockPrivacy => '锁屏通知隐私';

  @override
  String get notificationsNone => '没有通知';

  @override
  String get notificationsOnLockScreen => '锁屏上';

  @override
  String get notificationsPreviewFull => '完整';

  @override
  String get notificationsPreviewHidden => '隐藏';

  @override
  String notificationsPreviewModeSemantics(String mode) {
    return '$mode锁屏预览';
  }

  @override
  String get notificationsQuietMode => '静默模式 · 重要提醒可以绕过';

  @override
  String get notificationsTitle => '通知';

  @override
  String notificationsUnread(int count) {
    return '未读通知：$count';
  }

  @override
  String numberValue(int value) {
    return '$value';
  }

  @override
  String get oskArrowDown => '下';

  @override
  String get oskArrowUp => '上';

  @override
  String get oskBackspace => '退格';

  @override
  String get oskCapsLock => '大写锁定';

  @override
  String get oskEnter => 'Enter';

  @override
  String get oskLetters => '字母';

  @override
  String get oskLettersKey => 'ABC';

  @override
  String get oskMoreSymbols => '更多符号';

  @override
  String get oskMoreSymbolsKey => '=<';

  @override
  String get oskNumbersAndSymbols => '数字和符号';

  @override
  String get oskNumbersAndSymbolsKey => '?123';

  @override
  String get oskShift => 'Shift';

  @override
  String get oskSpace => '空格';

  @override
  String outputBrightnessSemantics(String outputName) {
    return '$outputName 亮度';
  }

  @override
  String get outputVolumeSemantics => '输出音量';

  @override
  String get volumeRolesShow => '各类声音的音量';

  @override
  String get overviewNoWindows => '没有窗口';

  @override
  String get overviewScreenshot => 'Screenshot';

  @override
  String get overviewClear => 'Clear';

  @override
  String get overviewClearAll => 'Clear all';

  @override
  String percentCompact(int percent) {
    return '$percent%';
  }

  @override
  String get percentSign => '%';

  @override
  String percentValue(int percent) {
    return '百分之 $percent';
  }

  @override
  String get powerActionHibernate => '休眠';

  @override
  String get powerActionHibernateDescription => '将会话保存到磁盘';

  @override
  String get powerMenuLockdown => '锁定手机';

  @override
  String get powerMenuTorch => '手电筒';

  @override
  String get powerMenuRgbLights => 'RGB 灯光';

  @override
  String get powerMenuAirplane => '飞行模式';

  @override
  String get gameMenuQuit => 'Quit game';

  @override
  String get gameMenuQuitConfirm => 'Tap again to quit';

  @override
  String get gameMenuSteam => 'Back to Steam';

  @override
  String get gameMenuScreenshot => 'Screenshot';

  @override
  String get gameMenuRecord => 'Record screen';

  @override
  String get gameMenuRecordStop => 'Stop recording';

  @override
  String get gameMenuThisGame => 'This game';

  @override
  String get gameMenuBrightness => 'Brightness';

  @override
  String get gameMenuBrightnessSteady => 'Steady';

  @override
  String get gameMenuBrightnessAdaptive => 'Adaptive';

  @override
  String get gameMenuAwake => 'Keep screen on';

  @override
  String get gameMenuNotifications => 'Notifications';

  @override
  String get gameMenuNotificationsPopUp => 'Pop up';

  @override
  String get gameMenuNotificationsText => 'Text';

  @override
  String get gameMenuNotificationsNone => 'None';

  @override
  String get gameMenuPerformance => 'Performance';

  @override
  String get gameMenuEditSubtitle =>
      'Hold a tile to move it, tap it to remove it';

  @override
  String get gameMenuPad => 'Touch controls';

  @override
  String get gameMenuGraphics => 'Graphics';

  @override
  String get gameGraphicsFull => 'No limits';

  @override
  String get gameGraphicsNotSteam => 'In its games';

  @override
  String get gameGraphicsResolution => 'Resolution';

  @override
  String get gameGraphicsResolutionNote =>
      'Lower is easier on the battery and the heat, and less sharp.';

  @override
  String get gameGraphicsLiveNote =>
      'Takes effect at once. Lower is easier on the battery and the heat, and less sharp. An emulator also has a resolution setting of its own.';

  @override
  String get gameGraphicsRestartNote =>
      'The new resolution takes effect when the game starts again. Save first: restarting closes it.';

  @override
  String get gameGraphicsRestart => 'Restart game';

  @override
  String get gameGraphicsFrameRate => 'Frame rate limit';

  @override
  String get gameGraphicsNoLimit => 'No limit';

  @override
  String get gameGraphicsFrameRateNote => 'Takes effect at once.';

  @override
  String get gameGraphicsVsyncNote =>
      'Takes effect at once. If a game draws more than this, turn on V-Sync in its own settings.';

  @override
  String gameGraphicsFps(int fps) {
    return '$fps fps';
  }

  @override
  String get gamePadTriggersOnly => 'Triggers only';

  @override
  String get gamePadTriggerTouch => 'Touches the screen';

  @override
  String get gamePadTriggerTouchHint =>
      'Drag L and R to where they touch under Edit layout.';

  @override
  String get gamePadTouchLeft => 'Left trigger touch';

  @override
  String get gamePadTouchRight => 'Right trigger touch';

  @override
  String get gamePadTouchHint =>
      'Drag it to what the trigger should touch. It does not show while you play. Upright and sideways have their own places.';

  @override
  String get gamePadOn => 'On';

  @override
  String get gamePadOff => 'Off';

  @override
  String get gamePadEdit => 'Edit layout';

  @override
  String get gamePadShow => 'Show in this game';

  @override
  String get gamePadOpacity => 'Opacity';

  @override
  String get gamePadHides => 'Hide with a controller';

  @override
  String get gamePadHidden => 'Hidden now, because a controller is connected.';

  @override
  String get gamePadLabels => 'Button names';

  @override
  String get gamePadVibrate => 'Vibrate when pressed';

  @override
  String get gamePadGyro => 'Motion from the phone';

  @override
  String get gamePadLeftTrigger => 'Left shoulder trigger';

  @override
  String get gamePadRightTrigger => 'Right shoulder trigger';

  @override
  String get gamePadTriggerOff => 'Unchanged';

  @override
  String get gamePadStarting => 'Other games';

  @override
  String get gamePadStartingUse => 'Start new games with this';

  @override
  String get gamePadStartingDone => 'New games start with this';

  @override
  String get gamePadLayout => 'Controller layout';

  @override
  String get gamePadLayoutHint =>
      'Drag a control to move it, tap it to change it. Upright and sideways have their own layout.';

  @override
  String get gamePadAdd => 'Add';

  @override
  String get gamePadAddHint => 'What to add';

  @override
  String get gamePadReset => 'Reset';

  @override
  String get gamePadCancel => 'Cancel';

  @override
  String get gamePadSave => 'Save';

  @override
  String get gamePadSize => 'Size';

  @override
  String get gamePadDpad => 'D-pad';

  @override
  String get gamePadLeftStick => 'Left stick';

  @override
  String get gamePadRightStick => 'Right stick';

  @override
  String get gamePadStickIs => 'Stick';

  @override
  String get gamePadFloating => 'Starts anywhere in its area';

  @override
  String get gamePadFollows => 'Follows the finger';

  @override
  String get gamePadAreaHint =>
      'Drag the round corner to change the size of its area. While you play, the stick only shows under your finger. Add an area switch to turn it off for a moment.';

  @override
  String get gamePadAreas => 'Area switch';

  @override
  String get gamePadAreasHint =>
      'Turns the areas of the sticks off, to touch the game there, and on again. The sticks then stay in their places.';

  @override
  String get gamePadTouchpad => 'Touchpad';

  @override
  String get gamePadTouchpadClick => 'Touchpad button';

  @override
  String gamePadStickClick(String name) {
    return '$name (stick click)';
  }

  @override
  String get gamePadClick => 'Double-tap presses it';

  @override
  String get gamePadPresses => 'Presses (more than one is a combination)';

  @override
  String get gamePadBehaviour => 'When tapped';

  @override
  String get gamePadLatch => 'Stays down until tapped again';

  @override
  String get gamePadRemove => 'Remove';

  @override
  String get gamePadCopy => 'Copy';

  @override
  String get gameMenuOverlay => 'Stats overlay';

  @override
  String get gamePowerEco => 'Eco';

  @override
  String get gamePowerEcoAbout => 'Lower clocks, less heat, longer battery';

  @override
  String get gamePowerBalanced => 'Balanced';

  @override
  String get gamePowerBalancedAbout =>
      'The phone decides, as it does without a game';

  @override
  String get gamePowerHigh => 'Performance';

  @override
  String get gamePowerHighAbout =>
      'Quicker to react, with fan and liquid cooling on';

  @override
  String get gamePowerMax => 'Max';

  @override
  String get gamePowerMaxAbout =>
      'Highest clocks, with fan and pump at full speed';

  @override
  String get gamePowerUnlimited => 'Unlimited';

  @override
  String get gamePowerUnlimitedAbout =>
      'Max, without slowing down when the phone gets hot';

  @override
  String get gamePowerCustom => 'Custom';

  @override
  String get gamePowerCustomAbout => 'Your own limits for this game';

  @override
  String get gamePowerCpu => 'CPU limit';

  @override
  String get gamePowerCpuPrime => 'Prime CPU limit';

  @override
  String get gamePowerGpu => 'GPU limit';

  @override
  String get gamePowerLights => 'Lights';

  @override
  String get gamePowerAuto => 'Auto';

  @override
  String get gamePowerOff => 'Off';

  @override
  String get gamePowerLow => 'Low';

  @override
  String get gamePowerFanHigh => 'High';

  @override
  String get gamePowerOn => 'On';

  @override
  String get gamePowerLower => 'Lower';

  @override
  String get gamePowerRaise => 'Raise';

  @override
  String get gamePowerHeat =>
      'The phone still slows down by itself when it gets too hot';

  @override
  String get gamePowerUnlimitedHeat =>
      'The phone can get too hot to hold. It only slows down to protect itself, and drains the battery faster.';

  @override
  String get gameStatsOff => 'Off';

  @override
  String get gameStatsOffAbout => 'Nothing over the game';

  @override
  String get gameStatsFps => 'Frame rate';

  @override
  String get gameStatsFpsAbout => 'Only the frame rate';

  @override
  String get gameStatsBar => 'Bar';

  @override
  String get gameStatsBarAbout => 'One line with load, heat and power';

  @override
  String get gameStatsDetailed => 'Detailed';

  @override
  String get gameStatsDetailedAbout =>
      'The same as a list, with the frame time and the lowest, average and highest FPS';

  @override
  String get gameStatsFull => 'Full';

  @override
  String get gameStatsFullAbout =>
      'Everything, with a graph of the frame times';

  @override
  String get gameStatsCustom => 'Custom';

  @override
  String get gameStatsCustomAbout => 'What you pick below, for every game';

  @override
  String get gameStatsLayout => 'Layout';

  @override
  String get gameStatsLine => 'One line';

  @override
  String get gameStatsList => 'List';

  @override
  String get gameStatsShown => 'Show';

  @override
  String get gameStatsRange => 'Min/avg/max';

  @override
  String get gameStatsFrame => 'Frame';

  @override
  String get gameStatsCpuLoad => 'CPU load';

  @override
  String get gameStatsCpuClock => 'CPU clock';

  @override
  String get gameStatsCpuHeat => 'CPU temperature';

  @override
  String get gameStatsGpuLoad => 'GPU load';

  @override
  String get gameStatsGpuClock => 'GPU clock';

  @override
  String get gameStatsGpuHeat => 'GPU temperature';

  @override
  String get gameStatsPhoneHeat => 'Phone temperature';

  @override
  String get gameStatsBattery => 'Battery';

  @override
  String get gameStatsBatteryHeat => 'Battery temperature';

  @override
  String get gameStatsFrameTime => 'Frame time';

  @override
  String get gameStatsGraph => 'Frame graph';

  @override
  String get gameStatsHold =>
      'Hold the stats to move them. Touches on them do not reach the game.';

  @override
  String get gameStatsHeatNote => 'Heat is slowing this part down';

  @override
  String get gameStatsPhone => 'Phone';

  @override
  String get gameStatsPower => 'Power';

  @override
  String get gameStatsMemory => 'RAM';

  @override
  String get gameStatsFan => 'Fan';

  @override
  String get lockPinAfterLockdown => '锁定手机后需要输入 PIN 码';

  @override
  String get powerActionLock => '锁定';

  @override
  String get powerActionLockDescription => '立即保护会话';

  @override
  String get powerActionLogOut => '注销';

  @override
  String get powerActionLogOutDescription => '关闭 Larks 会话';

  @override
  String get powerActionPowerOff => '关机';

  @override
  String get powerActionPowerOffDescription => '关闭计算机';

  @override
  String get powerActionRestart => '重启';

  @override
  String get powerActionRestartDescription => '重新启动计算机';

  @override
  String get powerActionSuspend => '挂起';

  @override
  String get powerActionSuspendDescription => '在内存中保留会话';

  @override
  String get powerMenuSlidePowerOff => '滑动以关机';

  @override
  String get powerMenuSlideRestart => '滑动以重启';

  @override
  String get powerMenuTitle => '电源菜单';

  @override
  String get powerMenuWorking => '请稍候…';

  @override
  String get qsEditTiles => '编辑图块';

  @override
  String get qsEditSubtitle => '选择图块以重新排列和调整大小';

  @override
  String get qsEditRemove => '移除';

  @override
  String get qsEditReset => '重置';

  @override
  String get qsEditBack => '返回';

  @override
  String get qsEditAddTile => '添加图块';

  @override
  String get qsEditResizeTile => '调整图块大小';

  @override
  String get qsCategoryConnectivity => '连接';

  @override
  String get qsCategoryUtilities => '实用工具';

  @override
  String get qsCategoryDisplay => '显示';

  @override
  String get powerMenuArrange => '排列图块';

  @override
  String get powerMenuAddActions => '添加操作';

  @override
  String get powerMenuEdit => '编辑';

  @override
  String get powerMenuDone => '完成';

  @override
  String get powerMenuRemove => '移除';

  @override
  String get powerMenuResize => '调整大小';

  @override
  String get powerMenuScreenshot => '屏幕截图';

  @override
  String powerAuthenticationRequired(String description) {
    return '需要验证 · $description';
  }

  @override
  String powerBlockedBy(String blocker) {
    return '某个应用正在阻止此操作：$blocker';
  }

  @override
  String get powerConfirmLogOutBody => '图形会话将结束。继续前请保存已打开应用中的工作。';

  @override
  String get powerConfirmLogOutTitle => '注销 Larks？';

  @override
  String get powerConfirmPowerOffBody => '所有应用将关闭，计算机将关机。';

  @override
  String get powerConfirmPowerOffTitle => '关闭计算机？';

  @override
  String get powerConfirmRestartBody => '所有应用将关闭，操作系统将重新启动。';

  @override
  String get powerConfirmRestartTitle => '重新启动计算机？';

  @override
  String get powerPermissionDenied => '未获此会话授权';

  @override
  String get powerPermissionUnavailable => '会话服务不可用';

  @override
  String get powerPermissionUnsupported => '此系统不支持';

  @override
  String get powerSessionBusy => '正在完成系统请求…';

  @override
  String get powerSessionClose => '关闭电源和会话控件';

  @override
  String get powerSessionDescription => '选择 Larks 要执行的操作';

  @override
  String get powerSessionLoading => '正在读取系统能力和阻止项…';

  @override
  String get powerSessionRefresh => '刷新电源能力';

  @override
  String get powerSessionRequestError => '系统无法完成请求。';

  @override
  String get powerSessionSemantics => '电源和会话控件';

  @override
  String get powerSessionTitle => '电源与会话';

  @override
  String get powerSessionUnavailable => '系统电源控件不可用。锁定和注销仍由 Larks 本地处理。';

  @override
  String powerWatts(int watts) {
    return '$watts W';
  }

  @override
  String get quickSettingsAutoRotate => '自动旋转';

  @override
  String quickSettingsActiveApps(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个应用正在运行',
    );
    return '$_temp0';
  }

  @override
  String get activeAppsTitle => '活跃应用';

  @override
  String get activeAppsMessage => '这些应用在您不使用时仍在运行，可能会消耗电量。';

  @override
  String get activeAppsStop => '停止';

  @override
  String get activeAppsStopped => '已停止';

  @override
  String get notificationsClearAllButton => '全部清除';

  @override
  String get notificationSettingsButton => '通知设置';

  @override
  String get notificationSectionSilent => '静音';

  @override
  String get notificationTimeNow => '刚刚';

  @override
  String notificationTimeMinutes(int count) {
    return '$count分钟';
  }

  @override
  String notificationTimeHours(int count) {
    return '$count小时';
  }

  @override
  String notificationTimeDays(int count) {
    return '$count天';
  }

  @override
  String get quickSettingsWifiHint => '点按网络即可连接';

  @override
  String get quickSettingsSeeAll => '查看全部';

  @override
  String get quickSettingsSaved => '已保存';

  @override
  String get quickSettingsDone => '完成';

  @override
  String quickSettingsItemSettings(String name) {
    return '$name的设置';
  }

  @override
  String get quickSettingsBluetoothHint => '点按设备即可连接或断开';

  @override
  String get quickSettingsUseBluetooth => '使用蓝牙';

  @override
  String get quickSettingsPairNewDevice => '与新设备配对';

  @override
  String get quickSettingsBluetoothActive => '使用中';

  @override
  String quickSettingsBluetoothActiveBattery(String level) {
    return '使用中，电池电量：$level';
  }

  @override
  String quickSettingsBluetoothBattery(String level) {
    return '电池电量：$level';
  }

  @override
  String get quickSettingsBluetoothDisconnecting => '正在断开连接…';

  @override
  String get quickSettingsFlashlight => '手电筒';

  @override
  String get flashlightStrengthTitle => '手电筒亮度';

  @override
  String get flashlightStrengthTurnOn => '开启';

  @override
  String get flashlightStrengthTurnOff => '关闭';

  @override
  String get quickSettingsScreenRecording => '屏幕录制';

  @override
  String get quickSettingsRecording => '正在录制';

  @override
  String get quickSettingsBalanced => '均衡';

  @override
  String get quickSettingsExtraDim => '极暗';

  @override
  String get quickSettingsNightLight => '夜间模式';

  @override
  String get quickSettingsDarkTheme => '深色主题';

  @override
  String quickSettingsUntil(String time) {
    return '直到 $time';
  }

  @override
  String quickSettingsOnAt(String time) {
    return '$time 开启';
  }

  @override
  String get quickSettingsUntilSunrise => '直到日出';

  @override
  String get quickSettingsOnAtSunset => '日落时开启';

  @override
  String get quickSettingsBatterySaver => '省电';

  @override
  String get quickSettingsHighPerformance => '高性能';

  @override
  String get settingsApplicationSemanticsLabel => 'Larks 设置';

  @override
  String get settingsApplicationTitle => '设置';

  @override
  String get settingsAvailable => '可用';

  @override
  String get settingsBluetoothUnavailable => '蓝牙控件不可用。';

  @override
  String get settingsBrightness => '亮度';

  @override
  String get settingsConnected => '已连接';

  @override
  String settingsShortcutApplicationTarget(String desktopFileId) {
    return '应用 · $desktopFileId';
  }

  @override
  String get settingsShortcutGestureThreeFingerSwipeUp => '三指向上轻扫';

  @override
  String get settingsShortcutGestureThreeFingerSwipeLeft => '三指向左轻扫';

  @override
  String get settingsShortcutGestureThreeFingerSwipeRight => '三指向右轻扫';

  @override
  String get settingsShortcutGestureFourFingerSwipeLeft => '四指向左轻扫';

  @override
  String get settingsShortcutGestureFourFingerSwipeRight => '四指向右轻扫';

  @override
  String get settingsShortcutGestureFourFingerSwipeUp => '四指向上轻扫';

  @override
  String get settingsShortcutGestureFourFingerSwipeDown => '四指向下轻扫';

  @override
  String get settingsShortcutInputCategoryModifier => '修饰键';

  @override
  String get settingsShortcutInputCategoryNavigation => '导航';

  @override
  String get settingsShortcutInputCategoryEditing => '编辑';

  @override
  String get settingsShortcutInputCategoryPunctuation => '标点';

  @override
  String get settingsShortcutInputCategoryFunction => '功能键';

  @override
  String get settingsShortcutInputCategoryMedia => '媒体';

  @override
  String get settingsShortcutInputCategoryHardware => '硬件';

  @override
  String get settingsShortcutInputCategorySpecial => '特殊键';

  @override
  String get settingsShortcutInputCategoryGesture => '手势';

  @override
  String get settingsShortcutActionShutdown => '关机';

  @override
  String get settingsShortcutActionOpenApplications => '打开应用列表';

  @override
  String get settingsShortcutActionOpenDashboard => '打开仪表板';

  @override
  String get settingsShortcutActionOpenSettings => '打开设置';

  @override
  String get settingsShortcutActionOpenOverview => '打开概览';

  @override
  String get settingsShortcutActionToggleVerticalMaximize => '垂直最大化';

  @override
  String get settingsShortcutActionWindowSwitcher => '切换窗口';

  @override
  String get settingsShortcutActionOpenClipboard => '打开剪贴板';

  @override
  String get settingsShortcutActionCaptureRegion => '截取区域';

  @override
  String get settingsShortcutActionCloseWindow => '关闭窗口';

  @override
  String get settingsShortcutActionMinimizeWindow => '最小化窗口';

  @override
  String get settingsShortcutActionMinimizeAllWindows => '最小化所有窗口';

  @override
  String get settingsShortcutActionToggleMaximize => '最大化或还原';

  @override
  String get settingsShortcutActionToggleFullscreen => '进入或退出全屏';

  @override
  String get settingsShortcutActionToggleWindowAlwaysOnTop => '置顶或取消置顶窗口';

  @override
  String get settingsShortcutActionReleasePointer => '释放指针';

  @override
  String get settingsShortcutActionLockScreen => '锁定屏幕';

  @override
  String get settingsShortcutActionVolumeUp => '增大音量';

  @override
  String get settingsShortcutActionVolumeDown => '减小音量';

  @override
  String get settingsShortcutActionVolumeMute => '静音或取消静音';

  @override
  String get settingsShortcutActionBrightnessUp => '提高亮度';

  @override
  String get settingsShortcutActionBrightnessDown => '降低亮度';

  @override
  String get settingsShortcutActionNextKeyboardLayout => '下一个键盘布局';

  @override
  String get settingsShortcutActionPreviousKeyboardLayout => '上一个键盘布局';

  @override
  String get settingsShortcutActionFocusLeft => '聚焦左侧窗口';

  @override
  String get settingsShortcutActionFocusRight => '聚焦右侧窗口';

  @override
  String get settingsShortcutActionFocusUp => '聚焦上方窗口';

  @override
  String get settingsShortcutActionFocusDown => '聚焦下方窗口';

  @override
  String get settingsShortcutActionPreviousWorkspace => '上一个工作区';

  @override
  String get settingsShortcutActionNextWorkspace => '下一个工作区';

  @override
  String get settingsShortcutActionMoveToPreviousWorkspace => '将窗口移至上一个工作区';

  @override
  String get settingsShortcutActionMoveToNextWorkspace => '将窗口移至下一个工作区';

  @override
  String settingsShortcutActionSwitchWorkspace(int workspace) {
    return '切换到工作区 $workspace';
  }

  @override
  String settingsShortcutActionMoveToWorkspace(int workspace) {
    return '将窗口移至工作区 $workspace';
  }

  @override
  String workspaceLabel(int workspace) {
    return 'Workspace $workspace';
  }

  @override
  String get workspaceActive => 'active';

  @override
  String get workspaceOccupied => 'occupied';

  @override
  String get workspaceEmpty => 'empty';

  @override
  String get settingsNoBluetoothDevices => '未找到蓝牙设备。';

  @override
  String get settingsPaired => '已配对';

  @override
  String settingsPercent(int percent) {
    return '$percent%';
  }

  @override
  String shortDate(String weekday, int day, String month) {
    return '$month$day日 $weekday';
  }

  @override
  String get statusUnknown => '未知';

  @override
  String temperatureCelsius(int temperature) {
    return '$temperature°C';
  }

  @override
  String get thermalSensorCpu => 'CPU';

  @override
  String get thermalSensorExp2 => 'EXP2';

  @override
  String get thermalSensorPmic => 'PMIC';

  @override
  String get thermalSensorSvooc => 'SVOOC';

  @override
  String timeHoursMinutes(String hour, String minute) {
    return '$hour:$minute';
  }

  @override
  String get valueUnavailable => '--.-';

  @override
  String get volumeTitle => '音量';

  @override
  String get wallpaperAllDisplays => '所有显示器';

  @override
  String get wallpaperApplyAllDisplays => '应用到所有显示器';

  @override
  String wallpaperApplyCandidate(String wallpaperName) {
    return '应用 $wallpaperName';
  }

  @override
  String wallpaperApplyDisplay(String displayName) {
    return '应用到 $displayName';
  }

  @override
  String get wallpaperCloseSelector => '关闭壁纸选择器';

  @override
  String get wallpaperDarkness => '壁纸暗度';

  @override
  String get wallpaperDarknessShort => '暗度';

  @override
  String get wallpaperDecodeError => '无法解码此壁纸。';

  @override
  String get wallpaperDefault => '默认';

  @override
  String wallpaperDimensions(int width, int height) {
    return '$width × $height';
  }

  @override
  String get wallpaperFinding => '正在查找壁纸…';

  @override
  String wallpaperFolderHint(String directory) {
    return '将您自己的壁纸添加到 $directory。';
  }

  @override
  String get wallpaperImageServerUnavailable => '在线壁纸不可用。本地壁纸仍可使用。';

  @override
  String get wallpaperPreviousPage => '上一页壁纸';

  @override
  String get wallpaperNextPage => '下一页壁纸';

  @override
  String wallpaperPageNumber(int page) {
    return '第 $page 页';
  }

  @override
  String wallpaperPageOfTotal(int page, int total) {
    return '第 $page 页，共 $total 页';
  }

  @override
  String get wallpaperLayout => '预览布局';

  @override
  String get wallpaperLayoutGallery => '画廊';

  @override
  String get wallpaperLayoutGalleryDescription => '显示完整壁纸预览';

  @override
  String get wallpaperLayoutStrips => '条带';

  @override
  String get wallpaperLayoutStripsDescription => '显示裁剪的壁纸条带';

  @override
  String get wallpaperMobileBackToSelection => '返回壁纸选择';

  @override
  String get wallpaperMobileCenterPosition => '居中';

  @override
  String get wallpaperMobileChoose => '选择壁纸';

  @override
  String get wallpaperMobileDone => '完成';

  @override
  String get wallpaperMobileHideControls => '隐藏控件';

  @override
  String get wallpaperMobileHorizontalPosition => '水平';

  @override
  String get wallpaperMobilePosition => '位置';

  @override
  String get wallpaperMobilePositionHint => '拖动壁纸，然后微调其位置';

  @override
  String get wallpaperMobileShowControls => '显示控件';

  @override
  String get wallpaperMobileTitle => '壁纸';

  @override
  String get wallpaperMobileVerticalPosition => '垂直';

  @override
  String get wallpaperNoneFound => '未找到壁纸';

  @override
  String get wallpaperSearchHint => '搜索壁纸';

  @override
  String get wallpaperSearchSemantics => '搜索壁纸';

  @override
  String get wallpaperServiceUnavailable => '壁纸服务不可用';

  @override
  String get wallpaperSpanAlignment => '图像位置';

  @override
  String get wallpaperTarget => '目标';

  @override
  String get weekdayFriday => '星期五';

  @override
  String get weekdayMonday => '星期一';

  @override
  String get weekdaySaturday => '星期六';

  @override
  String get weekdaySunday => '星期日';

  @override
  String get weekdayThursday => '星期四';

  @override
  String get weekdayTuesday => '星期二';

  @override
  String get weekdayWednesday => '星期三';

  @override
  String get wifiHardwareDisabled => 'Wi-Fi 硬件已禁用';

  @override
  String get wifiLimitedConnection => '连接受限';

  @override
  String get wifiLoadingService => '正在加载网络服务…';

  @override
  String get wifiLocalConnection => '本地网络';

  @override
  String get wifiLocalOnly => '仅本地';

  @override
  String wifiNamedStatus(String networkName, String status) {
    return '$networkName · $status';
  }

  @override
  String get wifiNoAdapter => '没有 Wi-Fi 适配器';

  @override
  String get wifiOff => 'Wi-Fi 已关闭';

  @override
  String get wifiServiceUnavailableShort => '网络不可用';

  @override
  String get wifiSignInRequired => '需要登录';

  @override
  String windowSwitcherSelected(String windowTitle) {
    return '已选择 $windowTitle';
  }

  @override
  String windowUntitled(int windowId) {
    return '窗口 $windowId';
  }

  @override
  String get lockFingerprintNotRecognized => '未识别指纹';

  @override
  String get mobileData => '移动数据';

  @override
  String get mobileConnected => '已连接';

  @override
  String get mobileDisconnected => '未连接';

  @override
  String get mobileUnavailable => '移动网络不可用';

  @override
  String get mobileChangeFailed => '无法更改移动数据';

  @override
  String get simPinEnter => '输入 SIM 卡 PIN 码';

  @override
  String get simPinLengthHint => '请输入 4 到 8 位数字的 PIN 码。';

  @override
  String get simPukRequired => 'SIM 卡需要 PUK。请联系运营商。';

  @override
  String get simLocked => 'SIM 卡已锁定';

  @override
  String get keyguardNoSim => '无 SIM 卡';

  @override
  String get keyguardNoService => '无服务';

  @override
  String simPinRetries(int count) {
    return '剩余 $count 次尝试';
  }

  @override
  String get settingsShortcutActionResizeGrowWidth => '增加窗口宽度';

  @override
  String get settingsShortcutActionResizeShrinkWidth => '减小窗口宽度';

  @override
  String get settingsShortcutActionResizeGrowHeight => '增加窗口高度';

  @override
  String get settingsShortcutActionResizeShrinkHeight => '减小窗口高度';

  @override
  String get settingsShortcutActionResetWindowHeight => '重置窗口高度';

  @override
  String get settingsShortcutActionResetWindowWidth => '重置窗口宽度';

  @override
  String get settingsShortcutProviderUnavailable => '提供方不可用';

  @override
  String get polkitTitle => '确认是您本人';

  @override
  String get polkitRunCommandAsAdministrator => '需要管理员身份验证。';

  @override
  String polkitRunCommandAsUser(String user) {
    return '以 $user 身份运行此命令需要进行身份验证。';
  }

  @override
  String get polkitAuthenticationRequired => '需要进行身份验证。';

  @override
  String get polkitAuthenticationUnavailable => '身份验证不可用。';

  @override
  String get polkitPassword => '密码';

  @override
  String get polkitVerifying => '正在验证…';

  @override
  String get polkitPreparing => '正在准备…';

  @override
  String get polkitCapsLock => '大写锁定';

  @override
  String get polkitConfirm => '确认';

  @override
  String get polkitContinue => '继续';

  @override
  String get polkitClose => '关闭';

  @override
  String get polkitLocked => '已暂时锁定';

  @override
  String get accessAllow => '允许';

  @override
  String get accessAllowOnce => '仅允许这一次';

  @override
  String get accessAlwaysAllow => '始终允许';

  @override
  String get accessDecline => '拒绝';

  @override
  String get accessNeverAllow => '始终拒绝';

  @override
  String get accessDeclineOnce => '仅拒绝这一次';

  @override
  String get accessUnknownApp => '某个应用';

  @override
  String get inputDeckPointerSpeed => '指针速度';

  @override
  String get inputDeckNaturalScroll => '自然滚动';

  @override
  String get inputDeckTouchpad => '触控板';

  @override
  String get touchpadPhoneMode => '手机模式';

  @override
  String get touchpadScreenOff => '关闭屏幕';

  @override
  String get touchpadScreenOffHint => '双击以打开屏幕';

  @override
  String get touchpadPointer => '指针';

  @override
  String get touchpadStats => '状态';

  @override
  String get touchpadKeyboard => '键盘';

  @override
  String get touchpadHide => '隐藏触控板';

  @override
  String get touchpadShow => '显示触控板';

  @override
  String get touchpadLauncher => '应用抽屉';

  @override
  String get touchpadPanel => '快速设置';

  @override
  String get touchpadLeft => '左键';

  @override
  String get touchpadMiddle => '中键';

  @override
  String get touchpadRight => '右键';

  @override
  String get touchpadBack => '返回';

  @override
  String get touchpadHome => '主屏幕';

  @override
  String get touchpadRecents => '最近任务';

  @override
  String get inputDeckTouchpadHint => '触控板。单指移动指针，轻点单击，双指滚动或轻点以右键单击，双击并按住以拖动。';

  @override
  String get lockEnterPassword => '输入密码';

  @override
  String get lockBack => '返回';

  @override
  String get lockClickToUnlock => '点击解锁';

  @override
  String get lockPreviewHint => '预览：未锁定。按 Esc 关闭。';

  @override
  String get lockPreviewAction => '预览锁屏';

  @override
  String get lockEnterPin => '输入 PIN 码';

  @override
  String lockEnterPinToOpen(String applicationName) {
    return '输入 PIN 码以打开$applicationName';
  }

  @override
  String get lockPinObscured => 'PIN 码，已隐藏';

  @override
  String get lockUsePassword => '使用密码';

  @override
  String get lockWrongPinTryAgain => 'PIN 码错误，请重试。';

  @override
  String get lockUsePin => '使用 PIN 码';

  @override
  String timeTwelveHour(String hour, String minute, String period) {
    return '$period$hour:$minute';
  }

  @override
  String get timeMorning => '上午';

  @override
  String get timeAfternoon => '下午';

  @override
  String get settingsPermissionsKeyboardShortcutsTitle => '键盘快捷键';

  @override
  String get colorTuningAction => '调整色彩';

  @override
  String get colorTuningDesktop => '桌面';

  @override
  String get colorTuningNoApp => '点按一个窗口';

  @override
  String get colorTuningBase => '风格';

  @override
  String get colorTuningNoBase => '无';

  @override
  String get colorTuningBefore => '调色前';

  @override
  String get colorTuningReset => '重置';

  @override
  String get colorTuningClose => '关闭';

  @override
  String get colorTuningShadows => '阴影';

  @override
  String get colorTuningMidtones => '中间调';

  @override
  String get colorTuningHighlights => '高光';

  @override
  String get colorTuningExposure => '曝光';

  @override
  String get colorTuningContrast => '对比度';

  @override
  String get colorTuningSaturation => '饱和度';

  @override
  String get colorTuningVibrance => '自然饱和度';

  @override
  String get colorTuningWarmth => '色温';

  @override
  String get colorTuningTint => '色调';

  @override
  String get colorTuningFailed => '无法更改色彩。';

  @override
  String get colorPresetWarm => '暖调';

  @override
  String get colorPresetCool => '冷调';

  @override
  String get colorPresetLogix => 'Logix';

  @override
  String get colorPresetMatte => '哑光';

  @override
  String get colorPresetFilm => '胶片';

  @override
  String get colorPresetNight => '夜色';

  @override
  String get colorPresetMono => '黑白';

  @override
  String get colorTuningPresets => '预设';

  @override
  String get moveToMonitor => '移到显示器';

  @override
  String get privacyMicrophoneInUse => '麦克风正在使用';

  @override
  String get privacyCameraInUse => '相机正在使用';

  @override
  String get privacyLocationInUse => '位置信息正在使用';

  @override
  String get privacyDialogTitle => '麦克风、摄像头和位置信息';

  @override
  String get privacyDialogSubtitle => '近期应用使用情况';

  @override
  String get privacyCamera => '摄像头';

  @override
  String get privacyMicrophone => '麦克风';

  @override
  String get privacyLocation => '位置信息';

  @override
  String privacyInUseBy(String apps) {
    return '正被$apps使用';
  }

  @override
  String get privacyInUse => '正在使用';

  @override
  String get privacyCloseApp => '关闭此应用';

  @override
  String get privacyManageAccess => '管理访问权限';

  @override
  String get notificationGutsDefault => '默认';

  @override
  String get notificationGutsDefaultSummary => '可能会响铃或振动（取决于设备设置）';

  @override
  String get notificationGutsSilent => '静音';

  @override
  String get notificationGutsSilentSummary => '不发出提示音也不振动';

  @override
  String get notificationGutsDismiss => '关闭';

  @override
  String get notificationGutsTurnOff => '关闭通知';

  @override
  String get notificationGutsDone => '完成';

  @override
  String get notificationGutsNotConfigurable => '无法修改这些通知。';

  @override
  String get notificationGutsSettings => '通知设置';

  @override
  String get notificationSnooze => '延后';

  @override
  String get notificationSnoozeFor => '延后时间';

  @override
  String notificationSnoozeMinutes(int count) {
    return '$count 分钟';
  }

  @override
  String notificationSnoozeHours(int count) {
    return '$count 小时';
  }

  @override
  String get volumePanelPlaysOn => 'Audio will play on';

  @override
  String get volumePanelThisPhone => 'This phone';

  @override
  String get mediaOutputConnectDevice => '连接设备';

  @override
  String get mediaOutputSpeakersAndDisplays => '音箱和显示屏';

  @override
  String get mediaOutputWiredHeadphone => '有线耳机';

  @override
  String get mediaOutputExternalDevice => '外部设备';

  @override
  String get volumePanelMedia => 'Media';

  @override
  String get volumePanelCall => 'Call';

  @override
  String get volumePanelRing => 'Ring';

  @override
  String get volumePanelNotification => 'Notification';

  @override
  String get volumePanelAlarm => 'Alarm';

  @override
  String get volumePanelSettings => 'Settings';

  @override
  String get volumePanelDone => 'Done';

  @override
  String get volumeRingerNormal => 'Ring';

  @override
  String get volumeRingerVibrate => 'Vibrate';

  @override
  String get volumeRingerSilent => 'Mute';

  @override
  String get quickSettingsHotspot => '热点';

  @override
  String get quickSettingsVpn => 'VPN';

  @override
  String get quickSettingsAlarm => '闹钟';

  @override
  String get quickSettingsDoNotDisturb => '勿扰';

  @override
  String quickSettingsHotspotDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 台设备',
    );
    return '$_temp0';
  }

  @override
  String get quickSettingsVpnConnectTitle => '连接到 VPN';

  @override
  String get quickSettingsNfc => 'NFC';

  @override
  String get quickSettingsCompass => '指南针';

  @override
  String get quickSettingsCompassInit => '正在初始化…';

  @override
  String quickSettingsCompassValue(String degrees, String direction) {
    return '$degrees° $direction';
  }

  @override
  String get quickSettingsCoolingFan => '散热风扇';

  @override
  String get quickSettingsLiquidCooling => '液冷';

  @override
  String get quickSettingsCoolingAuto => '自动';

  @override
  String get quickSettingsCoolingOff => '关闭';

  @override
  String get quickSettingsGameMode => '游戏模式';

  @override
  String get quickSettingsAirplane => '飞行模式';

  @override
  String get quickSettingsAdaptiveBrightness => '自动调节亮度';

  @override
  String quickSettingsDataUsedToday(String amount, String network) {
    return '今天已使用 $amount（$network）';
  }

  @override
  String quickSettingsDataUsedThisWeek(String amount, String network) {
    return '本周已使用 $amount（$network）';
  }

  @override
  String get quickSettingsDataDefault => '数据';

  @override
  String get quickSettingsInternet => '互联网';

  @override
  String get quickSettingsWifiIsOff => 'WLAN 已关闭';

  @override
  String get quickSettingsSearchingNetworks => '正在搜索网络…';

  @override
  String get quickSettingsNoOtherNetworks => '没有其他可用网络';

  @override
  String get quickSettingsNoNetworks => '没有可用网络';

  @override
  String get quickSettingsMobileDataOff => '移动数据网络不会自动连接';

  @override
  String get quickSettingsMobileNoConnection => '无网络连接';

  @override
  String quickSettingsMobileSummary(String state, String type) {
    return '$state / $type';
  }

  @override
  String get quickSettingsEnable5g => '启用 5G';

  @override
  String quickSettingsHotspotConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已连接 $count 台设备',
    );
    return '$_temp0';
  }

  @override
  String get quickSettingsTurnOffAirplane => '关闭飞行模式';

  @override
  String get quickSettingsMobileDataOffTitle => '要关闭移动数据网络吗？';

  @override
  String quickSettingsMobileDataOffMessage(String carrier) {
    return '您将无法通过$carrier使用移动数据或互联网，只能通过 WLAN 连接到互联网。';
  }

  @override
  String get quickSettingsYourCarrier => '您的运营商';

  @override
  String get quickSettingsTurnOff => '关闭';

  @override
  String get quickSettingsMobileDataOnTitle => '要开启移动数据网络吗？';

  @override
  String get quickSettingsMobileDataOnMessage => '使用移动数据网络可能会根据您的移动服务套餐产生费用。';

  @override
  String get quickSettingsTurnOn => '开启';

  @override
  String get clipboardEditDone => '完成';

  @override
  String clipboardEditSource(String appName) {
    return '来自$appName';
  }

  @override
  String get clipboardShare => '分享';

  @override
  String get homeMenuAppInfo => '应用信息';

  @override
  String get homeMenuAdd => '添加到主屏幕';

  @override
  String get homeMenuRemove => '移除';

  @override
  String get homeMenuUninstall => '卸载';

  @override
  String get homeMenuNewWindow => '新建窗口';

  @override
  String get homeMenuCustomize => '自定义';

  @override
  String get homeOptionWallpaper => '壁纸与样式';

  @override
  String get homeOptionWidgets => '微件';

  @override
  String get homeOptionGlance => '概览';

  @override
  String get homeWidgetsSearch => '搜索';

  @override
  String get homeWidgetsNone => '没有可用的微件';

  @override
  String get homeWidgetsNoMatch => '未找到微件';

  @override
  String homeWidgetsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个微件',
    );
    return '$_temp0';
  }

  @override
  String get homeWidgetAdd => '添加';

  @override
  String get homeWidgetAdjust => '微件设置';

  @override
  String get homeOptionApps => '应用列表';

  @override
  String get homeOptionSettings => '主屏幕设置';

  @override
  String get homeOptionSystemSettings => '系统设置';

  @override
  String get homeOptionLock => '锁定主屏幕';

  @override
  String get homeOptionUnlock => '解锁主屏幕';

  @override
  String get glanceBatteryLow => '电池电量低';

  @override
  String get glanceTorchOn => '手电筒已开启';

  @override
  String get glanceTorchOff => '点按即可关闭';

  @override
  String glanceChargingTime(int level, String time) {
    return '$level% — $time后充满';
  }

  @override
  String glanceDateTime(int day, String month, String time) {
    return '$month$day日 $time';
  }

  @override
  String get weatherClear => '晴';

  @override
  String get weatherMostlyClear => '大部晴朗';

  @override
  String get weatherPartlyCloudy => '局部多云';

  @override
  String get weatherCloudy => '多云';

  @override
  String get weatherFog => '雾';

  @override
  String get weatherDrizzle => '毛毛雨';

  @override
  String get weatherRain => '雨';

  @override
  String get weatherHeavyRain => '大雨';

  @override
  String get weatherSleet => '雨夹雪';

  @override
  String get weatherSnow => '雪';

  @override
  String get weatherStorm => '雷暴';

  @override
  String get launcherAllApps => '所有应用';

  @override
  String get launcherTabCategories => '类别';

  @override
  String get launcherTabTiles => '磁贴';

  @override
  String get launcherTabAll => 'A–Z';

  @override
  String get launcherFolderHint => '按住一个应用并拖放到另一个应用上即可创建文件夹';

  @override
  String get launcherFolderDragHint => '拖动应用可移动位置，拖出文件夹可将其移出';

  @override
  String get launcherCategoryProductivity => '效率与财务';

  @override
  String get launcherCategoryInternet => '互联网';

  @override
  String get launcherCategoryCommunication => '通讯';

  @override
  String get launcherCategoryGames => '游戏';

  @override
  String get launcherCategoryMedia => '音乐与视频';

  @override
  String get launcherCategoryPhotos => '照片与图像';

  @override
  String get launcherCategoryDevelopment => '开发';

  @override
  String get launcherCategoryUtilities => '实用工具';

  @override
  String get launcherCategorySystem => '系统';

  @override
  String get launcherCategoryAndroid => 'Android 应用';

  @override
  String get launcherCategoryOther => '其他';

  @override
  String get desktopMenuPin => '添加到任务栏';

  @override
  String get desktopMenuUnpin => '从任务栏移除';

  @override
  String get desktopMenuNewWindow => '新窗口';

  @override
  String get desktopMenuOpen => '打开';

  @override
  String get desktopMenuCloseWindow => '关闭窗口';

  @override
  String get desktopMenuCloseAll => '关闭所有窗口';

  @override
  String get desktopMenuWallpaper => '更换壁纸';

  @override
  String get desktopMenuSettings => '设置';

  @override
  String get desktopMenuShowDesktop => '显示桌面';

  @override
  String get desktopQuickSettingsEdit => '编辑磁贴';

  @override
  String get desktopSoundSettings => '声音设置';

  @override
  String get desktopCalendarTitle => '日历';

  @override
  String get desktopCalendarOpen => '打开日历';

  @override
  String get desktopCalendarPrevious => '上一个';

  @override
  String get desktopCalendarNext => '下一个';

  @override
  String get desktopClipboardTitle => '剪贴板';

  @override
  String get desktopBack => '返回';

  @override
  String get desktopShowOverview => '显示所有窗口';

  @override
  String get desktopWindowFullScreen => '全屏';

  @override
  String get desktopWindowMaximize => '最大化';

  @override
  String get desktopWindowResize => '调整大小';

  @override
  String get desktopMenuTaskbar => '任务栏设置';

  @override
  String get taskbarHide => '隐藏任务栏';

  @override
  String get deskMenuNewFolder => '新建文件夹';

  @override
  String get deskMenuArrange => '按名称排列';

  @override
  String get deskMenuWidgets => '小部件';

  @override
  String get deskMenuLock => '锁定布局';

  @override
  String get deskMenuUnlock => '解锁布局';

  @override
  String get deskMenuAdd => '添加到桌面';

  @override
  String get deskMenuRemove => '从桌面移除';

  @override
  String get deskMenuRename => '重命名';

  @override
  String get deskMenuTrashEmpty => '清空回收站';

  @override
  String get deskTrash => '回收站';

  @override
  String get deskTrashConfirm => '永久删除全部内容';

  @override
  String get deskSoundOutput => '输出';

  @override
  String get deskSoundInput => '输入';

  @override
  String get deskSoundPlaysOn => '音频播放设备';

  @override
  String get deskSoundMic => '当前麦克风';

  @override
  String get deskSoundConnect => '连接设备';

  @override
  String get deskFolderName => '编辑名称';

  @override
  String get deskFolderEmpty => '将应用拖到文件夹上';

  @override
  String get deskClock => '时钟';

  @override
  String get deskWidgetsWaiting => '正在启动 Android…';

  @override
  String get deskAdd => '新建桌面';

  @override
  String get deskRemove => '移除桌面';

  @override
  String deskNumber(int number) {
    return '桌面 $number';
  }

  @override
  String get clipboardTitle => '剪贴板';

  @override
  String get shortcutListSystem => '系统';

  @override
  String get shortcutListWindows => '窗口';

  @override
  String get shortcutListDesks => '桌面';

  @override
  String get shortcutListInput => '输入';

  @override
  String get shortcutListApps => '应用';

  @override
  String get shortcutListCustomize => '自定义';

  @override
  String get shortcutListSearch => '搜索快捷键';

  @override
  String get shortcutListEmpty => '没有快捷键';

  @override
  String get screenshotModeWindow => '窗口';

  @override
  String get screenshotModeArea => '区域';

  @override
  String get screenshotModeScreen => '全屏';
}
