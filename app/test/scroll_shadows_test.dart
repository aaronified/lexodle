import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';

void main() {
  const top = ValueKey('scroll-shadow-top');
  const bottom = ValueKey('scroll-shadow-bottom');

  Widget app(int rows) => MaterialApp(
    scrollBehavior: const AppScrollBehavior(),
    home: Scaffold(
      body: ListView(
        children: [for (var i = 0; i < rows; i++) const SizedBox(height: 100)],
      ),
    ),
  );

  testWidgets('a shadow shows on each edge with more beyond it', (t) async {
    await t.pumpWidget(app(20));
    await t.pumpAndSettle();
    expect(find.byKey(top), findsNothing);
    expect(find.byKey(bottom), findsOneWidget);
    await t.drag(find.byType(ListView), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(find.byKey(top), findsOneWidget);
    expect(find.byKey(bottom), findsOneWidget);
    await t.drag(find.byType(ListView), const Offset(0, -3000));
    await t.pumpAndSettle();
    expect(find.byKey(bottom), findsNothing);
  });

  testWidgets('no shadow when nothing scrolls', (t) async {
    await t.pumpWidget(app(2));
    await t.pumpAndSettle();
    expect(find.byKey(top), findsNothing);
    expect(find.byKey(bottom), findsNothing);
  }, variant: TargetPlatformVariant.desktop());
}
