import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:djobs/core/widgets/photo_preview.dart';
import 'package:djobs/core/widgets/ui.dart';

// A 1x1 PNG, enough for the preview to show something.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

/// A form with a search box (like the partner manager search) and a photo button.
class _Form extends StatefulWidget {
  const _Form({required this.onPhoto});
  final Future<void> Function(BuildContext) onPhoto;
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  final search = FocusNode();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextField(focusNode: search, decoration: const InputDecoration(hintText: 'Search partner managers')),
        Builder(builder: (c) => TextButton(onPressed: () => widget.onPhoto(c), child: const Text('Add photo'))),
      ],
    ),
  );
}

Future<FocusNode> _openForm(WidgetTester t, Future<void> Function(BuildContext) onPhoto) async {
  await t.pumpWidget(MaterialApp(home: _Form(onPhoto: onPhoto)));
  // Tap the search, then hide the keyboard the Android way (back key): the box keeps focus.
  await t.tap(find.byType(TextField));
  await t.pump();
  final node = t.state<_FormState>(find.byType(_Form)).search;
  expect(node.hasFocus, isTrue);
  return node;
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('"Use this photo" does not send the person back to the search box', (t) async {
    final search = await _openForm(t, (c) => previewPhoto(c, _png));
    await t.tap(find.text('Add photo'));
    await _settle(t);
    expect(find.text('Use this photo?'), findsOneWidget);
    expect(search.hasFocus, isFalse, reason: 'no keyboard over the preview');

    await t.tap(find.text('Use this photo'));
    await _settle(t);
    expect(find.text('Use this photo?'), findsNothing);
    expect(search.hasFocus, isFalse, reason: 'focus is not given back to the search box');
    expect(t.takeException(), isNull);
  });

  testWidgets('choosing camera or gallery in a sheet, then the preview, keeps the form still', (t) async {
    final search = await _openForm(t, (c) async {
      dropFocus();
      await showModalBottomSheet<void>(
        context: c,
        builder: (s) => TextButton(onPressed: () => Navigator.pop(s), child: const Text('Take a photo')),
      );
      if (c.mounted) await previewPhoto(c, _png);
    });
    await t.tap(find.text('Add photo'));
    await _settle(t);
    await t.tap(find.text('Take a photo'));
    await _settle(t);
    expect(search.hasFocus, isFalse, reason: 'closing the sheet does not refocus the search');
    await t.tap(find.text('Take another'));
    await _settle(t);
    expect(search.hasFocus, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('without dropping focus first, Flutter refocuses the search (the old bug)', (t) async {
    final search = await _openForm(
      t,
      (c) => Navigator.of(c).push(MaterialPageRoute<void>(
        builder: (r) => Scaffold(body: TextButton(onPressed: () => Navigator.pop(r), child: const Text('Close'))),
      )),
    );
    await t.tap(find.text('Add photo'));
    await _settle(t);
    await t.tap(find.text('Close'));
    await _settle(t);
    expect(search.hasFocus, isTrue, reason: 'this is why every photo flow calls dropFocus()');
  });

  testWidgets('profile pictures are cropped to show the whole head, also on the ID card', (t) async {
    expect(faceCrop.y, lessThan(0), reason: 'a little above the middle');
    expect(faceCrop.y, greaterThan(-1), reason: 'not from the very top (that cut faces at the eyes)');

    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            PersonAvatar(id: 'x', initials: 'KM', photoUrl: 'https://example.com/me.jpg', size: 80),
            SizedBox(
              width: 330,
              child: ProCard(
                id: 'x',
                name: 'Kwame Mensah',
                initials: 'KM',
                trade: 'Plumber',
                regId: 'DJ-1',
                tone: Colors.teal,
                photoUrl: 'https://example.com/me.jpg',
              ),
            ),
          ],
        ),
      ),
    ));
    await t.pump();
    final pictures = t.widgetList<Image>(find.byType(Image)).where((i) => i.image is NetworkImage).toList();
    expect(pictures, hasLength(2), reason: 'the card shows the real photo, not only initials');
    for (final p in pictures) {
      expect(p.alignment, faceCrop);
      expect(p.fit, BoxFit.cover);
    }
  });
}
