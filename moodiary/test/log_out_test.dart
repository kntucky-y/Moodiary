import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/services/push_notifications_service.dart';
import 'package:moodiary/services/session_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'laptop/support.dart';

void main() {
  group('push messages after log out', () {
    late int deleted;
    late bool offline;
    late PushNotificationsService push;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      deleted = 0;
      offline = false;
      push = PushNotificationsService.forTest(
        getToken: () async => 'phone',
        deleteToken: () async {
          if (offline) throw Exception('offline');
          deleted++;
        },
      );
    });

    testLaptop('the server forgets the phone', (tester) async {
      await push.forgetAccount('old');
      expect(sent.single, startsWith('DELETE /api/auth/push-token'));
      await push.finishForgetting();
      expect(deleted, 0);
    });

    testLaptop('the phone drops its token when the server cannot', (
      tester,
    ) async {
      loginRefused = true;
      await push.forgetAccount('old');
      expect(deleted, 1);
      await push.finishForgetting();
      expect(deleted, 1);
    });

    testLaptop('an offline log out is finished at the next start', (
      tester,
    ) async {
      sendingFails = offline = true;
      await push.forgetAccount('old');
      await push.finishForgetting();
      expect(deleted, 0);
      offline = false;
      await push.finishForgetting();
      expect(deleted, 1);
    });

    testLaptop('the next person keeps the phone they registered', (
      tester,
    ) async {
      sendingFails = offline = true;
      await push.forgetAccount('old');
      sendingFails = offline = false;
      await SessionStore.instance.setToken('new');
      await push.syncWithAuthToken('new');
      await push.finishForgetting();
      expect(deleted, 0);
      await SessionStore.instance.clearSession();
    });
  });
}
