import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/ui/turnstile/turnstile.dart';

void main() {
  testWidgets('buildTurnstileWidget returns widget and initial status', (tester) async {
    String? token;
    final widget = buildTurnstileWidget(
      onTokenChanged: (t) => token = t,
    );

    await tester.pumpWidget(widget);
    expect(token, isNull);
    expect(find.byWidget(widget), findsOneWidget);
    expect(isTurnstileVerified(), isTrue);
  });
}
