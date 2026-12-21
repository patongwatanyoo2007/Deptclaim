import 'package:dept_claim/profile_image_cropper.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cancels cropping without returning an image', (tester) async {
    final imageBytes = await _loadProfileImage();
    Uint8List? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showDialog<Uint8List>(
                  context: context,
                  builder: (_) =>
                      ProfileImageCropDialog(imageBytes: imageBytes),
                );
              },
              child: const Text('Open cropper'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open cropper'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(result, isNull);
  });

  testWidgets('confirms a circular crop as a PNG image', (tester) async {
    final imageBytes = await _loadProfileImage();
    Uint8List? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showDialog<Uint8List>(
                  context: context,
                  builder: (_) =>
                      ProfileImageCropDialog(imageBytes: imageBytes),
                );
              },
              child: const Text('Open cropper'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open cropper'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 2)),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirm'))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.text('Confirm'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 2)),
    );
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.take(8).toList(), [137, 80, 78, 71, 13, 10, 26, 10]);
  });
}

Future<Uint8List> _loadProfileImage() async {
  final data = await rootBundle.load('assets/icon/Designer.png');
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}
