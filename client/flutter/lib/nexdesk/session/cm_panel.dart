// The small window on the controlled computer (design: 被控制的电脑 · 提示窗):
// who is connected, what they may do, and the file log.

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/cm_file_model.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:flutter_hbb/models/server_model.dart';

import '../settings/settings_parts.dart';
import '../strings.dart';
import '../theme.dart';

String _state(Client client) {
  if (client.disconnected) return 'left';
  final kind = switch (client.type_()) {
    ClientType.file => 'files',
    ClientType.camera => 'camera',
    ClientType.terminal => 'terminal',
    ClientType.portForward => 'tunnel',
    _ => 'control',
  };
  return client.authorized ? kind : 'ask.$kind';
}

class NxCmHeader extends StatelessWidget {
  final Client client;

  /// Time connected, null before the request is accepted.
  final String? time;
  const NxCmHeader({super.key, required this.client, this.time});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final initial = Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
      child: Text(client.name.isEmpty ? '?' : client.name.characters.first,
          style: nxText(context,
              size: 16, weight: FontWeight.w600, color: c.primaryFg)),
    );
    final muted = nxText(context, size: 12, color: c.muted, mono: true);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          buildAvatarWidget(
                avatar: client.avatar,
                size: 40,
                borderRadius: 20,
                fallback: initial,
              ) ??
              initial,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nxT('cm.${_state(client)}', [client.name]),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: nxText(context,
                        size: 14.5, weight: FontWeight.w600, height: 1.35)),
                const SizedBox(height: 3),
                Text([client.peerId, if (time != null) time!].join(' · '),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                if (client.portForward.isNotEmpty)
                  Text(client.portForward,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What the other side may do: (label key, allowed, change).
class NxCmPermissions extends StatelessWidget {
  final List<(String, bool, ValueChanged<bool>)> items;
  final bool canModify;
  const NxCmPermissions(
      {super.key, required this.items, required this.canModify});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 4),
        children: [
          for (final (label, allowed, onChanged) in items)
            InkWell(
              hoverColor: c.soft,
              onTap: canModify ? () => onChanged(!allowed) : null,
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Expanded(
                    child: Text(nxT('cm.may.$label'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: nxText(context,
                            size: 13, color: allowed ? c.fg : c.muted)),
                  ),
                  NxSwitch(
                      value: allowed, onChanged: canModify ? onChanged : null),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}

/// Files the other side sent, fetched or changed.
class NxCmFileLog extends StatelessWidget {
  final List<CmFileLog> jobs;
  const NxCmFileLog(this.jobs, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    if (jobs.isEmpty) {
      return Center(
        child: Text(nxT('cm.log.empty'),
            style: nxText(context, size: 13.5, color: c.muted)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      itemCount: jobs.length,
      separatorBuilder: (_, __) => Divider(height: 1, color: c.border),
      itemBuilder: (context, i) => _row(context, jobs[i]),
    );
  }

  Widget _row(BuildContext context, CmFileLog item) {
    final c = NxColors.of(context);
    final (icon, action) = switch (item.action) {
      CmFileAction.localToRemote => (Icons.arrow_back, 'received'),
      CmFileAction.remoteToLocal => (Icons.arrow_forward, 'sent'),
      CmFileAction.remove => (Icons.delete_outline, 'deleted'),
      CmFileAction.createDir => (Icons.create_new_folder_outlined, 'created'),
      CmFileAction.rename => (Icons.edit_outlined, 'renamed'),
      CmFileAction.none => (Icons.insert_drive_file_outlined, null),
    };
    final running = item.totalSize > 0 && item.state == JobState.inProgress;
    final note = [
      if (action != null) nxT('cm.log.$action'),
      if (item.totalSize > 0) readableFileSize(item.totalSize.toDouble()),
      if (running) '${readableFileSize(item.speed)}/s',
      if (item.isTransfer() && item.state != JobState.inProgress)
        translate(item.display()),
    ].where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(children: [
        Icon(icon, size: 17, color: c.muted),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.fileName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: nxText(context, size: 13.5)),
              const SizedBox(height: 2),
              Text(note, style: nxText(context, size: 12, color: c.muted)),
              if (running) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: (item.finishedSize / item.totalSize).clamp(0.0, 1.0),
                    minHeight: 4,
                    color: c.fg,
                    backgroundColor: c.soft,
                  ),
                ),
              ],
            ],
          ),
        ),
      ]),
    );
  }
}
