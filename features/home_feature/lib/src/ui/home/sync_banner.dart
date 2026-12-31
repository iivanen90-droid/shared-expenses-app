import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:home_feature/src/domain/repository/sync_monitor.dart';
import 'package:home_feature/src/ui/home/state/home_cubit.dart';

class SyncBanner extends StatefulWidget {
  const SyncBanner({super.key});

  @override
  State<SyncBanner> createState() => _SyncBannerState();
}

class _SyncBannerState extends State<SyncBanner> {
  late final AppLifecycleListener _lifecycle;
  DialogRoute<bool>? _dialog;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<HomeCubit>();
    _lifecycle = AppLifecycleListener(onResume: cubit.retrySync);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _review(SyncConflict conflict) async {
    final title = LocaleKeys.syncConflict.tr(context: context, args: [conflict.name]);
    final dialog = DialogRoute<bool>(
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
    _dialog = dialog;
    final navigator = Navigator.of(context, rootNavigator: true);
    final accepted = await navigator.push<bool>(dialog);
    _dialog = null;
    if (!mounted) return;
    if (accepted != true) return;
    final cubit = context.read<HomeCubit>();
    cubit.acceptServer(conflict);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<HomeCubit, HomeState>(
      listenWhen: (previous, current) => previous.sync != current.sync,
      listener: (context, state) {
        final dialog = _dialog;
        if (dialog == null) return;
        if (!dialog.isActive) return;
        final phase = state.sync?.phase;
        if (phase != SyncPhase.idle) return;
        final navigator = dialog.navigator;
        navigator?.removeRoute(dialog);
      },
      buildWhen: (previous, current) => previous.sync != current.sync,
      builder: (context, state) {
        final conflict = state.sync?.conflict;
        final phase = state.sync?.phase ?? SyncPhase.idle;
        if (phase == SyncPhase.idle) return const SizedBox.shrink();

        final label = switch (phase) {
          SyncPhase.syncing => LocaleKeys.syncRunning,
          SyncPhase.synced => LocaleKeys.syncComplete,
          SyncPhase.conflict => LocaleKeys.syncConflict,
          SyncPhase.blocked => LocaleKeys.syncBlocked,
          SyncPhase.failed => LocaleKeys.syncFailed,
          _ => LocaleKeys.syncWaiting,
        };
        final canRetry = switch (phase) {
          SyncPhase.waiting || SyncPhase.failed || SyncPhase.blocked => true,
          _ => false,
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
              if (canRetry)
                TextButton(
                  onPressed: context.read<HomeCubit>().retrySync,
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
    SyncPhase.conflict || SyncPhase.blocked || SyncPhase.failed => Icons.warning_amber,
    _ => Icons.sync,
  };
}
