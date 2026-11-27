import 'package:flutter/material.dart';

import 'cloud_sync_controller.dart';
import 'cloud_sync_strings.dart';

class CloudSyncStatusPill extends StatelessWidget {
  final SmartCloudSyncController controller;
  final CloudSyncStrings strings;

  const CloudSyncStatusPill({
    super.key,
    required this.controller,
    this.strings = const CloudSyncStrings(),
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final hasPending = controller.pendingCount > 0;
        final bg = controller.isSyncing
            ? scheme.secondaryContainer
            : hasPending
                ? scheme.tertiaryContainer
                : scheme.primaryContainer;
        final fg = controller.isSyncing
            ? scheme.onSecondaryContainer
            : hasPending
                ? scheme.onTertiaryContainer
                : scheme.onPrimaryContainer;
        final label = controller.isSyncing
            ? strings.syncingLabel
            : hasPending
                ? strings.pendingCountFormatter(controller.pendingCount)
                : strings.syncedLabel;

        return InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => controller.flushOutbox(ignoreBackoff: true),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  controller.isSyncing
                      ? Icons.sync_rounded
                      : hasPending
                          ? Icons.cloud_upload_outlined
                          : Icons.cloud_done_outlined,
                  size: 16,
                  color: fg,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class CloudSyncSettingsTile extends StatelessWidget {
  final SmartCloudSyncController controller;
  final CloudSyncStrings strings;

  const CloudSyncSettingsTile({
    super.key,
    required this.controller,
    this.strings = const CloudSyncStrings(),
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final subtitle = controller.pendingCount > 0
            ? strings.pendingCountFormatter(controller.pendingCount)
            : controller.lastSyncedAt == null
                ? strings.neverSyncedLabel
                : strings.syncedLabel;

        return ListTile(
          leading: Icon(
            controller.pendingCount > 0
                ? Icons.cloud_queue_rounded
                : Icons.cloud_done_outlined,
          ),
          title: Text(strings.settingsTileTitle),
          subtitle: Text(subtitle),
          trailing: FilledButton.tonal(
            onPressed: controller.isSyncing
                ? null
                : () {
                    if (controller.deadLetterCount > 0) {
                      controller.retryDeadLetters();
                    } else {
                      controller.flushOutbox(ignoreBackoff: true);
                    }
                  },
            child: Text(
              controller.deadLetterCount > 0
                  ? strings.retryFailedLabel
                  : strings.syncNowLabel,
            ),
          ),
        );
      },
    );
  }
}
