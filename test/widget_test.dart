
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:whatapp_app/main.dart';
import 'package:whatapp_app/providers/locale_provider.dart';
import 'package:whatapp_app/providers/theme_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('App displays startup error screen', (WidgetTester tester) async {
    final localeProvider = LocaleProvider();
    await localeProvider.load();

    final themeProvider = ThemeProvider();
    await themeProvider.load();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<LocaleProvider>.value(
            value: localeProvider,
          ),
          ChangeNotifierProvider<ThemeProvider>.value(
            value: themeProvider,
          ),
        ],
        child: const MyApp(
          startupError: 'Test Firebase startup error',
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(
      find.text('Test Firebase startup error'),
      findsOneWidget,
    );
  });
}
