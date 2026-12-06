import 'package:flutter_test/flutter_test.dart';
import 'package:food_vendor/services/push_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // No Firebase settings in .env (every build until a Firebase project is
  // set up): push must stay off without touching Firebase or Supabase.
  test('without Firebase settings, start and sign-out do nothing', () async {
    String? opened = 'untouched';
    await PushService.instance.start(onOpen: (id) => opened = id);
    await PushService.instance.forget();
    expect(opened, 'untouched');
  });
}
