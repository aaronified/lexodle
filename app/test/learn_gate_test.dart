import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/routes.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A learn page of any kind: it remembers what it was given when it began.
class _Probe extends StatefulWidget {
  const _Probe();
  static int made = 0;
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  final id = ++_Probe.made;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        children: [
          Text('page $id', key: const ValueKey('probe-id')),
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const AlertDialog(content: Text('a popup')),
              ),
              child: const Text('open'),
            ),
          ),
        ],
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    _Probe.made = 0;
  });

  testWidgets('a learn page keeps its state while a popup is over it', (
    tester,
  ) async {
    await appState.load();
    await tester.pumpWidget(
      MaterialApp(
        home: learnGate(page: 'master', builder: (bank) => const _Probe()),
      ),
    );
    // the words load, then the page is built once
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('page 1'), findsOneWidget);
    // a popup over it, and closed again: the same page, not a new one
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('a popup'), findsOneWidget);
    expect(find.text('page 1'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('a popup'), findsNothing);
    expect(find.text('page 1'), findsOneWidget);
    expect(_Probe.made, 1, reason: 'the page was never made again');
  });
}
