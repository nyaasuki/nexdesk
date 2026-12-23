// nexdesk UI text. Kept here instead of src/lang/*.rs so that upstream
// translation updates keep merging cleanly. Chinese and English for now.

import 'package:flutter_hbb/models/platform_model.dart';

bool? _zhCache;

bool nxIsChinese() {
  if (_zhCache != null) return _zhCache!;
  var lang = bind.mainGetLocalOption(key: 'lang');
  if (lang.isEmpty || lang == 'default') {
    lang = localeName.toString();
  }
  _zhCache = lang.toLowerCase().startsWith('zh');
  return _zhCache!;
}

/// Call after the user changes the app language.
void nxResetLanguageCache() => _zhCache = null;

/// `nxT('key')` -> text in the current language (English as fallback).
/// `{}` placeholders are filled from [args] in order.
String nxT(String key, [List<Object> args = const []]) {
  final entry = _strings[key];
  var s = entry == null ? key : (nxIsChinese() ? entry.$1 : entry.$2);
  for (final a in args) {
    s = s.replaceFirst('{}', a.toString());
  }
  return s;
}

const Map<String, (String, String)> _strings = {
  // onboarding: choose
  'ob_title': ('你想怎么用 nexdesk？', 'How will you use nexdesk?'),
  'ob_subtitle': (
    '之后随时可以在 Dock 的“+”里添加服务器。',
    'You can add a server any time from the + in the dock.'
  ),
  'ob_server': ('连接自己的服务器', 'Connect my server'),
  'ob_server_desc': ('登录后所有设备自动同步。', 'Sign in to sync your devices.'),
  'ob_assist': ('请别人协助', 'Get help'),
  'ob_assist_desc': ('复制一段代码发给对方。', 'Copy a code and send it.'),
  'ob_skip': ('跳过', 'Skip'),
  'ob_skip_desc': ('直接进入首页。', 'Go to the home page.'),
  'ob_back': ('返回', 'Back'),
  'ob_cancel': ('取消', 'Cancel'),
  'ob_continue': ('继续', 'Continue'),
  'ob_done': ('完成', 'Done'),

  // onboarding: server address
  'srv_title': ('添加服务器', 'Add a server'),
  'srv_subtitle': (
    '填服务器的域名。用的是纯 IP 也可以，但连接不加密。',
    'Enter the server\'s domain. A bare IP works too, but without encryption.'
  ),
  'srv_address': ('服务器地址', 'Server address'),
  'srv_address_hint': ('desk.example.com', 'desk.example.com'),
  'srv_checking': ('正在连接服务器…', 'Contacting the server…'),
  'srv_unreachable': (
    '连不上这台服务器。请检查地址，以及服务器的 21114 端口或 HTTPS 是否开放。',
    'Can\'t reach this server. Check the address and that port 21114 or HTTPS is open.'
  ),
  'assist_invalid': (
    '这个链接已失效，请让对方重新发一个。',
    'This link no longer works. Ask for a new one.'
  ),
  'assist_toosoon': (
    '刚刚已经求助过，请稍等一分钟。',
    'You just asked for help; wait a minute.'
  ),
  'srv_not_nexdesk': (
    '这个地址不是 nexdesk 服务器。',
    'This address is not a nexdesk server.'
  ),
  'srv_insecure': (
    '这台服务器没有用 HTTPS，登录密码会以明文在网络上传输。建议给服务器配一个域名和证书（见部署说明）。',
    'This server doesn\'t use HTTPS, so your password would travel unencrypted. Give the server a domain and certificate (see the setup guide).'
  ),
  'srv_insecure_ok': ('我了解风险，继续', 'I understand, continue'),
  'srv_empty': ('请填写服务器地址', 'Enter the server address'),

  // onboarding: sign in / setup / register
  'auth_login_title': ('登录 {}', 'Sign in to {}'),
  'auth_login_subtitle': (
    '用这台服务器上的账号登录。没有账号请找服务器管理员。',
    'Use your account on this server. No account? Ask the server\'s administrator.'
  ),
  'auth_setup_title': ('初始化 {}', 'Set up {}'),
  'auth_setup_subtitle': (
    '这台服务器还没有管理员。在服务器上运行 docker logs nexdesk-hbbs 找到初始化码，填在这里，你就是管理员。',
    'This server has no administrator yet. Run docker logs nexdesk-hbbs on the server to find the setup code; entering it makes you the administrator.'
  ),
  'auth_register_title': ('注册账号', 'Create an account'),
  'auth_register_subtitle': (
    '用管理员发给你的注册邀请码创建账号。邀请码只能用一次，24 小时内有效。',
    'Use the invite code your administrator gave you. It works once, within 24 hours.'
  ),
  'auth_username': ('用户名', 'Username'),
  'auth_password': ('密码', 'Password'),
  'auth_password_again': ('再输一次密码', 'Repeat password'),
  'auth_display_name': ('昵称（可选）', 'Nickname (optional)'),
  'auth_setup_code': ('初始化码', 'Setup code'),
  'auth_invite_code': ('注册邀请码', 'Invite code'),
  'auth_login': ('登录', 'Sign in'),
  'auth_setup': ('成为管理员', 'Become administrator'),
  'auth_register': ('注册并登录', 'Create and sign in'),
  'auth_have_invite': ('我有注册邀请码', 'I have an invite code'),
  'auth_have_account': ('已有账号，去登录', 'I have an account'),
  'auth_skip_login': ('只连这台服务器，先不登录', 'Use this server without signing in'),
  'auth_password_mismatch': ('两次输入的密码不一样', 'The passwords don\'t match'),
  'auth_password_short': ('密码至少 8 位', 'At least 8 characters'),
  'auth_fill_all': ('请填完整', 'Please fill in every field'),

  // onboarding: assist
  'assist_title': ('请别人协助', 'Get help'),
  'assist_subtitle': (
    '复制对方发来的那段话，再点下面的按钮。',
    'Copy the message they sent, then press the button.'
  ),

  // errors from the server (nexdesk API messages)
  'Wrong username or password': ('用户名或密码错误', 'Wrong username or password'),
  'Wrong setup code': ('初始化码不对', 'Wrong setup code'),
  'Invite is invalid, used or expired': (
    '邀请码无效、已被使用或已过期',
    'Invite is invalid, used or expired'
  ),
  'Username is taken': ('用户名已被占用', 'Username is taken'),
  'This account is disabled': ('这个账号已被停用', 'This account is disabled'),
  'This server is already set up': (
    '这台服务器已经有管理员了，请直接登录',
    'This server already has an administrator; sign in instead'
  ),
  'Password must be at least 8 characters': (
    '密码至少 8 位',
    'Password must be at least 8 characters'
  ),
  'Username must be 2-32 English letters, digits, \'_\', \'-\' or \'.\'': (
    '用户名为 2–32 位英文字母、数字或 _ - .',
    'Username must be 2-32 English letters, digits, \'_\', \'-\' or \'.\''
  ),
  'Current password is wrong': ('当前密码不对', 'Current password is wrong'),
  'Display name is too long': ('昵称太长', 'Nickname is too long'),
  'Name is too long': ('名字太长', 'Name is too long'),
  'Password is too long': ('密码太长', 'Password is too long'),
  'Unknown user': ('没有这个账号', 'Unknown user'),
  'You can\'t delete your own account': (
    '不能删除自己的账号',
    'You can\'t delete your own account'
  ),
  'at most 5 links': (
    '最多同时有 5 个一次性链接，先作废一个',
    'You can have at most 5 one-time links; revoke one first'
  ),
  'at most 10 links': (
    '最多 10 个求助入口，先作废一个',
    'You can have at most 10 ask-for-help links; revoke one first'
  ),
  'Forbidden': ('没有权限', 'Not allowed'),
  'Not found': ('找不到', 'Not found'),
  // common
  'common.ok': ('好', 'OK'),
  'common.close': ('关闭', 'Close'),
  'common.cancel': ('取消', 'Cancel'),
  // session (controller side)
  'session.connecting': ('正在连接 {}', 'Connecting to {}'),
  'session.step.find': ('找到设备', 'Find the device'),
  'session.step.secure': ('建立加密连接', 'Set up an encrypted connection'),
  'session.step.accept': ('等对方点允许', 'Wait for them to allow'),
  'session.waited': ('已等 {} 秒', '{} s'),
  'session.password.title': ('输入 {} 的密码', 'Password for {}'),
  'session.password.text': (
    '设置里的固定密码或一次性密码都行。',
    'Its fixed password or one-time password.'
  ),
  'session.password': ('密码', 'Password'),
  'session.password.wrong': ('密码不对', 'Wrong password'),
  'session.remember': ('记住这台设备的密码', 'Remember password for this device'),
  'session.connect': ('连接', 'Connect'),
  'session.loggingIn': ('正在登录…', 'Signing in…'),
  'session.denied.title': ('{} 没有允许', '{} didn\'t allow it'),
  'session.denied.text': (
    '对方点了“拒绝”，或者没有回应。',
    'They declined, or didn\'t answer.'
  ),
  'session.askAgain': ('再问一次', 'Ask again'),
  'session.offline.title': ('连不上 {}', 'Can\'t reach {}'),
  'session.offline.text': ('它现在离线。', 'It\'s offline.'),
  'session.closed.title': ('连接已断开', 'Disconnected'),
  'session.closed.text': (
    '{} 那边结束了控制。用了 {} 分钟。',
    '{} ended the session after {} min.'
  ),
  'session.closed.text0': ('{} 那边结束了控制。', '{} ended the session.'),
  'session.reconnect': ('重新连接', 'Reconnect'),
  'session.disconnect': ('断开', 'Disconnect'),
  'toolbar.monitors': ('显示器', 'Displays'),
  'toolbar.display': ('画面', 'Display'),
  'toolbar.input': ('键盘和鼠标', 'Keyboard and mouse'),
  'toolbar.actions': ('操作', 'Actions'),
  'toolbar.files': ('传文件', 'Files'),
  'toolbar.chat': ('聊天', 'Chat'),
  'toolbar.more': ('更多', 'More'),
  'toolbar.fullscreen': ('全屏', 'Full screen'),
  'toolbar.exitFullscreen': ('退出全屏', 'Exit full screen'),
  'toolbar.minimize': ('最小化', 'Minimize'),
  'toolbar.record': ('录屏', 'Record'),
  'toolbar.stopRecord': ('停止录屏', 'Stop recording'),
  'install.title': ('安装 {}', 'Install {}'),
  'install.where': ('安装位置', 'Location'),
  'install.change': ('更改', 'Change'),
  'install.options': ('选项', 'Options'),
  'install.startMenu': ('加到开始菜单', 'Add to the Start menu'),
  'install.desktop': ('加到桌面', 'Add to the desktop'),
  'install.printer': ('安装 {} 打印机', 'Install the {} printer'),
  'install.license': ('开源许可 AGPL-3.0', 'Open source, AGPL-3.0'),
  'install.run': ('不安装，直接用', 'Use without installing'),
  'install.go': ('安装', 'Install'),
  'cm.idle': ('没有人连接', 'No one is connected'),
  'cm.left': ('{} 已断开', '{} disconnected'),
  'cm.control': ('{} 正在控制这台电脑', '{} is controlling this computer'),
  'cm.files': ('{} 正在传文件', '{} is transferring files'),
  'cm.camera': ('{} 正在看摄像头', '{} is viewing the camera'),
  'cm.terminal': ('{} 正在用终端', '{} is using the terminal'),
  'cm.tunnel': ('{} 正在用端口转发', '{} is forwarding a port'),
  'cm.ask.control': ('{} 想控制这台电脑', '{} wants to control this computer'),
  'cm.ask.files': ('{} 想传文件', '{} wants to transfer files'),
  'cm.ask.camera': ('{} 想看摄像头', '{} wants to view the camera'),
  'cm.ask.terminal': ('{} 想用终端', '{} wants to use the terminal'),
  'cm.ask.tunnel': ('{} 想用端口转发', '{} wants to forward a port'),
  'cm.may.keyboard': ('键盘和鼠标', 'Keyboard and mouse'),
  'cm.may.clipboard': ('剪贴板', 'Clipboard'),
  'cm.may.file': ('复制粘贴文件', 'Copy and paste files'),
  'cm.may.audio': ('声音', 'Sound'),
  'cm.may.recording': ('录屏', 'Recording'),
  'cm.may.restart': ('重启这台电脑', 'Restart this computer'),
  'cm.may.blockInput': ('禁止我操作', 'Block my input'),
  'cm.may.privacy': ('让这块屏幕黑屏', 'Blank this screen'),
  'cm.mic': ('麦克风', 'Microphone'),
  'cm.allow': ('允许', 'Allow'),
  'cm.answer': ('接听', 'Answer'),
  'cm.decline': ('拒绝', 'Decline'),
  'cm.elevate': ('用管理员权限', 'Run as administrator'),
  'cm.allowElevate': ('用管理员权限允许', 'Allow as administrator'),
  'cm.chat': ('聊天', 'Chat'),
  'cm.log': ('记录', 'Log'),
  'cm.log.empty': ('还没有文件', 'No files yet'),
  'cm.log.received': ('收到', 'Received'),
  'cm.log.sent': ('发出', 'Sent'),
  'cm.log.deleted': ('删除', 'Deleted'),
  'cm.log.created': ('新建文件夹', 'New folder'),
  'cm.log.renamed': ('重命名', 'Renamed'),
  'chat.hint': ('输入消息', 'Message'),
  'tunnel.title': ('端口转发 · {}', 'Port forwarding · {}'),
  'tunnel.rdpTitle': ('远程桌面 · {}', 'Remote Desktop · {}'),
  'tunnel.keepOpen': ('关掉窗口就停止', 'Stops when this window closes'),
  'tunnel.localPort': ('本机端口', 'Local port'),
  'tunnel.host': ('对方地址', 'Remote address'),
  'tunnel.port': ('对方端口', 'Remote port'),
  'tunnel.add': ('添加', 'Add'),
  'tunnel.remove': ('移除', 'Remove'),
  'tunnel.newRdp': ('打开远程桌面', 'Open Remote Desktop'),
  'files.local': ('本机', 'This computer'),
  'files.name': ('名称', 'Name'),
  'files.size': ('大小', 'Size'),
  'files.modified': ('修改时间', 'Modified'),
  'files.newFolder': ('新建文件夹', 'New folder'),
  'files.folderName': ('文件夹名称', 'Folder name'),
  'files.open': ('打开', 'Open'),
  'files.goTo': ('转到', 'Go to'),
  'toolbar.cap.quality': ('画质', 'Quality'),
  'toolbar.cap.scale': ('缩放', 'Scale'),
  'toolbar.cap.scroll': ('滚动方式', 'Scrolling'),
  'toolbar.cap.codec': ('编码', 'Codec'),
  'toolbar.cap.keys': ('键盘模式', 'Keyboard mode'),
  'toolbar.cap.source': ('输入方式', 'Input source'),
  'toolbar.cap.more': ('更多画面设置', 'More display settings'),
  'toolbar.note.auto': ('网速好就清晰，网速差就流畅', 'Adapts to the network'),
  'toolbar.note.clear': ('看文字、表格', 'For text and tables'),
  'toolbar.note.smooth': ('看视频、玩游戏', 'For video and games'),
  'toolbar.allMonitors': ('全部', 'All'),
  'toolbar.resolution': ('分辨率', 'Resolution'),
  'toolbar.virtualDisplay': ('虚拟显示器', 'Virtual display'),
  'toolbar.localKeyboard': ('我的键盘类型：{}', 'My keyboard: {}'),
  'toolbar.item.cad': ('发送 Ctrl+Alt+Del', 'Send Ctrl+Alt+Del'),
  'toolbar.item.lock': ('锁定对方电脑', 'Lock their computer'),
  'toolbar.item.osPassword': ('输入开机密码', 'Enter the system password'),
  'toolbar.item.typeClipboard': ('打出剪贴板里的文字', 'Type out the clipboard'),
  'toolbar.item.refresh': ('刷新画面', 'Refresh the picture'),
  'toolbar.item.screenshot': ('截图', 'Screenshot'),
  'toolbar.item.elevate': ('获取管理员权限', 'Request admin rights'),
  'toolbar.item.restart': ('重启对方电脑', 'Restart their computer'),
  'toolbar.item.resetCanvas': ('画面复位', 'Reset the view'),
  'toolbar.item.blockInput': ('禁止对方操作', 'Block their input'),
  'toolbar.item.unblockInput': ('允许对方操作', 'Allow their input'),
  'toolbar.item.viewOnly': ('只看不操作', 'View only'),
  'toolbar.item.mute': ('静音', 'Mute'),
  'toolbar.item.copyFiles': ('复制粘贴文件', 'Copy and paste files'),
  'toolbar.item.noClipboard': ('不同步剪贴板', 'Don\'t sync the clipboard'),
  'toolbar.item.lockAfter': ('结束后锁定', 'Lock when I leave'),
  'toolbar.item.privacy': ('让对方黑屏', 'Blank their screen'),
  'toolbar.item.switchSides': ('交换控制方向', 'Switch sides'),
  'toolbar.item.fingerprint': ('复制设备指纹', 'Copy fingerprint'),
  'toolbar.item.camera': ('看摄像头', 'View camera'),
  'toolbar.item.terminal': ('终端', 'Terminal'),
  'toolbar.item.tunnel': ('端口转发', 'Port forwarding'),
  'toolbar.item.note': ('备注', 'Note'),
  'toolbar.item.textChat': ('文字聊天', 'Text chat'),
  'toolbar.item.voiceCall': ('语音通话', 'Voice call'),
  'toolbar.item.endCall': ('结束通话', 'End the call'),
  'toolbar.item.fitWindow': ('窗口贴合画面', 'Fit the window to the picture'),
  'toolbar.item.scale.original': ('原始大小', 'Original size'),
  'toolbar.item.scale.fit': ('适应窗口', 'Fit window'),
  'toolbar.item.scale.custom': ('自定义', 'Custom'),
  'toolbar.item.scroll.auto': ('跟着鼠标', 'Follow the mouse'),
  'toolbar.item.scroll.bar': ('滚动条', 'Scrollbars'),
  'toolbar.item.scroll.edge': ('鼠标碰到边缘', 'At the edges'),
  'toolbar.item.quality.clear': ('清晰', 'Clear'),
  'toolbar.item.quality.auto': ('自动', 'Auto'),
  'toolbar.item.quality.smooth': ('流畅', 'Smooth'),
  'toolbar.item.quality.custom': ('自定义', 'Custom'),
  'toolbar.item.cursor': ('显示对方的鼠标', 'Show their cursor'),
  'toolbar.item.follow': ('画面跟着对方鼠标走', 'Follow their cursor'),
  'toolbar.item.followWindow': ('画面跟着对方窗口切换', 'Follow their active window'),
  'toolbar.item.zoomCursor': ('缩放时鼠标一起变大', 'Zoom the cursor too'),
  'toolbar.item.monitor': ('显示连接质量', 'Show connection quality'),
  'toolbar.item.windows': ('每块屏幕单独一个窗口', 'One window per monitor'),
  'toolbar.item.allDisplays': ('用上我所有的屏幕', 'Use all my monitors'),
  'toolbar.item.swapKey': ('交换 Ctrl 和 ⌘', 'Swap Ctrl and ⌘'),
  'toolbar.item.relativeMouse': ('相对鼠标（玩游戏用）', 'Relative mouse (for games)'),
  'toolbar.item.wheel': ('反转滚轮', 'Reverse the wheel'),
  'toolbar.item.buttons': ('交换左右键', 'Swap mouse buttons'),
  'toolbar.item.myCursor': ('让对方看到我的鼠标', 'Show my cursor to them'),
  'toolbar.item.trackpad': ('触控板速度', 'Trackpad speed'),
  'toolbar.item.keys.legacy': ('传统', 'Legacy'),
  'toolbar.item.keys.map': ('映射', 'Map'),
  'toolbar.item.keys.translate': ('翻译', 'Translate'),
  'toolbar.item.plugOut': ('全部移除', 'Remove all'),
  'toolbar.info.id': ('设备号', 'ID'),
  'toolbar.info.delay': ('延迟', 'Latency'),
  'toolbar.info.fps': ('帧率', 'Frame rate'),
  'toolbar.info.speed': ('流量', 'Traffic'),
  'toolbar.info.bitrate': ('目标码率', 'Target bitrate'),
  'toolbar.info.codec': ('编码', 'Codec'),
  'toolbar.info.chroma': ('色度', 'Chroma'),
  'toolbar.info.transport': ('传输方式', 'Transport'),
  'toolbar.info.route': ('线路', 'Route'),
  'toolbar.info.direct': ('直连', 'Direct'),
  'toolbar.info.relay': ('服务器中转', 'Relayed'),
  'toolbar.info.crypto': ('加密', 'Encryption'),
  'toolbar.info.secure': ('已加密', 'Encrypted'),
  'toolbar.info.insecure': ('没有加密', 'Not encrypted'),
  'toolbar.autoHide': ('工具栏自动隐藏', 'Auto-hide toolbar'),
  'files.hours': ('{} 小时', '{} h'),
  'files.minutes': ('{} 分钟', '{} min'),
  'files.seconds': ('{} 秒', '{} s'),
};

/// Server errors come in English; show them translated when we know them.
String nxServerError(String message) {
  if (message.startsWith('Too many attempts')) {
    final secs = RegExp(r'(\d+) seconds').firstMatch(message)?.group(1);
    final minutes = ((int.tryParse(secs ?? '') ?? 60) / 60).ceil();
    return nxIsChinese()
        ? '尝试次数太多，请 $minutes 分钟后再试'
        : 'Too many attempts, try again in $minutes min';
  }
  return nxT(message);
}
