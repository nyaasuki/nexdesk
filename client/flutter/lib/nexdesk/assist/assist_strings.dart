// Texts for assist and help links. Pure Dart for tests.

String nxAssistT(bool zh, String key, [List<Object> args = const []]) {
  final pair = _texts[key];
  var s = pair == null ? key : (zh ? pair.$1 : pair.$2);
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i]}');
  }
  return s;
}

const Map<String, (String, String)> _texts = {
  // get help: one code each way
  'get.paste': ('粘贴协助码', 'Paste help code'),
  'get.copy': ('复制我的协助码', 'Copy my help code'),
  'get.copy.lan': ('复制我的协助码（仅限本地网络）', 'Copy my help code (local network only)'),
  'get.copied': ('已复制协助码', 'Help code copied'),
  'get.none': ('剪贴板里没有协助码', 'No help code in the clipboard'),
  'get.noip': ('没有找到局域网地址', 'No local network address found'),
  'get.mytext': (
    '用 nexdesk 打开这个协助码，就能连接我的电脑：{0}',
    'Open this help code in nexdesk to connect to my computer: {0}'
  ),

  // one confirm for every way a code comes in
  'ask.once': ('允许 {0} 控制你的电脑？', 'Let {0} control your computer?'),
  'ask.help': ('添加向 {0} 求助的入口？', 'Add a way to ask {0} for help?'),
  'ask.host': (
    '允许服务器 {0} 上的人控制你的电脑？',
    'Let someone on {0} control your computer?'
  ),
  'ask.control': ('连接 {0} 的电脑？', 'Connect to {0}\'s computer?'),
  'ask.lan': ('连接 {0}？', 'Connect to {0}?'),
  'ask.connect': ('连接', 'Connect'),

  // helper side
  'others.title': ('协助链接', 'Links'),
  'others.once': ('我帮对方', 'I help them'),
  'others.once.note': ('一次性链接，30 分钟内有效', 'One-time link, valid for 30 minutes'),
  'others.control': ('对方帮我', 'They help me'),
  'others.control.note': (
    '一次性链接，30 分钟内有效',
    'One-time link, valid for 30 minutes'
  ),
  'others.help': ('求助入口', 'Ask-for-help link'),
  'others.help.note': ('生成一个长期有效的求助链接', 'A link that keeps working'),
  'others.signin': (
    '登录服务器账号后，可以生成链接去帮别人。',
    'Sign in to your server to send help links.'
  ),
  'others.list': ('我的链接', 'My links'),
  'others.empty': ('还没有链接', 'No links yet'),
  'others.kind.once': ('我帮对方', 'I help them'),
  'others.kind.control': ('对方帮我', 'They help me'),
  'others.kind.help': ('求助入口', 'Ask-for-help link'),
  'others.state.waiting': ('等待对方打开', 'Not opened yet'),
  'others.state.used': ('已使用', 'Used'),
  'others.copy': ('复制链接', 'Copy link'),
  'others.revoke': ('作废', 'Revoke'),
  'others.revoked': ('已作废', 'Revoked'),
  'others.note.title': ('备注（可选）', 'Note (optional)'),
  'others.note.hint': ('比如：给妈妈', 'e.g. for Mom'),
  'share.title.once': ('协助链接已生成', 'Help link ready'),
  'share.title.help': ('求助入口已生成', 'Ask-for-help link ready'),
  'share.body': ('把下面这段话发给对方：', 'Send this to them:'),
  'share.text.once': (
    '点这个链接，我就能帮你看电脑（30 分钟内有效）：{0}\n协助码：{1}',
    'Open this link so I can help with your computer (valid 30 minutes): {0}\nHelp code: {1}'
  ),
  'share.text.control': (
    '点这个链接，帮我看看电脑（30 分钟内有效）：{0}\n协助码：{1}',
    'Open this link to help with my computer (valid 30 minutes): {0}\nHelp code: {1}'
  ),
  'share.text.help': (
    '以后电脑有问题，点这个链接就能找我帮忙：{0}\n协助码：{1}',
    'Whenever your computer needs help, open this link to ask me: {0}\nHelp code: {1}'
  ),
  'share.once.note': ('本链接只显示一次', 'This link is shown only once'),
  'share.copy': ('复制', 'Copy'),
  'group.temp': ('临时协助', 'Temporary help'),
  'temp.asking': ('正在求助', 'Asking for help'),
  'temp.waiting': ('等你连接', 'Waiting for you'),

  // the person being helped
  'guest.wait.title': ('{0} 现在可以连接你', '{0} can connect to you now'),
  'guest.asked.title': ('已向 {0} 求助', 'You asked {0} for help'),
  'guest.control.title': ('{0} 请你帮忙', '{0} asked for your help'),
  'guest.connect': ('连接 {0} 的电脑', "Connect to {0}'s computer"),
  'guest.end': ('结束协助', 'Stop'),
  'guest.ended': ('协助已结束', 'Help ended'),
  'guest.failed': ('打不开这个链接：{0}', 'Couldn\'t open this link: {0}'),
  'guest.invalid': (
    '这个链接已失效，请让对方重新发一个。',
    'This link no longer works. Ask for a new one.'
  ),
  'guest.toosoon': ('刚刚已经求助过，请稍等一分钟。', 'You just asked; wait a minute.'),
  'guest.starting': ('正在连接 {0} 的服务器…', 'Connecting to {0}\'s server…'),
  'guest.note': ('暂时连接上对方的服务器', 'Temporarily connected to their server'),

  // help entries on this computer
  'help.dock': ('求助', 'Ask for help'),
  'help.title': ('向谁求助？', 'Ask who?'),
  'help.body': ('点击向对方发出求助请求', 'Click to send a help request'),
  'help.ask': ('求助', 'Ask'),
  'help.remove': ('删除', 'Remove'),
  'help.add.menu': ('添加求助入口', 'Add ask-for-help link'),
  'help.add.menu.note': ('粘贴别人发给你的求助链接', 'Paste a link someone sent you'),
  'help.add.title': ('添加求助入口', 'Add ask-for-help link'),
  'help.add.link': ('求助链接', 'Link'),
  'help.add.link.hint': ('https://…/a/…', 'https://…/a/…'),
  'help.add.check': ('检查链接', 'Check link'),
  'help.add.who': ('向 {0} 求助', 'Ask {0} for help'),
  'help.add.note': ('备注（可改）', 'Note (optional)'),
  'help.add.bad': ('这不是 nexdesk 的求助链接', 'Not a nexdesk ask-for-help link'),
  'help.add.once': (
    '一次性协助链接不能保存，直接在浏览器里打开即可',
    "One-time links can't be saved; open it in a browser"
  ),
  'help.add.ok': ('添加', 'Add'),
  'help.added': ('已添加：向 {0} 求助', 'Added: ask {0}'),
  'add.server': ('添加服务器', 'Add server'),
  'add.server.note': ('填地址，或粘贴邀请链接', 'Address or invite link'),
  'common.cancel': ('取消', 'Cancel'),
  'common.close': ('关闭', 'Close'),
  'common.copied': ('已复制', 'Copied'),
};
