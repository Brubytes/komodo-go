import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/features/providers/data/models/git_provider_account.dart';
import 'package:komodo_go/features/providers/presentation/widgets/git_account_fields.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late TextEditingController provider;
  late TextEditingController account;

  Future<void> pump(WidgetTester tester, String domain, String user) async {
    provider = TextEditingController(text: domain);
    account = TextEditingController(text: user);
    addTearDown(provider.dispose);
    addTearDown(account.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GitAccountFields(
            provider: provider,
            account: account,
            accounts: const [
              GitProviderAccount(
                id: '1',
                domain: 'github.com',
                username: 'ann',
              ),
              GitProviderAccount(id: '2', domain: 'gitea.lan', username: 'bob'),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('shows a provider that Komodo does not know once', (
    tester,
  ) async {
    await pump(tester, 'git.example.com', 'me');
    expect(find.text('git.example.com'), findsOneWidget);
    expect(find.text('Git provider'), findsOneWidget);
    expect(find.text('me'), findsOneWidget);
  });

  testWidgets('another provider drops the account of the old one', (
    tester,
  ) async {
    await pump(tester, 'github.com', 'ann');
    await tester.tap(find.text('github.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gitea.lan').last);
    await tester.pumpAndSettle();
    expect(provider.text, 'gitea.lan');
    expect(account.text, isEmpty);
  });
}
