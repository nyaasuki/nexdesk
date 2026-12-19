// Texts for the home page. Kept free of platform imports so tests can build
// the page without the Rust core; home_page.dart picks the language.

import 'home_view.dart';

/// [hasServer]: without one, devices are reached by IP, not by ID.
NxHomeText nxHomeText(bool zh, {bool hasServer = true}) {
  String t(String c, String e) => zh ? c : e;
  return NxHomeText(
    title: t('我的设备', 'My devices'),
    summary: (on, off, servers) => zh
        ? '$on 台在线 · $off 台离线${servers > 1 ? ' · $servers 台服务器' : ''}'
        : '$on online · $off offline${servers > 1 ? ' · $servers servers' : ''}',
    recent: t('最近连接', 'Recent'),
    searchHint: hasServer
        ? t('搜索设备或输入 ID 连接', 'Search or enter an ID')
        : t('搜索设备或输入 IP 连接', 'Search or enter an IP'),
    serverFilterLabel: t('服务器', 'Server'),
    all: t('全部', 'All'),
    online: t('在线', 'Online'),
    busyOrAbnormal: t('忙碌/异常', 'Busy/issue'),
    offline: t('离线', 'Offline'),
    badge: (s, self) {
      final base = switch (s) {
        NxStatus.online => t('在线', 'Online'),
        NxStatus.busy => t('忙碌', 'Busy'),
        NxStatus.abnormal => t('异常', 'Issue'),
        NxStatus.offline => t('离线', 'Offline'),
      };
      return self ? '$base · ${t('本机', 'This PC')}' : base;
    },
    connect: t('连接', 'Connect'),
    fileTransfer: t('传文件', 'Files'),
    more: t('更多', 'More'),
    manage: t('管理', 'Manage'),
    groupSummary: (on, total) => zh ? '$on / $total 在线' : '$on / $total online',
    gridView: t('卡片', 'Cards'),
    listView: t('列表', 'List'),
    colDevice: t('设备', 'Device'),
    colStatus: t('状态', 'Status'),
    colId: 'ID',
    colLastOnline: t('最后在线', 'Last seen'),
    headless: t('无桌面', 'No desktop'),
    noDevices: t('没有符合条件的设备', 'No matching devices'),
    themeToLight: t('切换到浅色', 'Light theme'),
    themeToDark: t('切换到深色', 'Dark theme'),
    dockDevices: t('设备', 'Devices'),
    dockAssist: t('远程协助', 'Remote help'),
    dockAdmin: t('服务器管理', 'Server admin'),
    dockSettings: t('设置', 'Settings'),
    dockAdd: t('添加', 'Add'),
    dockHelp: t('求助', 'Ask for help'),
  );
}

/// "刚刚 / 5 分钟前 / 3 小时前 / 2 天前" for [seconds] ago.
String nxAgo(bool zh, int seconds) {
  if (seconds < 60) return zh ? '刚刚' : 'just now';
  final m = seconds ~/ 60, h = m ~/ 60, d = h ~/ 24;
  if (m < 60) return zh ? '$m 分钟前' : '${m}m ago';
  if (h < 24) return zh ? '$h 小时前' : '${h}h ago';
  if (d < 365) return zh ? '$d 天前' : '${d}d ago';
  return zh ? '很久以前' : 'long ago';
}

/// Small texts the glue code needs for groups and cards.
String nxHomeT(bool zh, String key, [List<Object> args = const []]) {
  final pair = _texts[key];
  var s = pair == null ? key : (zh ? pair.$1 : pair.$2);
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i]}');
  }
  return s;
}

const Map<String, (String, String)> _texts = {
  'role.primary': ('主服务器', 'Main server'),
  'role.admin': ('管理员', 'Admin'),
  'role.member': ('成员', 'Member'),
  'group.lan': ('附近的设备', 'Nearby devices'),
  'group.lan.empty': ('还没有发现附近的设备', 'No nearby devices found yet'),
  'group.lan.scan': ('重新查找', 'Search again'),
  'group.local': ('本机', 'This computer'),
  'group.local.empty': (
    '添加服务器并登录后，你的所有设备都会显示在这里',
    'Add a server and sign in to see all your devices here'
  ),
  'group.local.add': ('添加服务器', 'Add server'),
  'id.noserver.title': ('没有服务器，ID 连不上', 'No server, so IDs won\'t work'),
  'id.noserver.text': (
    '输入对方的 IP 地址（在对方首页“本机”卡片上），或者先添加服务器。',
    'Enter their IP address (shown on their This computer card), or add a server first.'
  ),
  'group.signin.empty': (
    '登录后显示这台服务器上的设备',
    'Sign in to see devices on this server'
  ),
  'group.signin': ('登录', 'Sign in'),
  'group.error': ('暂时连不上服务器：{0}', 'Cannot reach the server: {0}'),
  'group.retry': ('重试', 'Retry'),
  'meta.up': ('已在线', 'Online'),
  'meta.seen': ('{0}在线', 'Seen {0}'),
  'meta.connected': ('{0}连接', 'Connected {0}'),
  'meta.never': ('从未在线', 'Never online'),
  'meta.lanip': ('局域网 {0}', 'LAN {0}'),
  'meta.id': ('ID {0}', 'ID {0}'),
  'account.guest': ('未登录', 'Not signed in'),
  'account.signout': ('退出登录', 'Sign out'),
  'account.signin': ('登录', 'Sign in'),
  'account.nickname': ('修改昵称', 'Change nickname'),
  'nickname.hint': ('别人看到的名字', 'The name others see'),
  'more.rename': ('重命名', 'Rename'),
  'more.copyId': ('复制 ID', 'Copy ID'),
  'more.remove': ('从我的设备中移除', 'Remove from my devices'),
  'more.removeRecent': ('从最近连接中移除', 'Remove from recent'),
  'more.removed': ('已移除', 'Removed'),
  'more.copied': ('已复制', 'Copied'),
  'rename.title': ('重命名设备', 'Rename device'),
  'rename.hint': ('设备名称', 'Device name'),
  'common.ok': ('确定', 'OK'),
  'common.cancel': ('取消', 'Cancel'),
  'assist.title': ('远程协助', 'Remote help'),
  'perm.mac': (
    '还没有授予屏幕录制权限，别人连上来会看不到画面。',
    'Screen recording is not allowed yet, so others will see a blank screen.'
  ),
  'perm.open': ('去授权', 'Allow'),
  'admin.title': ('服务器管理', 'Server admin'),
  'admin.tab.users': ('成员', 'Members'),
  'admin.closedReg': ('公开注册已关闭', 'Public sign-up is off'),
  'admin.tab.invites': ('注册邀请', 'Invites'),
  'admin.tab.devices': ('设备', 'Devices'),
  'admin.tab.log': ('登录记录', 'Sign-ins'),
  'admin.tab.guests': ('在线访客', 'Guests'),
  'admin.tab.server': ('服务器设置', 'Server'),
  'admin.guests.note': (
    '通过协助码或求助入口连进来、还没结束的电脑。',
    'Computers that joined with a help code or help link and haven’t ended.'
  ),
  'admin.guests.once': ('{0} 的协助码', '{0}’s help code'),
  'admin.guests.help': ('{0} 的求助入口', '{0}’s help link'),
  'admin.guests.control': ('能控制 {0} 的电脑', 'Can control {0}’s computer'),
  'admin.guests.left': ('还剩 {0}', '{0} left'),
  'admin.guests.online': ('在线', 'Online'),
  'admin.guests.offline': ('离线', 'Offline'),
  'admin.guests.end': ('结束', 'End'),
  'admin.guests.end.title': ('结束这个访客？', 'End this guest?'),
  'admin.guests.end.body': (
    '“{0}”之后不能再连接，正在进行的连接不受影响。',
    '“{0}” can’t connect again. A session in progress isn’t cut off.'
  ),
  'admin.server.note': (
    '这些在服务器的环境变量里改，改完重启服务器。',
    'Change these in the server’s environment, then restart it.'
  ),
  'admin.server.address': ('地址', 'Address'),
  'admin.server.version': ('版本', 'Version'),
  'admin.server.registration': ('注册', 'Sign-up'),
  'admin.server.inviteOnly': ('只能用注册邀请', 'Invite only'),
  'admin.server.counts': ('账号和设备', 'Accounts and devices'),
  'admin.server.countsValue': ('{0} 个账号，{1} 台设备', '{0} accounts, {1} devices'),
  'admin.server.relay': ('连接方式', 'Connections'),
  'admin.server.relay.always': (
    '总是中转（同一局域网直连）',
    'Always relayed (direct on the same network)'
  ),
  'admin.server.relay.auto': ('能直连就直连', 'Direct when possible'),
  'admin.server.anonymous': ('不登录也能发起连接', 'Connect without signing in'),
  'admin.server.on': ('允许', 'Allowed'),
  'admin.server.off': ('不允许', 'Not allowed'),
  'admin.server.downloads': ('安装包来源', 'Downloads from'),
  'admin.server.key': ('公钥', 'Public key'),
  'admin.server.copy': ('复制', 'Copy'),
  'admin.server.copied': ('已复制', 'Copied'),
  'admin.loadFailed': ('读取失败：{0}', 'Could not load: {0}'),
  'admin.empty': ('还没有内容', 'Nothing here yet'),
  'admin.users.add': ('创建账号', 'New account'),
  'admin.users.note': (
    '账号只能由管理员开，或者凭你发出的一次性邀请自己注册。',
    'Accounts are created by an admin, or by someone using an invite you send.'
  ),
  'admin.users.username': ('用户名', 'Username'),
  'admin.users.username.hint': (
    '2–32 位英文字母、数字、_ - .',
    '2–32 English letters, digits, _ - .'
  ),
  'admin.users.display': ('昵称（可选）', 'Nickname (optional)'),
  'admin.users.password': ('初始密码', 'Initial password'),
  'admin.users.password.hint': (
    '至少 8 位，对方登录后可以自己改',
    'At least 8 characters; they can change it later'
  ),
  'admin.users.isAdmin': ('设为管理员', 'Make admin'),
  'admin.users.created': ('开于 {0}', 'Created {0}'),
  'admin.users.you': ('你', 'You'),
  'admin.users.disabled': ('已停用', 'Disabled'),
  'admin.users.makeAdmin': ('设为管理员', 'Make admin'),
  'admin.users.removeAdmin': ('取消管理员', 'Remove admin'),
  'admin.users.disable': ('停用（立即退出所有设备）', 'Disable (signs out everywhere)'),
  'admin.users.enable': ('重新启用', 'Enable'),
  'admin.users.resetPassword': ('重设密码', 'Reset password'),
  'admin.users.delete': ('删除账号', 'Delete account'),
  'admin.users.delete.confirm': (
    '删除账号“{0}”？它名下的设备会变成无主设备，这一步不能撤销。',
    'Delete “{0}”? Its devices will have no owner. This cannot be undone.'
  ),
  'admin.users.reset.title': ('给“{0}”设新密码', 'New password for “{0}”'),
  'admin.users.reset.note': (
    '改完后这个账号在所有设备上都会退出，需要用新密码重新登录。',
    'This signs the account out everywhere; it signs in again with the new password.'
  ),
  'admin.invites.add': ('生成注册邀请', 'New sign-up invite'),
  'admin.invites.note': (
    '每个邀请只能注册一个账号，24 小时后失效。邀请码只在创建时显示一次。',
    'Each invite registers one account and expires after 24 hours. The code is shown only once.'
  ),
  'admin.invites.noteField': (
    '备注（可选，比如“给小明”）',
    'Note (optional, e.g. “for Sam”)'
  ),
  'admin.invites.created': ('邀请已创建', 'Invite created'),
  'admin.invites.created.body': (
    '把下面这段话发给对方。邀请码只显示这一次，关掉后就看不到了。',
    'Send this to them. The code is shown only this once.'
  ),
  'admin.invites.share': (
    '用 nexdesk 打开“我有服务器”，服务器地址填 {0}，然后选“用邀请码注册”，邀请码 {1}。24 小时内有效，只能用一次。',
    'In nexdesk choose “I have a server”, enter {0}, then “Register with invite” and code {1}. Valid for 24 hours, one use.'
  ),
  'admin.invites.active': ('未使用 · {0}后失效', 'Unused · expires in {0}'),
  'admin.invites.used': ('已被 {0} 使用', 'Used by {0}'),
  'admin.invites.expired': ('已过期', 'Expired'),
  'admin.invites.revoke': ('撤销', 'Revoke'),
  'admin.devices.note': (
    '设备默认只有它的主人能看到。在这里可以让其他账号也看到并连接它。',
    'A device is visible to its owner only. Here you can share it with other accounts.'
  ),
  'admin.devices.owner': ('主人：{0}', 'Owner: {0}'),
  'admin.devices.noOwner': ('无主', 'No owner'),
  'admin.devices.sharedWith': ('另外 {0} 人可见', 'Shared with {0}'),
  'admin.devices.share': ('共享给…', 'Share…'),
  'admin.devices.share.title': ('谁还能看到“{0}”', 'Who else can see “{0}”'),
  'admin.log.ok': ('成功', 'OK'),
  'admin.log.fail': ('失败', 'Failed'),
  'admin.log.reason.wrong password': ('密码错误', 'Wrong password'),
  'admin.log.reason.disabled': ('账号已停用', 'Account disabled'),
  'admin.log.reason.setup': ('初始化服务器', 'Server setup'),
  'admin.log.reason.register': ('邀请注册', 'Registered'),
  'admin.log.col.time': ('时间', 'Time'),
  'admin.log.col.user': ('账号', 'Account'),
  'admin.log.col.ip': ('IP', 'IP'),
  'admin.log.col.device': ('设备 ID', 'Device ID'),
  'admin.log.col.result': ('结果', 'Result'),
  'common.save': ('保存', 'Save'),
  'common.delete': ('删除', 'Delete'),
  'common.close': ('关闭', 'Close'),
  'common.copy': ('复制', 'Copy'),
  'common.copied': ('已复制', 'Copied'),
  'common.done': ('完成', 'Done'),
};
