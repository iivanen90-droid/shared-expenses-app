import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:home_feature/src/domain/repository/sync_monitor.dart';

class SyncBanner extends StatefulWidget {
  const SyncBanner({required this.monitor, super.key});

  final SyncMonitor monitor;

  @override
  State<SyncBanner> createState() => _SyncBannerState();
}

class _SyncBannerState extends State<SyncBanner> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => widget.monitor.retry());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _review(SyncConflict conflict) async {
    final title = LocaleKeys.syncConflict.tr(context: context, args: [conflict.name]);
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(LocaleKeys.syncReplaceWarning.tr(context: context)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(LocaleKeys.syncKeep.tr(context: context)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(LocaleKeys.syncReplace.tr(context: context)),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    widget.monitor.acceptServer(conflict);
  }

  @override
  Widget build(BuildContext context) {
    final monitor = widget.monitor;
    return StreamBuilder<SyncPhase>(
      stream: monitor.updates,
      initialData: monitor.phase,
      builder: (context, snapshot) {
        final conflict = monitor.conflict;
        final phase = monitor.phase;
        if (phase == SyncPhase.idle) return const SizedBox.shrink();

        final label = switch (phase) {
          SyncPhase.syncing => LocaleKeys.syncRunning,
          SyncPhase.synced => LocaleKeys.syncComplete,
          SyncPhase.conflict => LocaleKeys.syncConflict,
          SyncPhase.blocked => LocaleKeys.syncBlocked,
          _ => LocaleKeys.syncWaiting,
        };
        final names = [if (conflict != null) conflict.name];
        final message = label.tr(context: context, args: names);

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              Icon(_icon(phase), size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(message, style: Theme.of(context).textTheme.bodySmall)),
              if (phase == SyncPhase.waiting || phase == SyncPhase.blocked)
                TextButton(
                  onPressed: monitor.retry,
                  child: Text(LocaleKeys.retry.tr(context: context)),
                ),
              if (phase == SyncPhase.conflict && conflict != null)
                TextButton(
                  onPressed: () => _review(conflict),
                  child: Text(LocaleKeys.syncReview.tr(context: context)),
                ),
            ],
          ),
        );
      },
    );
  }

  IconData _icon(SyncPhase phase) => switch (phase) {
    SyncPhase.synced => Icons.cloud_done_outlined,
    SyncPhase.waiting => Icons.cloud_off_outlined,
    SyncPhase.conflict || SyncPhase.blocked => Icons.warning_amber,
    _ => Icons.sync,
  };
}
