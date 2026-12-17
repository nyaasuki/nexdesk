// The file transfer window's frame (design: 传文件): a header with the
// device's name, the two file lists side by side with send / fetch arrows
// between them, and the transfers along the bottom. The file lists
// themselves stay upstream's FileManagerView.
//
// Own strings and data types, so that this renders in widget tests without
// the Rust core (strings.dart and file_model.dart need it).

import 'package:flutter/material.dart';

import '../theme.dart';

const _text = <String, (String, String)>{
  'title': ('传文件 · {}', 'Files · {}'),
  'openRemote': ('打开远程控制', 'Open remote control'),
  'send': ('发到对方电脑', 'Send to the other computer'),
  'fetch': ('拿到本机', 'Copy to this computer'),
  'transfers': ('正在传输', 'Transfers'),
  'active': ('{} 个进行中', '{} in progress'),
  'none': ('没有', 'None'),
  'left': ('还剩 {}', '{} left'),
  'done': ('完成', 'Done'),
  'hours': ('{} 小时', '{} h'),
  'minutes': ('{} 分钟', '{} min'),
  'seconds': ('{} 秒', '{} s'),
  'resume': ('继续', 'Resume'),
  'remove': ('移除', 'Remove'),
};

String _t(bool zh, String key, [List<Object> args = const []]) {
  final e = _text[key]!;
  var s = zh ? e.$1 : e.$2;
  for (final a in args) {
    s = s.replaceFirst('{}', '$a');
  }
  return s;
}

String _size(num b) {
  const k = 1024.0;
  if (b < k) return '${b.round()} B';
  if (b < k * k) return '${(b / k).toStringAsFixed(0)} KB';
  if (b < k * k * k) return '${(b / k / k).toStringAsFixed(1)} MB';
  return '${(b / k / k / k).toStringAsFixed(2)} GB';
}

enum NxTransferState { running, paused, done, error, other }

/// One row of the transfer list (made from upstream's JobProgress).
class NxTransfer {
  final int id;
  final String name;
  final bool fetch;
  final bool delete;
  final NxTransferState state;
  final int total;
  final int done;

  /// Bytes per second, 0 while unknown.
  final double speed;

  /// Upstream's status line, for states this widget doesn't spell out.
  final String status;

  const NxTransfer({
    required this.id,
    required this.name,
    this.fetch = false,
    this.delete = false,
    required this.state,
    this.total = 0,
    this.done = 0,
    this.speed = 0,
    this.status = '',
  });

  double get percent => total > 0 ? (done / total).clamp(0.0, 1.0) : 0;
}

class NxFilesHeader extends StatelessWidget {
  final bool zh;
  final String name;
  final VoidCallback? onOpenRemote;
  const NxFilesHeader(
      {super.key, required this.zh, required this.name, this.onOpenRemote});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration:
          BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
      child: Row(children: [
        Expanded(
          child: Text(_t(zh, 'title', [name]),
              overflow: TextOverflow.ellipsis,
              style: nxText(context, size: 15, weight: FontWeight.w600)),
        ),
        if (onOpenRemote != null)
          NxButton(
              label: _t(zh, 'openRemote'),
              icon: Icons.desktop_windows_outlined,
              kind: NxButtonKind.outline,
              height: 32,
              onPressed: onOpenRemote),
      ]),
    );
  }
}

/// The two arrows between the lists; each works when something is selected
/// on its side.
class NxTransferArrows extends StatelessWidget {
  final bool zh;
  final bool canSend;
  final bool canFetch;
  final VoidCallback onSend;
  final VoidCallback onFetch;
  const NxTransferArrows({
    super.key,
    required this.zh,
    required this.canSend,
    required this.canFetch,
    required this.onSend,
    required this.onFetch,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _arrow(context, Icons.arrow_forward, _t(zh, 'send'),
              canSend ? onSend : null),
          const SizedBox(height: 10),
          _arrow(context, Icons.arrow_back, _t(zh, 'fetch'),
              canFetch ? onFetch : null),
        ],
      ),
    );
  }

  Widget _arrow(BuildContext context, IconData icon, String tip,
      VoidCallback? onPressed) {
    final c = NxColors.of(context);
    final on = onPressed != null;
    return Tooltip(
      message: tip,
      child: Material(
        color: on ? c.primary : c.soft,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: on ? c.primary : c.border)),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onPressed,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, size: 18, color: on ? c.primaryFg : c.muted),
          ),
        ),
      ),
    );
  }
}

/// The transfers along the bottom of the window.
class NxTransferPanel extends StatelessWidget {
  final bool zh;
  final List<NxTransfer> jobs;
  final void Function(int index, NxTransfer job) onRemove;
  final void Function(NxTransfer job) onResume;
  const NxTransferPanel({
    super.key,
    required this.zh,
    required this.jobs,
    required this.onRemove,
    required this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final active = jobs
        .where((j) =>
            j.state == NxTransferState.running ||
            j.state == NxTransferState.paused)
        .length;
    return Container(
      decoration:
          BoxDecoration(border: Border(top: BorderSide(color: c.border))),
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Text(_t(zh, 'transfers'),
                style: nxText(context, size: 13, weight: FontWeight.w600)),
            const SizedBox(width: 8),
            Text(jobs.isEmpty ? _t(zh, 'none') : _t(zh, 'active', [active]),
                style: nxText(context, size: 12, color: c.muted)),
          ]),
          if (jobs.isNotEmpty) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 168),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: jobs.length,
                itemBuilder: (context, i) => _row(context, i, jobs[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, int index, NxTransfer j) {
    final c = NxColors.of(context);
    final running = !j.delete && j.state == NxTransferState.running;
    final icon = j.delete
        ? Icons.delete_outline
        : j.fetch
            ? Icons.arrow_back
            : Icons.arrow_forward;
    String sub;
    if (running && j.total > 0) {
      sub = '${_size(j.done)} / ${_size(j.total)}';
      if (j.speed > 0) {
        final left = (j.total - j.done) / j.speed;
        sub += '   ${_size(j.speed)}/s · ${_t(zh, 'left', [_duration(left)])}';
      }
    } else if (!j.delete && j.state == NxTransferState.done) {
      sub = [if (j.total > 0) _size(j.total), _t(zh, 'done')].join('   ');
    } else {
      sub = j.status;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
              color: c.soft, borderRadius: BorderRadius.circular(6)),
          child: Icon(icon, size: 15, color: c.muted),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(j.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: nxText(context, size: 13, weight: FontWeight.w500)),
              const SizedBox(height: 2),
              Text(sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: nxText(context,
                      size: 12,
                      color: j.state == NxTransferState.error
                          ? c.danger
                          : c.muted)),
              if (running) ...[
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: j.percent,
                    minHeight: 4,
                    color: c.fg,
                    backgroundColor: c.soft,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (j.state == NxTransferState.paused)
          IconButton(
              tooltip: _t(zh, 'resume'),
              icon: Icon(Icons.play_arrow_rounded, size: 18, color: c.muted),
              onPressed: () => onResume(j)),
        IconButton(
            tooltip: _t(zh, 'remove'),
            icon: Icon(Icons.close, size: 18, color: c.muted),
            onPressed: () => onRemove(index, j)),
      ]),
    );
  }

  String _duration(double seconds) {
    final s = seconds.isFinite ? seconds.round() : 0;
    if (s >= 3600) return _t(zh, 'hours', [s ~/ 3600]);
    if (s >= 60) return _t(zh, 'minutes', [s ~/ 60]);
    return _t(zh, 'seconds', [s < 1 ? 1 : s]);
  }
}
