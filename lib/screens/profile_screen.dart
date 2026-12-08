import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../widgets/student_id_card.dart';
import '../widgets/profile_session_card.dart';
import '../models/user_profile.dart';
import 'campus_map_screen.dart';
import 'settings_screen.dart';
import '../l10n/l10n.dart';

/// The student and their session; everything configurable lives behind the gear.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = context.watch<AuthProvider>();

    final user = auth.userProfile ??
        UserProfile(
          lastName: tr('Студент'),
          firstName: tr('МГТУ'),
          middleName: '',
          groupTitle: auth.currentGroupTitle,
          groupUuid: auth.currentGroupUuid,
          stageUuid: '',
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Профиль')),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: tr('Настройки'),
            onPressed: () => SettingsScreen.open(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (auth.isFullAuth) {
            await auth.refreshProfile();
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            StudentIdCard(user: user, isGuest: auth.isGuest),
            const SizedBox(height: 16),
            const ProfileSessionCard(),
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              elevation: 0,
              color: theme.colorScheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: Icon(Icons.map_outlined, color: theme.colorScheme.primary),
                title: Text(tr('Карта корпусов'), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(tr('Москва и Калуга, как на сайте ЛКС')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => CampusMapScreen.open(context),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.tonalIcon(
              onPressed: () => auth.logout(),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: Text(auth.isGuest ? tr('Выйти из гостевого режима') : tr('Выйти из аккаунта')),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.errorContainer.withValues(alpha: 0.6),
                foregroundColor: theme.colorScheme.onErrorContainer,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
