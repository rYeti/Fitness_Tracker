import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/feature/auth/data/models/auth_response_model.dart';
import 'package:ForgeForm/feature/auth/presentation/sign_out.dart';
import 'package:ForgeForm/feature/chat/data/attachment_store.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What a device keeps of an account once it is gone. Account deletion used
/// to leave every row, photo and chat attachment on the phone, and the
/// login-time backstop compared usernames — which a deleted account frees for
/// the next person to register. See docs/security-client-data-hygiene.md.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  AuthResponseModel user({required String id, String username = 'alex'}) =>
      AuthResponseModel(
        id: id,
        token: 't',
        expiration: DateTime.utc(2026, 11, 1),
        refreshToken: 'r',
        username: username,
        email: '$username@example.invalid',
        firstName: 'Alex',
        lastName: 'Brandt',
        dateOfBirth: DateTime.utc(1990, 4, 2),
      );

  group('the login-time backstop', () {
    test('a freed username registered again is a different account', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await rememberAccount(prefs, user(id: 'old-id'));

      expect(isDifferentAccount(prefs, user(id: 'new-id')), isTrue);
      expect(isDifferentAccount(prefs, user(id: 'old-id')), isFalse);
    });

    test('the same account under a new username is the same account', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await rememberAccount(prefs, user(id: 'id-1', username: 'alex'));

      expect(
        isDifferentAccount(prefs, user(id: 'id-1', username: 'alex_b')),
        isFalse,
      );
    });

    test('a device that recorded only a username falls back to it', () async {
      SharedPreferences.setMockInitialValues({'last_logged_in_user': 'alex'});
      final prefs = await SharedPreferences.getInstance();

      expect(isDifferentAccount(prefs, user(id: 'id-1')), isFalse);
      expect(isDifferentAccount(prefs, user(id: 'id-2', username: 'sam')),
          isTrue);

      await rememberAccount(prefs, user(id: 'id-1'));
      expect(prefs.getString(lastUserIdPrefsKey), 'id-1');
    });
  });

  test('clearing the account empties the database, its preferences and its '
      'chat media', () async {
    SharedPreferences.setMockInitialValues({
      'last_sync_timestamp': '2026-10-01T00:00:00Z',
      'active_workout_scheduled_id': 4,
    });
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    await db
        .into(db.foodItem)
        .insert(
          FoodItemCompanion.insert(
            name: 'Skyr',
            calories: 63,
            protein: 11,
            carbs: 4,
            fat: 0,
          ),
        );
    final attachments = _FakeAttachmentStore();

    await clearAccountFromDevice(
      db,
      goals: UserGoalsProvider(db),
      attachments: attachments,
    );

    expect(await db.select(db.foodItem).get(), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('last_sync_timestamp'), isNull);
    expect(prefs.getInt('active_workout_scheduled_id'), isNull);
    expect(attachments.cleared, isTrue);
  });
}

class _FakeAttachmentStore implements AttachmentStore {
  bool cleared = false;

  @override
  Future<void> clearAll() async => cleared = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
