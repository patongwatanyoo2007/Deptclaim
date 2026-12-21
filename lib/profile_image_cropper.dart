import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'app_locale.dart';

Future<XFile?> pickCroppedProfileImage(
  BuildContext context, {
  required ImagePicker picker,
}) async {
  final image = await picker.pickImage(
    source: ImageSource.gallery,
    maxWidth: 512,
    maxHeight: 512,
    imageQuality: 85,
  );
  if (image == null) return null;

  final imageBytes = await image.readAsBytes();
  if (!context.mounted) return null;
  final croppedBytes = await showDialog<Uint8List>(
    context: context,
    builder: (_) => ProfileImageCropDialog(imageBytes: imageBytes),
  );
  if (croppedBytes == null) return null;

  return XFile.fromData(
    croppedBytes,
    name: 'profile.png',
    mimeType: 'image/png',
  );
}

class ProfileImageCropDialog extends StatefulWidget {
  const ProfileImageCropDialog({super.key, required this.imageBytes});

  final Uint8List imageBytes;

  @override
  State<ProfileImageCropDialog> createState() => _ProfileImageCropDialogState();
}

class _ProfileImageCropDialogState extends State<ProfileImageCropDialog> {
  final _cropController = CropController();
  bool _isReady = false;
  bool _isCropping = false;
  String? _error;

  void _cropImage() {
    setState(() {
      _isCropping = true;
      _error = null;
    });
    _cropController.cropCircle();
  }

  void _onCropped(CropResult result) {
    if (!mounted) return;
    if (result is CropSuccess) {
      Navigator.of(context).pop(result.croppedImage);
    } else if (result is CropFailure) {
      setState(() {
        _isCropping = false;
        _error = result.cause.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final availableWidth = MediaQuery.sizeOf(context).width - 96;
    final cropSize = availableWidth.clamp(200.0, 320.0).toDouble();

    return AlertDialog(
      title: Text(appText(context, 'ครอปรูปโปรไฟล์', 'Crop profile photo')),
      content: SizedBox(
        width: cropSize,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              appText(
                context,
                'ลากวงกลมเพื่อจัดตำแหน่ง และลากจุดมุมเพื่อปรับขนาด',
                'Drag the circle to position it and drag a corner to resize.',
              ),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            SizedBox.square(
              dimension: cropSize,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Crop(
                  image: widget.imageBytes,
                  controller: _cropController,
                  withCircleUi: true,
                  aspectRatio: 1,
                  initialRectBuilder: InitialRectBuilder.withSizeAndRatio(
                    size: 0.72,
                    aspectRatio: 1,
                  ),
                  baseColor: theme.colorScheme.surface,
                  maskColor: Colors.black54,
                  cornerDotBuilder: (size, edgeAlignment) =>
                      DotControl(color: theme.colorScheme.primary, padding: 5),
                  onStatusChanged: (status) {
                    if (!mounted) return;
                    setState(() {
                      _isReady = status == CropStatus.ready;
                      _isCropping = status == CropStatus.cropping;
                    });
                  },
                  onCropped: _onCropped,
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                appText(
                  context,
                  'ครอปรูปไม่สำเร็จ: $_error',
                  'Could not crop image: $_error',
                ),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isCropping ? null : () => Navigator.of(context).pop(),
          child: Text(appText(context, 'ยกเลิก', 'Cancel')),
        ),
        FilledButton(
          onPressed: !_isReady || _isCropping ? null : _cropImage,
          child: Text(
            _isCropping
                ? appText(context, 'กำลังครอป...', 'Cropping...')
                : appText(context, 'ตกลง', 'Confirm'),
          ),
        ),
      ],
    );
  }
}
