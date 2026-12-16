import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../core/utils/file_helper.dart';

/// Owns the single company logo file under `branding/business_logo.png`.
///
/// The picker can hand back any JPEG or PNG the user has on the device. The
/// bytes are decoded, re-oriented, downscaled and re-encoded as a real PNG in a
/// background isolate (AGENTS.md §2.3), so the report header always receives a
/// small, correctly oriented PNG whatever the source file was.
class BrandingService {
  const BrandingService();

  /// Longest side of the stored logo, in pixels.
  static const int maxLogoDimension = 512;

  /// Processes [bytes] and writes them over the stored logo. Returns its path.
  /// Throws a [FormatException] when the picked file is not a decodable image.
  Future<String> saveLogo(Uint8List bytes) async {
    final path = await FileHelper.brandingLogoPath();
    await Isolate.run(() => _writeLogo(bytes, path));
    return path;
  }

  /// Removes the stored logo. Safe when no logo exists.
  Future<void> deleteLogo() async {
    await FileHelper.deleteFileIfExists(await FileHelper.brandingLogoPath());
  }
}

/// Isolate entry point: image codec plus one file write, nothing else.
void _writeLogo(Uint8List bytes, String path) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('Logo is not a decodable image');
  }

  final oriented = img.bakeOrientation(decoded);
  final resized = _downscale(oriented);

  final file = File(path);
  if (!file.parent.existsSync()) {
    file.parent.createSync(recursive: true);
  }
  file.writeAsBytesSync(img.encodePng(resized));
}

/// Shrinks the longest side to [BrandingService.maxLogoDimension], keeping the
/// aspect ratio. Images already small enough are left untouched.
img.Image _downscale(img.Image image) {
  final longest = image.width > image.height ? image.width : image.height;
  if (longest <= BrandingService.maxLogoDimension) return image;

  return image.width >= image.height
      ? img.copyResize(
          image,
          width: BrandingService.maxLogoDimension,
          interpolation: img.Interpolation.linear,
        )
      : img.copyResize(
          image,
          height: BrandingService.maxLogoDimension,
          interpolation: img.Interpolation.linear,
        );
}
