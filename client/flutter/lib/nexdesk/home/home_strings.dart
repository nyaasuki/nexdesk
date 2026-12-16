// Texts for the home page. Kept free of platform imports so tests can build
// the page without the Rust core; home_page.dart picks the language.

import 'home_view.dart';

NxHomeText nxHomeText(bool zh) {
  String t(String c, String e) => zh ? c : e;
  return NxHomeText(
    title: t('我的设备', 'My devices'),
    summary: (on, off, servers) => zh
        ? '$on 台在线 · $off 台离线${servers > 1 ? ' · $servers 个分组' : ''}'
        : '$on online · $off offline${servers > 1 ? ' · $servers groups' : ''}',
    recent: t('最近连接', 'Recent'),
    searchHint: t('搜索设备或输入 ID 连接', 'Search, or enter an ID to connect'),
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
  'role.lan': ('局域网', 'Local network'),
  'group.lan': ('同一网络中的设备', 'Devices on this network'),
  'group.lan.note': ('局域网直连，不经过服务器', 'Direct, not through a server'),
  'group.lan.empty': ('还没有发现同一网络中的设备', 'No devices found on this network yet'),
  'group.lan.scan': ('重新查找', 'Search again'),
  'group.local': ('本机', 'This computer'),
  'group.local.note': ('还没有添加服务器', 'No server added yet'),
  'group.local.empty': (
    '添加服务器并登录后，你的所有设备都会显示在这里',
    'Add a server and sign in to see all your devices here'
  ),
  'group.local.add': ('添加服务器', 'Add server'),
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
  'assist.body': (
    '把下面的信息发给帮你的人，对方输入后即可连接这台电脑。',
    'Send this to the person helping you so they can connect to this computer.'
  ),
  'assist.id': ('ID', 'ID'),
  'assist.ip': ('局域网地址', 'LAN address'),
  'assist.otp': ('一次性密码', 'One-time password'),
  'assist.otp.note': (
    '每 {0} 小时自动更换，用过后也可以手动换一个。',
    'Changes every {0} hours; you can also refresh it now.'
  ),
  'assist.refresh': ('换一个', 'New password'),
  'assist.copy': ('复制全部', 'Copy all'),
  'perm.mac': (
    '还没有授予屏幕录制权限，别人连上来会看不到画面。',
    'Screen recording is not allowed yet, so others will see a blank screen.'
  ),
  'perm.open': ('去授权', 'Allow'),
  'admin.title': ('服务器管理', 'Server admin'),
  'admin.tab.users': ('账号', 'Accounts'),
  'admin.tab.invites': ('注册邀请', 'Invites'),
  'admin.tab.devices': ('设备', 'Devices'),
  'admin.tab.log': ('登录记录', 'Sign-ins'),
  'admin.loadFailed': ('读取失败：{0}', 'Could not load: {0}'),
  'admin.empty': ('还没有内容', 'Nothing here yet'),
  'admin.users.add': ('开账号', 'New account'),
  'admin.users.note': (
    '账号只能由管理员开，或者凭你发出的一次性邀请自己注册。',
    'Accounts are created by an admin, or by someone using an invite you send.'
  ),
  'admin.users.username': ('用户名', 'Username'),
  'admin.users.username.hint': (
    '2–32 位字母、数字、_ - .',
    '2–32 letters, digits, _ - .'
  ),
  'admin.users.display': ('显示名称（可选）', 'Display name (optional)'),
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
  'admin.invites.add': ('新建邀请', 'New invite'),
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
