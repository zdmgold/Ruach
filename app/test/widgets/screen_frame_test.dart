import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/widgets/nav_bar.dart';
import 'package:ruach/widgets/screen_frame.dart';

void main() {
  testWidgets('a pinned footer stays clear of the system navigation bar', (WidgetTester tester) async {
    const Key footer = Key('footer');
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(360, 640), padding: EdgeInsets.only(bottom: 48)),
          child: AppTheme(
            data: AppThemeData.light(),
            child: const ScreenFrame(
              navBar: NavBar(title: 'Track'),
              footer: SizedBox(key: footer, height: 56),
              children: <Widget>[SizedBox(height: 2000)],
            ),
          ),
        ),
      ),
    );
    expect(tester.getBottomLeft(find.byKey(footer)).dy, lessThanOrEqualTo(640 - 48));
  });
}
