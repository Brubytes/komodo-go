import 'package:gap/gap.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/menus/komodo_select_menu_field.dart';
import 'package:komodo_go/features/providers/data/models/git_provider_account.dart';
import 'package:material_ui/material_ui.dart';

/// Git provider and account of a resource. Both offer the accounts known to
/// Komodo and accept any other value.
class GitAccountFields extends StatelessWidget {
  const GitAccountFields({
    required this.provider,
    required this.account,
    required this.accounts,
    super.key,
  });

  final TextEditingController provider;
  final TextEditingController account;
  final List<GitProviderAccount> accounts;

  List<String> _usernames(String domain) => {
    for (final a in accounts)
      if (a.domain.trim() == domain) a.username,
  }.toList()..sort();

  /// An account belongs to one provider, so a known one is dropped when
  /// another provider is picked.
  void _onProviderSelected(String domain) {
    if (!_usernames(domain.trim()).contains(account.text.trim())) {
      account.text = '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final domains = {
      for (final a in accounts)
        if (a.domain.trim().isNotEmpty) a.domain.trim(),
    }.toList()..sort();
    return Column(
      children: [
        KomodoSelectOrCustomField(
          controller: provider,
          label: 'Git provider',
          icon: AppIcons.repos,
          onSelected: _onProviderSelected,
          options: [
            for (final domain in domains)
              KomodoSelectMenuItem(value: domain, label: domain),
          ],
        ),
        const Gap(AppSpacing.md),
        ListenableBuilder(
          listenable: provider,
          builder: (context, _) => KomodoSelectOrCustomField(
            controller: account,
            label: 'Git account',
            icon: AppIcons.user,
            options: [
              for (final username in _usernames(provider.text.trim()))
                KomodoSelectMenuItem(value: username, label: username),
            ],
          ),
        ),
      ],
    );
  }
}
