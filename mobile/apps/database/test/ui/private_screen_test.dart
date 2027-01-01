import 'package:dbui_screen_cover/dbui_screen_cover.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Secret extends StatefulWidget {
  const _Secret(this.child);
  final Widget child;
  @override
  State<_Secret> createState() => _SecretState();
}

class _SecretState extends State<_Secret> with PrivateScreen {
  @override
  Widget build(BuildContext context) => widget.child;
}

void main() {
  testWidgets('nested secrets override screenshot preference until last exit', (
    tester,
  ) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dbui_screen_cover'),
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
    await VaultScreenCover.disable();
    await tester.pumpWidget(const _Secret(_Secret(SizedBox())));
    expect(calls.last, 'enable');
    await tester.pumpWidget(const _Secret(SizedBox()));
    expect(calls.last, 'enable');
    await tester.pumpWidget(const SizedBox());
    expect(calls.last, 'disable');
    await VaultScreenCover.enable();
  });
}
