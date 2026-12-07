import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/ui/screens/holiday/gift_wrap_frame.dart';

void main() {
  testWidgets('a show without a logo shows its name on the present', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: const Center(
          child: SizedBox(
            width: 320,
            height: 180,
            child: GiftWrapFrame(
              paper: GiftWrapPaper.peppermint,
              logoUrl: null,
              name: "Bob's Burgers",
            ),
          ),
        ),
      ),
    );
    expect(find.text("Bob's Burgers"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('papers cycle by index', () {
    expect(GiftWrapPaper.forIndex(0), GiftWrapPaper.papers[0]);
    expect(
      GiftWrapPaper.forIndex(GiftWrapPaper.papers.length),
      GiftWrapPaper.papers[0],
    );
  });
}
