import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;

import '../core/utils/file_helper.dart';

/// Owns the single company logo file under `branding/business_logo.png`.
///
/// The picker can hand back any JPEG or PNG the user has on the device. The
/// bytes are decoded, re-oriented, downscaled and re-encoded as a real PNG in a
/// background isolate (AGENTS.md §2.3), so the report header always receives a
/// small, correctly oriented PNG whatever the source file was.
///
/// The stored path never changes, so the decoded bitmap must never outlive the
/// bytes it came from: every write and delete drops the `FileImage` entry.
class BrandingService {
  const BrandingService({this.logoPathResolver});

  /// Resolves the stored logo path. Injected by tests; production uses
  /// `branding/business_logo.png` under the app documents directory.
  final Future<String> Function()? logoPathResolver;

  /// Longest side of the stored logo, in pixels.
  static const int maxLogoDimension = 512;

  Future<String> _resolvePath() =>
      logoPathResolver?.call() ?? FileHelper.brandingLogoPath();

  /// Cache-busting key for a logo file: the path plus its stamp on disk.
  ///
  /// Flutter keys decoded images by path, so an overwritten logo at the same
  /// path would keep displaying the old bitmap. Including the stamp forces a
  /// fresh decode whenever the bytes change.
  static String imageKey(String path) {
    try {
      final stat = File(path).statSync();
      if (stat.type == FileSystemEntityType.notFound) return path;
      return '$path:${stat.modified.millisecondsSinceEpoch}:${stat.size}';
    } on FileSystemException {
      return path;
    }
  }

  /// Processes [bytes], writes them over the stored logo in a background
  /// isolate, then evicts the cached bitmap. Returns the stored path.
  /// Throws a [FormatException] when [bytes] is not a decodable image.
  Future<String> saveLogo(Uint8List bytes) async {
    final path = await _resolvePath();
    await Isolate.run(() => _writeLogo(bytes, path));
    await FileImage(File(path)).evict();
    return path;
  }

  /// Removes the logo from disk: the [storedPath] from the saved profile (which
  /// may predate the current naming scheme) and the canonical path. Evicts both
  /// cache entries, so a later preview cannot resolve the deleted file from
  /// memory. Safe when neither file exists.
  Future<void> deleteLogo([String? storedPath]) async {
    final paths = {
      if (storedPath != null && storedPath.isNotEmpty) storedPath,
      await _resolvePath(),
    };

    for (final path in paths) {
      await FileImage(File(path)).evict();
      await FileHelper.deleteFileIfExists(path);
    }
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
