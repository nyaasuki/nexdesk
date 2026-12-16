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
  // helper side
  'others.title': ('帮别人', 'Help someone'),
  'others.body': (
    '生成一个链接发给对方。对方点开后，你就能在首页“临时协助”里连上他的电脑；每次连接对方都要点“允许”。',
    'Send someone a link. Once they open it, their computer shows up under "Temporary help" and you can connect; they click "Allow" every time.'
  ),
  'others.once': ('生成协助链接', 'New help link'),
  'others.once.note': ('30 分钟内有效，只能用一次', 'Works once, for 30 minutes'),
  'others.help': ('生成求助入口', 'New ask-for-help link'),
  'others.help.note': (
    '长期有效，发给家人，以后他们点一下就能找你',
    'Keeps working; family can ask you for help any time'
  ),
  'others.signin': (
    '登录服务器账号后，可以生成链接去帮别人。',
    'Sign in to your server to send help links.'
  ),
  'others.list': ('我的链接', 'My links'),
  'others.empty': ('还没有链接', 'No links yet'),
  'others.kind.once': ('协助链接', 'Help link'),
  'others.kind.help': ('求助入口', 'Ask-for-help link'),
  'others.state.waiting': ('等待对方打开', 'Not opened yet'),
  'others.state.used': ('已使用', 'Used'),
  'others.state.help': ('长期有效', 'Always on'),
  'others.copy': ('复制链接', 'Copy link'),
  'others.revoke': ('作废', 'Revoke'),
  'others.revoked': ('已作废', 'Revoked'),
  'others.note.title': ('备注（可选）', 'Note (optional)'),
  'others.note.hint': ('比如：给妈妈', 'e.g. for Mom'),
  'share.title.once': ('协助链接已生成', 'Help link ready'),
  'share.title.help': ('求助入口已生成', 'Ask-for-help link ready'),
  'share.body': (
    '把下面这段话发给对方（微信、短信都行）：',
    'Send this to them (any messenger works):'
  ),
  'share.text.once': (
    '点这个链接，我就能帮你看电脑（30 分钟内有效）：{0}',
    'Open this link so I can help with your computer (valid 30 minutes): {0}'
  ),
  'share.text.help': (
    '以后电脑有问题，点这个链接就能找我帮忙：{0}',
    'Whenever your computer needs help, open this link to ask me: {0}'
  ),
  'share.once.note': (
    '链接只显示这一次，关掉后不能再复制。',
    'This link is shown only now; it can\'t be copied later.'
  ),
  'share.copy': ('复制这段话', 'Copy message'),
  'group.temp': ('临时协助', 'Temporary help'),
  'group.temp.note': (
    '通过链接来的电脑，只有你能连',
    'Joined through your links; only you can connect'
  ),
  'temp.asking': ('正在求助', 'Asking for help'),
  'temp.waiting': ('等你连接', 'Waiting for you'),

  // the person being helped
  'guest.wait.title': ('{0} 现在可以连接你', '{0} can connect to you now'),
  'guest.asked.title': ('已向 {0} 求助', 'You asked {0} for help'),
  'guest.wait.body': (
    '{0} 连接时，你的电脑会弹出确认，点“允许”就行。连上以后，在弹出的小窗口里可以随时断开。',
    'When {0} connects, click "Allow" on the prompt. Once connected, you can disconnect any time from the small window.'
  ),
  'guest.expires': ('还剩 {0} 分钟', '{0} min left'),
  'guest.end': ('结束协助', 'Stop'),
  'guest.ended': ('协助已结束', 'Help ended'),
  'guest.failed': ('打不开这个链接：{0}', 'Couldn\'t open this link: {0}'),
  'guest.invalid': (
    '这个链接已失效，请让对方重新发一个。',
    'This link no longer works. Ask for a new one.'
  ),
  'guest.toosoon': ('刚刚已经求助过，请稍等一分钟。', 'You just asked; wait a minute.'),
  'guest.starting': ('正在连接 {0} 的服务器…', 'Connecting to {0}\'s server…'),
  'guest.note': (
    '协助期间，这台电脑暂时使用对方的服务器；结束后自动恢复原来的设置。',
    'While being helped, this computer uses their server; your settings come back afterwards.'
  ),

  // help entries on this computer
  'help.dock': ('求助', 'Ask for help'),
  'help.title': ('向谁求助？', 'Ask who?'),
  'help.body': (
    '点一下就发出，对方会在他的电脑上看到。',
    'One click sends it; they see it on their computer.'
  ),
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
    '这是一次性协助链接，不能长期保存。直接在浏览器里打开它就行。',
    'This is a one-time help link and can\'t be saved. Just open it in a browser.'
  ),
  'help.add.ok': ('添加', 'Add'),
  'help.added': ('已添加：向 {0} 求助', 'Added: ask {0}'),
  'add.server': ('添加服务器', 'Add server'),
  'add.server.note': ('填地址，或粘贴邀请链接', 'Address or invite link'),
  'common.cancel': ('取消', 'Cancel'),
  'common.close': ('关闭', 'Close'),
  'common.copied': ('已复制', 'Copied'),
};
