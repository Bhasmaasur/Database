@Timeout(Duration(minutes: 6))
library;

import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' as app;
import 'package:database/services/collections/collections_service.dart';
import 'package:database/ui/tools/page_canvas.dart';
import 'package:database/ui/tools/page_images.dart';
import 'package:material_ui/material_ui.dart';

import 'app_driver.dart';
import 'pdf_host.dart';

const _atTheTop = {'Text to PDF'};

/// Every tool, on real documents and with the real engine. Needs PDF_HOST, see pdf_host.dart.
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('the PDF tools', skip: PdfHost.script == null, (tester) async {
    final phone = await AppDriver.start(tester);
    final host = await PdfHost.start();
    addTearDown(host.stop);

    File fixture(String name) => File('test/fixtures/$name');
    Future<void> useDocument() => phone.tap('Practice document.pdf');
    Future<void> press(String label) =>
        phone.tap(find.widgetWithText(ButtonComponent, label));
    Future<void> openTool(String title) async {
      final tile = find.bySemanticsLabel(title);
      final isAbove = _atTheTop.contains(title);
      if (isAbove || tile.evaluate().isEmpty) {
        await tester.drag(
          find.byType(Scrollable).last,
          Offset(0, isAbove ? 1200 : -1200),
        );
        await phone.wait(900);
      }
      await phone.tap(tile.last);
    }

    /// A line on the page, in fractions of it.
    Future<void> draw(List<Offset> places) async {
      final page = tester.getRect(find.byType(PagePicture).first);
      Offset at(Offset place) => Offset(
        page.left + place.dx * page.width,
        page.top + place.dy * page.height,
      );
      final finger = await tester.startGesture(at(places.first));
      for (var i = 1; i < places.length; i++) {
        for (var step = 1; step <= 6; step++) {
          await finger.moveTo(
            at(Offset.lerp(places[i - 1], places[i], step / 6)!),
          );
          await phone.wait(16);
        }
      }
      await finger.up();
      await phone.wait();
    }

    Future<List<String>> names() async => [
      for (final file in await CollectionService.instance.getAllFiles())
        file.displayName,
    ];

    /// From the page with the result, by its default or another name.
    Future<void> save(String shot) async {
      await phone.see('Ready');
      await phone.wait(900);
      await phone.shot(shot);
      await press('Save');
      await phone.gone('Ready');
      await phone.see('Tools');
    }

    app.main();
    await phone.tap('Use without an account');
    await phone.tap('Use without backup', last: true);
    await phone.see('Upload important files');
    pickNext([fixture('Practice document.pdf')]);
    await phone.tap('Upload important files');
    await phone.see('Practice document');
    await phone.tap('Save', last: true);
    await phone.see('Practice document.pdf');

    await phone.openTab('Tools');
    await phone.shot('tools');
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -700));
    await phone.wait(900);
    await phone.shot('tools_below');

    // Annotate
    await openTool('Annotate PDF');
    await phone.see('In Database');
    await phone.shot('pick');
    await useDocument();
    await phone.see('Marker');
    await phone.wait(600);
    await draw(const [Offset(.68, .07), Offset(.8, .11), Offset(.92, .06)]);
    await phone.tap('Marker');
    await draw(const [Offset(.12, .3), Offset(.6, .325)]);
    await phone.tap('Underline');
    await draw(const [Offset(.12, .455), Offset(.7, .455)]);
    await tester.drag(find.text('Text'), const Offset(-260, 0));
    await phone.wait(600);
    await phone.tap('Box');
    await draw(const [Offset(.09, .68), Offset(.92, .8)]);
    await phone.tap('Arrow');
    await draw(const [Offset(.8, .9), Offset(.62, .81)]);
    await phone.tap('Text', last: true);
    await tester.tapAt(
      tester.getRect(find.byType(PagePicture).first).bottomCenter -
          const Offset(0, 30),
    );
    await phone.wait(900);
    await phone.type(0, 'Ask about this! किराया 👍');
    await press('Done');
    await phone.shot('annotate');
    await press('Done');
    await save('annotated');
    expect(await names(), hasLength(2));

    // Redact
    await openTool('Redact');
    await useDocument();
    await phone.tap(find.byTooltip('Find and blacken'));
    await phone.type(0, 'SAMPLE-RED-31415');
    await press('Find all');
    await phone.wait(900);
    await draw(const [Offset(.12, .2), Offset(.5, .235)]);
    await phone.shot('redact');
    await press('Blacken for good');
    await press('Blacken');
    await save('redacted');

    // Signature
    await openTool('E-Signature');
    await useDocument();
    await phone.see('Your signature');
    final pad = tester.getRect(find.bySemanticsLabel('Draw here'));
    final pen = await tester.startGesture(
      pad.centerLeft + const Offset(50, 20),
    );
    for (var i = 1; i <= 40; i++) {
      await pen.moveTo(
        pad.centerLeft +
            Offset(50 + i * 6, 20 + (i.isEven ? 1 : -1) * (46 - i * .8)),
      );
      await phone.wait(16);
    }
    await pen.up();
    await phone.shot('signature_pad');
    await press('Use');
    await phone.see('Drag it to its place');
    await tester.drag(
      find.bySemanticsLabel('Signature'),
      const Offset(-10, -8),
    );
    await phone.wait();
    await phone.shot('sign');
    await press('Sign');
    await save('signed');

    // Pages
    await openTool('Reorder, Rotate, Delete');
    await useDocument();
    await phone.see('Tap pages to turn');
    await tester.tap(find.byType(PagePicture).at(1));
    await phone.wait();
    await phone.tap('Turn');
    await phone.shot('pages');
    await phone.tap('Delete', last: true);
    await press('Done');
    await phone.see('2 pages');
    await save('pages_result');

    // Crop, cut, watermark and numbers
    await openTool('Crop Page');
    await useDocument();
    await phone.wait(700);
    await draw(const [Offset(.92, .94), Offset(.85, .62)]);
    await phone.shot('crop');
    await press('Crop');
    await save('cropped');
    await openTool('Cut Page');
    await useDocument();
    await phone.wait(700);
    await phone.shot('cut');
    await press('Cut');
    await phone.see('6 pages');
    await save('cut_result');
    await openTool('Add Watermark');
    await useDocument();
    await phone.wait(700);
    await phone.shot('watermark');
    await press('Add watermark');
    await save('watermarked');
    await openTool('Add Page Numbers');
    await useDocument();
    await phone.wait(700);
    await phone.tap('Page 1');
    await phone.shot('numbers');
    await press('Add numbers');
    await save('numbered');

    // Split and images
    await openTool('Split');
    await useDocument();
    await phone.tap('Evenly');
    await phone.shot('split');
    await press('Make 3 documents');
    await phone.see('3 files');
    await phone.shot('split_result');
    await phone.back();
    await phone.back();
    await openTool('PDF to Image');
    await useDocument();
    await phone.wait(700);
    await phone.shot('to_images');
    await press('Make 3 images');
    await phone.see('3 files');
    await phone.wait(900);
    await phone.shot('images_result');
    await phone.back();
    await phone.back();

    // Text, compress
    await openTool('PDF to Text');
    await useDocument();
    await phone.see('Sample Orchard');
    await phone.shot('to_text');
    await phone.back();
    await openTool('Compress PDF');
    await useDocument();
    await phone.see('Balanced');
    await phone.shot('compress');
    await press('Compress');
    await phone.see('Ready');
    await phone.back();
    await phone.back();

    // Merge with a photo
    final photo = await takePhoto('${phone.directory.path}/Holiday.png');
    pickNext([fixture('Practice document.pdf'), photo]);
    await openTool('Merge PDF & Images');
    await phone.tap('From this phone');
    await phone.see('Make PDF with 4 pages');
    await phone.wait(600);
    await phone.shot('merge');
    await press('Make PDF with 4 pages');
    await phone.see('4 pages');
    await save('merged');

    // Text to PDF
    await openTool('Text to PDF');
    await phone.type(0, 'Packing list');
    await phone.type(1, 'Passport\nCharger\nSun glasses');
    await phone.shot('text_to_pdf');
    tester.testTextInput.hide();
    await phone.wait();
    await press('Make PDF');
    await save('text_result');
    expect(await names(), contains('Packing list.pdf'));

    // A password, and without it again. The original is replaced both times.
    await openTool('Password Protect');
    await phone.tap('Packing list.pdf');
    await phone.type(0, 'garden, 12');
    await phone.type(1, 'garden, 12');
    tester.testTextInput.hide();
    await phone.wait();
    await phone.shot('protect');
    await press('Protect');
    await phone.see('Ready');
    await phone.tap('Replace the original');
    await phone.shot('protected');
    final before = (await names()).length;
    await press('Replace');
    await phone.gone('Ready');
    expect(await names(), hasLength(before));
    await openTool('Remove Protection');
    await phone.tap('Packing list.pdf');
    await phone.see('Password needed');
    await phone.type(0, 'wrong');
    await press('Open');
    await phone.see('Wrong password');
    await phone.type(0, 'garden, 12');
    await press('Open');
    await phone.see('Opens without a password');
    await phone.tap('Replace the original');
    await press('Replace');
    await phone.gone('Ready');
    await openTool('Extract Images');
    await phone.tap('Packing list.pdf');
    await phone.see('There are no images in this PDF');
    expect(find.byType(PageCanvas), findsNothing);
    await phone.wait(1500);
  });
}
