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
    groupSummary: (on, total) =>
        zh ? '$on / $total 在线' : '$on / $total online',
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
    dockAdd: t('添加服务器', 'Add server'),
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
  'group.local.empty': ('添加服务器并登录后，你的所有设备都会显示在这里', 'Add a server and sign in to see all your devices here'),
  'group.local.add': ('添加服务器', 'Add server'),
  'group.signin.empty': ('登录后显示这台服务器上的设备', 'Sign in to see devices on this server'),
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
  'assist.body': ('把下面的信息发给帮你的人，对方输入后即可连接这台电脑。', 'Send this to the person helping you so they can connect to this computer.'),
  'assist.id': ('ID', 'ID'),
  'assist.ip': ('局域网地址', 'LAN address'),
  'assist.otp': ('一次性密码', 'One-time password'),
  'assist.otp.note': ('每 {0} 小时自动更换，用过后也可以手动换一个。', 'Changes every {0} hours; you can also refresh it now.'),
  'assist.refresh': ('换一个', 'New password'),
  'assist.copy': ('复制全部', 'Copy all'),
  'admin.soon': ('服务器管理页正在开发中，下一个版本加入。', 'Server admin is coming in the next version.'),
  'perm.mac': ('还没有授予屏幕录制权限，别人连上来会看不到画面。', 'Screen recording is not allowed yet, so others will see a blank screen.'),
  'perm.open': ('去授权', 'Allow'),
};
