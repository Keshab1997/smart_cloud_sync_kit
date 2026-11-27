class CloudSyncStrings {
  final String syncedLabel;
  final String syncingLabel;
  final String offlineErrorLabel;
  final String settingsTileTitle;
  final String syncNowLabel;
  final String retryFailedLabel;
  final String neverSyncedLabel;
  final String Function(int count) pendingCountFormatter;

  const CloudSyncStrings({
    this.syncedLabel = 'Cloud Synced',
    this.syncingLabel = 'Syncing…',
    this.offlineErrorLabel = 'Offline — queued safely',
    this.settingsTileTitle = 'Cloud Sync & Offline Queue',
    this.syncNowLabel = 'Sync Now',
    this.retryFailedLabel = 'Retry Failed',
    this.neverSyncedLabel = 'Not synced yet',
    this.pendingCountFormatter = _enPending,
  });

  const CloudSyncStrings.bn({
    this.syncedLabel = 'ক্লাউডে সিঙ্ক হয়েছে',
    this.syncingLabel = 'সিঙ্ক হচ্ছে…',
    this.offlineErrorLabel = 'অফলাইন — কিউতে সুরক্ষিত আছে',
    this.settingsTileTitle = 'ক্লাউড সিঙ্ক ও অফলাইন কিউ',
    this.syncNowLabel = 'এখন সিঙ্ক করুন',
    this.retryFailedLabel = 'আবার চেষ্টা করুন',
    this.neverSyncedLabel = 'এখনো সিঙ্ক হয়নি',
    this.pendingCountFormatter = _bnPending,
  });

  static String _enPending(int count) =>
      '$count change${count == 1 ? '' : 's'} waiting offline';

  static String _bnPending(int count) {
    final bnNum = _toBnDigits(count);
    return '$bnNumটি পরিবর্তন অফলাইনে অপেক্ষমাণ';
  }

  static String _toBnDigits(int value) {
    const map = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
    final raw = value.toString();
    final buf = StringBuffer();
    for (final unit in raw.codeUnits) {
      if (unit >= 48 && unit <= 57) {
        buf.write(map[unit - 48]);
      } else {
        buf.writeCharCode(unit);
      }
    }
    return buf.toString();
  }
}
