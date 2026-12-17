import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:ForgeForm/core/app_router.dart';

/// Signing in lands on `/` alone: no back arrow into the screens that were
/// pushed to sign in, and the router still owns `/`, so a pushed route comes
/// back to the same app instead of a second one built under it (#255).
void main() {
  testWidgets('signing in leaves the app as the only route', (tester) async {
    var signedIn = false;
    var homes = 0;
    final router = GoRouter(
      navigatorKey: AppRouter.navigatorKey,
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => signedIn
              ? _Home(onMount: () => homes++, onDispose: () => homes--)
              : Builder(
                  builder: (context) => Scaffold(
                    body: TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            appBar: AppBar(),
                            body: TextButton(
                              onPressed: () {
                                signedIn = true;
                                AppRouter.showRoot();
                              },
                              child: const Text('Sign in'),
                            ),
                          ),
                        ),
                      ),
                      child: const Text('Welcome'),
                    ),
                  ),
                ),
        ),
        GoRoute(
          path: '/weight-tracking',
          builder: (_, __) => Scaffold(appBar: AppBar(title: const Text('W'))),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    await tester.tap(find.text('Welcome'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);

    await tester.tap(find.text('Weight'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(homes, 1);
    expect(find.byType(BackButton), findsNothing);
    expect(find.text('Welcome', skipOffstage: false), findsNothing);
  });
}

class _Home extends StatefulWidget {
  final VoidCallback onMount;
  final VoidCallback onDispose;

  const _Home({required this.onMount, required this.onDispose});

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Home')),
    body: TextButton(
      onPressed: () => context.push('/weight-tracking'),
      child: const Text('Weight'),
    ),
  );
}
