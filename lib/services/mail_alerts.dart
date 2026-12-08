import '../models/mail_message.dart';
import '../l10n/l10n.dart';

/// Letters to notify about after a background look at the newest inbox letters:
/// unread ones that arrived after the last check (mailbox UIDs only grow).
///
/// [lastUid] is null on the very first check: then nothing is reported and only the
/// newest UID is remembered, so turning notifications on doesn't announce the whole
/// unread backlog. Returns the letters and the UID to remember for the next check.
({List<MailSummary> fresh, int? lastUid}) newMailSince(List<MailSummary> inbox, int? lastUid) {
  var newest = lastUid;
  for (final m in inbox) {
    if (newest == null || m.uid > newest) newest = m.uid;
  }
  if (lastUid == null) return (fresh: const [], lastUid: newest);
  return (
    fresh: inbox.where((m) => m.uid > lastUid && !m.isSeen).toList(),
    lastUid: newest,
  );
}

/// "1 новое письмо", "3 новых письма", "12 новых писем".
String newLettersCount(int n) =>
    '$n ${plural(n, 'новое письмо', 'новых письма', 'новых писем', en: 'new email', enMany: 'new emails')}';
