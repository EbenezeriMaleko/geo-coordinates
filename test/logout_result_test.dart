import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/auth/services/auth_service.dart';
import 'package:taref_gps/features/auth/services/auth_session_store.dart';

class _LogoutService extends AuthService {
  _LogoutService(this.fail);
  final bool fail;
  @override
  Future<MessageResponse> logout(String bearerToken) async {
    if (fail) throw const AuthException('Offline');
    return const MessageResponse(success: true, message: 'Signed out');
  }
}

void main() {
  late Directory directory;
  late Box box;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('logout_results_');
    Hive.init(directory.path);
    box = await Hive.openBox('landbox');
    await box.put('local-draft', {'name': 'Keep this record'});
    await AuthSessionStore().save(
      AuthSession(
        user: AuthUser.fromJson({
          'id': 1,
          'name': 'Test user',
          'email': 'test@example.test',
        }),
        token: 'synthetic-token',
      ),
    );
  });
  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  for (final fail in [false, true]) {
    test(
      'logout reports server confirmation and clears local access: failure=$fail',
      () async {
        final container = ProviderContainer(
          overrides: [
            authServiceProvider.overrideWithValue(_LogoutService(fail)),
          ],
        );
        addTearDown(container.dispose);
        final confirmed = await container
            .read(authSessionProvider.notifier)
            .logout();
        expect(confirmed, !fail);
        expect(container.read(authSessionProvider).isLoggedIn, isFalse);
        expect(AuthSessionStore().read().token, isEmpty);
        expect(box.get('local-draft'), isNotNull);
        expect(box.values.any((value) => value == 'synthetic-token'), isFalse);
      },
    );
  }
  test(
    'an expired or already-revoked token counts as confirmed sign-out',
    () async {
      final result = await http.runWithClient(
        () => AuthService().logout('synthetic-token'),
        () => MockClient(
          (request) async =>
              http.Response('{"message":"Unauthenticated."}', 401),
        ),
      );
      expect(result.success, isTrue);
    },
  );
}
