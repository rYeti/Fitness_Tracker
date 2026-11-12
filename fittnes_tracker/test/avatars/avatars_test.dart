import 'dart:convert';
import 'dart:typed_data';

import 'package:ForgeForm/core/avatars/avatar_provider.dart';
import 'package:ForgeForm/core/avatars/avatar_repository.dart';
import 'package:ForgeForm/core/widgets/client_avatar.dart';
import 'package:ForgeForm/feature/auth/presentation/widgets/profile_picture_editor.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// A real 1 × 1 PNG, so `Image.memory` has something it can decode.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// Stands in for the API and the bucket.
class _FakeRepository implements AvatarRepository {
  _FakeRepository({Map<String, String>? people, this.enabled = true})
    : people = people ?? {};

  /// User id → avatar id, as the server holds it.
  Map<String, String> people;
  bool enabled;
  Object? listError;
  Object? setError;
  Object? removeError;
  Object? downloadError;
  int downloads = 0;
  int lists = 0;
  final List<String> setIds = [];

  @override
  Future<AvatarList> list() async {
    lists++;
    if (listError != null) throw listError!;
    return AvatarList.fromJson({
      'me': 'me',
      'enabled': enabled,
      'maxBytes': 262144,
      'people': [
        for (final e in people.entries)
          {
            'userId': e.key,
            'avatarId': e.value,
            'url': 'https://fake-r2.test/avatar/${e.key}/${e.value}',
          },
        {'userId': 7, 'avatarId': null}, // malformed: dropped, not fatal
      ],
    });
  }

  @override
  Future<void> set(String id, Uint8List jpeg) async {
    if (setError != null) throw setError!;
    setIds.add(id);
    people['me'] = id;
  }

  @override
  Future<void> remove() async {
    if (removeError != null) throw removeError!;
    people.remove('me');
  }

  @override
  Future<Uint8List> download(Uri url) async {
    downloads++;
    if (downloadError != null) throw downloadError!;
    return _png;
  }
}

AvatarProvider _provider(_FakeRepository repository, {bool tooLarge = false}) =>
    AvatarProvider(
      repository: repository,
      prepare: (original, _) async => tooLarge ? null : original,
      baseDir: () async => null,
    );

void main() {
  group('AvatarProvider', () {
    test('a picture is fetched once and then held', () async {
      final repository = _FakeRepository(people: {'client': 'a1'});
      final provider = _provider(repository);
      await provider.load();

      expect(provider.bytesOf('client'), isNull);
      expect(provider.bytesOf('client'), isNull);
      await pumpEventQueue();

      expect(provider.bytesOf('client'), _png);
      expect(repository.downloads, 1);
      expect(provider.bytesOf('nobody'), isNull);
    });

    test('the first avatar asked for reads the list, once', () async {
      final repository = _FakeRepository(people: {'client': 'a1'});
      final provider = _provider(repository);

      expect(provider.bytesOf('client'), isNull);
      provider.bytesOf('client');
      await pumpEventQueue();
      provider.bytesOf('client');
      await pumpEventQueue();

      expect(repository.lists, 1);
      expect(provider.enabled, isTrue);
      expect(provider.bytesOf('client'), _png);
    });

    test('a reload does not download a picture already held', () async {
      final repository = _FakeRepository(people: {'client': 'a1'});
      final provider = _provider(repository);
      await provider.load();
      provider.bytesOf('client');
      await pumpEventQueue();

      await provider.load();
      expect(provider.bytesOf('client'), _png);
      expect(repository.downloads, 1);

      // A new picture is a new id, and only that is fetched.
      repository.people['client'] = 'a2';
      await provider.load();
      expect(provider.bytesOf('client'), isNull);
      await pumpEventQueue();
      expect(repository.downloads, 2);
    });

    test('a failed download is asked for again only after the next load', () async {
      final repository = _FakeRepository(people: {'client': 'a1'})
        ..downloadError = StateError('expired');
      final provider = _provider(repository);
      await provider.load();

      provider.bytesOf('client');
      await pumpEventQueue();
      provider.bytesOf('client');
      await pumpEventQueue();
      expect(repository.downloads, 1);

      repository.downloadError = null;
      await provider.load();
      provider.bytesOf('client');
      await pumpEventQueue();
      expect(provider.bytesOf('client'), _png);
    });

    test('a failed load keeps what is shown', () async {
      final repository = _FakeRepository(people: {'me': 'a1'});
      final provider = _provider(repository);
      await provider.load();
      provider.bytesOf('', self: true);
      await pumpEventQueue();

      repository.listError = StateError('offline');
      await provider.load();

      expect(provider.enabled, isTrue);
      expect(provider.bytesOf('', self: true), _png);
    });

    test('setting a picture shows it without a download', () async {
      final repository = _FakeRepository();
      final provider = _provider(repository);
      await provider.load();
      expect(provider.hasMine, isFalse);

      expect(await provider.setMine(_png), AvatarChange.done);

      expect(provider.hasMine, isTrue);
      expect(provider.bytesOf('', self: true), _png);
      expect(repository.downloads, 0);
      expect(provider.busy, isFalse);
    });

    test('a second tap while one upload runs is not a second upload', () async {
      final repository = _FakeRepository();
      final provider = _provider(repository);
      await provider.load();

      final first = provider.setMine(_png);
      expect(await provider.setMine(_png), AvatarChange.failed);
      expect(await first, AvatarChange.done);
      expect(repository.setIds, hasLength(1));
    });

    test('a failed or oversized upload keeps the old picture', () async {
      final repository = _FakeRepository(people: {'me': 'a1'});
      final provider = _provider(repository);
      await provider.load();
      provider.bytesOf('', self: true);
      await pumpEventQueue();

      repository.setError = StateError('offline');
      expect(await provider.setMine(Uint8List(3)), AvatarChange.failed);
      expect(provider.bytesOf('', self: true), _png);

      final big = _provider(repository, tooLarge: true);
      await big.load();
      expect(await big.setMine(Uint8List(3)), AvatarChange.tooLarge);
      expect(repository.setIds, isEmpty);
    });

    test('removing needs the server to confirm', () async {
      final repository = _FakeRepository(people: {'me': 'a1'});
      final provider = _provider(repository);
      await provider.load();

      repository.removeError = StateError('offline');
      expect(await provider.removeMine(), isFalse);
      expect(provider.hasMine, isTrue);

      repository.removeError = null;
      expect(await provider.removeMine(), isTrue);
      expect(provider.hasMine, isFalse);
    });

    test('nothing is offered before a read, or on a server with no store', () async {
      final provider = _provider(_FakeRepository(enabled: false));
      expect(provider.enabled, isFalse);
      await provider.load();
      expect(provider.enabled, isFalse);
      expect(await provider.setMine(_png), AvatarChange.failed);
    });

    test('sign-out forgets everyone', () async {
      final provider = _provider(_FakeRepository(people: {'client': 'a1'}));
      await provider.load();
      provider.bytesOf('client');
      await pumpEventQueue();

      await provider.clear();

      expect(provider.bytesOf('client'), isNull);
      expect(provider.enabled, isFalse);
    });
  });

  group('ClientAvatar', () {
    Future<void> show(WidgetTester tester, AvatarProvider? provider) async {
      const avatar = MaterialApp(
        home: Center(child: ClientAvatar(initials: 'RM', clientId: 'client')),
      );
      await tester.pumpWidget(
        provider == null
            ? avatar
            : ChangeNotifierProvider.value(value: provider, child: avatar),
      );
    }

    testWidgets('initials with no provider above it', (tester) async {
      await show(tester, null);
      expect(find.text('RM'), findsOneWidget);
    });

    testWidgets('the picture once it is here, initials until then', (tester) async {
      final provider = _provider(_FakeRepository(people: {'client': 'a1'}));
      await show(tester, provider);
      expect(find.text('RM'), findsOneWidget);

      await tester.runAsync(provider.load);
      await tester.pump();
      await tester.runAsync(pumpEventQueue);
      await tester.pump();

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('RM'), findsNothing);
      expect(tester.getSize(find.byType(Image)), const Size(40, 40));
    });

    testWidgets('initials when the picture cannot be fetched', (tester) async {
      final repository = _FakeRepository(people: {'client': 'a1'})
        ..downloadError = StateError('gone');
      final provider = _provider(repository);
      await show(tester, provider);
      await tester.runAsync(provider.load);
      await tester.pump();
      await tester.runAsync(pumpEventQueue);
      await tester.pump();

      expect(find.text('RM'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  });

  group('ProfilePictureEditor', () {
    Future<AvatarProvider> open(
      WidgetTester tester,
      _FakeRepository repository, {
      String locale = 'en',
      bool load = true,
    }) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final provider = _provider(repository);
      if (load) await provider.load();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            locale: Locale(locale),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: ProfilePictureEditor(
                name: 'Robert Meyer',
                pick: (_) async => _png,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return provider;
    }

    testWidgets('no edit action before a read or without a store', (tester) async {
      await open(tester, _FakeRepository()..listError = StateError('offline'), load: false);
      expect(find.byType(IconButton), findsNothing);
      expect(find.text('RM'), findsOneWidget);

      await open(tester, _FakeRepository(enabled: false));
      expect(find.byType(IconButton), findsNothing);
    });

    testWidgets('the edit action is a labelled 44 px target, in German too', (tester) async {
      await open(tester, _FakeRepository(), locale: 'de');

      expect(find.byTooltip('Profilbild ändern'), findsOneWidget);
      final size = tester.getSize(find.byType(IconButton));
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
      expect(find.text('Dein Trainer oder deine Kunden sehen dieses Bild.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('choosing a picture sets it', (tester) async {
      final repository = _FakeRepository();
      final provider = await open(tester, repository);

      await tester.tap(find.byTooltip('Change profile picture'));
      await tester.pumpAndSettle();
      // No picture yet, so nothing to remove.
      expect(find.text('Remove picture'), findsNothing);
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();

      expect(repository.setIds, hasLength(1));
      expect(provider.hasMine, isTrue);
    });

    testWidgets('a failed upload says so', (tester) async {
      final repository = _FakeRepository()..setError = StateError('offline');
      await open(tester, repository);

      await tester.tap(find.byTooltip('Change profile picture'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();

      expect(
        find.text("Couldn't save the picture. Check your connection and try again."),
        findsOneWidget,
      );
    });

    testWidgets('removing asks first', (tester) async {
      final repository = _FakeRepository(people: {'me': 'a1'});
      final provider = await open(tester, repository);

      await tester.tap(find.byTooltip('Change profile picture'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove picture'));
      await tester.pumpAndSettle();
      expect(provider.hasMine, isTrue);
      expect(find.text('Remove your profile picture?'), findsOneWidget);

      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(provider.hasMine, isFalse);
    });
  });
}
