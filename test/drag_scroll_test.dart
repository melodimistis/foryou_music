import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/app/scroll_behavior.dart';

void main() {
  testWidgets('mouse drags scroll shelves sideways, not other lists', (
    tester,
  ) async {
    final shelf = ScrollController();
    final page = ScrollController();
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const ForYouScrollBehavior(),
        home: Scaffold(
          body: ListView(
            controller: page,
            children: [
              SizedBox(
                height: 120,
                child: DragScroll(
                  child: ListView.builder(
                    controller: shelf,
                    scrollDirection: Axis.horizontal,
                    itemCount: 30,
                    itemBuilder: (context, i) => GestureDetector(
                      onTap: () => taps++,
                      child: SizedBox(width: 100, child: Text('card $i')),
                    ),
                  ),
                ),
              ),
              for (var i = 0; i < 40; i++)
                SizedBox(height: 60, child: Text('row $i')),
            ],
          ),
        ),
      ),
    );

    await tester.drag(
      find.text('card 2'),
      const Offset(-300, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(shelf.offset, greaterThan(200));
    expect(taps, 0);

    await tester.tap(find.text('card 4'), kind: PointerDeviceKind.mouse);
    expect(taps, 1);

    await tester.drag(
      find.text('row 3'),
      const Offset(0, -300),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(page.offset, 0);
  });
}
