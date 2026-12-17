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
