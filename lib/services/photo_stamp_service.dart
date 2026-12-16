import 'dart:isolate';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../core/constants/app_limits.dart';
import '../core/utils/date_formatter.dart';
import '../core/utils/file_helper.dart';
import '../core/utils/stamp_text.dart';
import '../data/models/photo_model.dart';

/// Everything the stamping isolate needs. Only plain values cross the isolate
/// boundary, so nothing here may hold a plugin, a database or a widget.
class StampRequest {
  const StampRequest({
    required this.photoId,
    required this.projectId,
    required this.projectName,
    required this.stage,
    required this.jobAddress,
    required this.capturedAtUtc,
    required this.timezoneOffsetMinutes,
    required this.imageBytes,
    required this.originalPath,
    required this.stampedPath,
    required this.thumbPath,
    this.address,
    this.addressSource = AddressSource.projectFallback,
    this.locationStatus = LocationStatus.unavailable,
    this.latitude,
    this.longitude,
    this.accuracyM,
  });

  final String photoId;
  final String projectId;
  final String projectName;
  final PhotoStage stage;

  /// The job's manually entered address; used when [address] is null.
  final String jobAddress;
  final int capturedAtUtc;
  final int timezoneOffsetMinutes;
  final Uint8List imageBytes;
  final String originalPath;
  final String stampedPath;
  final String thumbPath;
  final String? address;
  final AddressSource addressSource;
  final LocationStatus locationStatus;
  final double? latitude;
  final double? longitude;
  final double? accuracyM;
}

/// Paths and dimensions of the three files the isolate wrote.
class StampedPhoto {
  const StampedPhoto({
    required this.originalPath,
    required this.stampedPath,
    required this.thumbPath,
    required this.width,
    required this.height,
  });

  final String originalPath;
  final String stampedPath;
  final String thumbPath;
  final int width;
  final int height;
}

/// Turns a camera capture into the three files the workspace and the PDF use.
///
/// All pixel work runs in [Isolate.run] so a 1600px decode never stalls the
/// capture screen (AGENTS.md §2.3).
class PhotoStampService {
  const PhotoStampService();

  /// Banner proportion of the photo height (PLAN.md §5A).
  static const double bannerFraction = 0.11;

  /// Quality of the copy kept as the unmodified original.
  static const int originalQuality = 92;

  /// Quality of the stamped copy that goes into reports.
  static const int stampedQuality = 82;

  static const int thumbWidth = 300;

  /// Processes [imageBytes] and writes them under the job folder for
  /// [StampRequest.photoId]. Throws only if the capture is not a decodable
  /// image; the caller decides how to report that.
  Future<StampedPhoto> process(StampRequest request) async {
    final dimensions = await Isolate.run(() => _stamp(request));

    return StampedPhoto(
      originalPath: request.originalPath,
      stampedPath: request.stampedPath,
      thumbPath: request.thumbPath,
      width: dimensions.$1,
      height: dimensions.$2,
    );
  }

  /// Builds the request for a capture; resolves the on-disk paths so the
  /// isolate only has to write.
  static Future<StampRequest> prepare({
    required String photoId,
    required String projectId,
    required String projectName,
    required PhotoStage stage,
    required String jobAddress,
    required Uint8List imageBytes,
    required DateTime capturedAtUtc,
    required int timezoneOffsetMinutes,
    String? address,
    AddressSource addressSource = AddressSource.projectFallback,
    LocationStatus locationStatus = LocationStatus.unavailable,
    double? latitude,
    double? longitude,
    double? accuracyM,
  }) async {
    final originals = await FileHelper.projectFolder(
      projectId,
      ProjectFolder.originals,
    );
    final stamped = await FileHelper.projectFolder(
      projectId,
      ProjectFolder.stamped,
    );
    final thumbs = await FileHelper.projectFolder(
      projectId,
      ProjectFolder.thumbs,
    );

    return StampRequest(
      photoId: photoId,
      projectId: projectId,
      projectName: projectName,
      stage: stage,
      jobAddress: jobAddress,
      capturedAtUtc: capturedAtUtc.millisecondsSinceEpoch,
      timezoneOffsetMinutes: timezoneOffsetMinutes,
      imageBytes: imageBytes,
      originalPath: p.join(originals.path, '${photoId}_orig.jpg'),
      stampedPath: p.join(stamped.path, '${photoId}_stamped.jpg'),
      thumbPath: p.join(thumbs.path, '${photoId}_thumb.jpg'),
      address: address,
      addressSource: addressSource,
      locationStatus: locationStatus,
      latitude: latitude,
      longitude: longitude,
      accuracyM: accuracyM,
    );
  }
}

/// Isolate entry point. Runs without Flutter bindings: image codec plus file
/// writes only.
(int, int) _stamp(StampRequest request) {
  final decoded = img.decodeImage(request.imageBytes);
  if (decoded == null) {
    throw const FormatException('Capture is not a decodable image');
  }

  final image = img.bakeOrientation(decoded);

  // The original keeps the capture as the camera meant it to be seen, before
  // any banner is drawn over it.
  _write(
    request.originalPath,
    img.encodeJpg(image, quality: PhotoStampService.originalQuality),
  );

  _drawBanner(image, request);

  _write(
    request.stampedPath,
    img.encodeJpg(image, quality: PhotoStampService.stampedQuality),
  );

  final thumb = img.copyResize(
    image,
    width: PhotoStampService.thumbWidth,
    interpolation: img.Interpolation.linear,
  );
  _write(
    request.thumbPath,
    img.encodeJpg(thumb, quality: PhotoStampService.stampedQuality),
  );

  return (image.width, image.height);
}

/// Writes [bytes] to [path], creating the job's folders on demand.
void _write(String path, List<int> bytes) {
  final file = File(path);
  final parent = file.parent;
  if (!parent.existsSync()) parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes);
}

void _drawBanner(img.Image image, StampRequest request) {
  final bannerHeight = (image.height * PhotoStampService.bannerFraction)
      .round();
  final bannerTop = image.height - bannerHeight;
  if (bannerHeight <= 0) return;

  img.fillRect(
    image,
    x1: 0,
    y1: bannerTop,
    x2: image.width - 1,
    y2: image.height - 1,
    color: img.ColorRgba8(15, 23, 42, 215),
  );

  final font = image.width >= 1200 ? img.arial24 : img.arial14;
  final padding = (image.width * 0.02).round().clamp(8, 28);
  final maxWidth = image.width - padding * 2;

  final lines = stampLines(request)
      .map((line) => StampText.fit(line, font, maxWidth))
      .where((line) => line.isNotEmpty)
      .toList(growable: false);
  if (lines.isEmpty) return;

  final lineHeight = StampText.lineHeight(font);
  final lineGap = (lineHeight * 0.4).round();
  final blockHeight = lineHeight * lines.length + lineGap * (lines.length - 1);

  var y = bannerTop + ((bannerHeight - blockHeight) ~/ 2);
  for (final line in lines) {
    img.drawString(
      image,
      line,
      font: font,
      x: padding,
      y: y,
      color: img.ColorRgba8(248, 250, 252, 255),
    );
    y += lineHeight + lineGap;
  }
}

/// The three metadata lines burned into every photo, already reduced to
/// printable ASCII.
///
/// Exposed for tests: the formatting is a product contract (PLAN.md §5A) and
/// independent of the pixel work below it.
List<String> stampLines(StampRequest request) {
  final capturedAt = DateTime.fromMillisecondsSinceEpoch(
    request.capturedAtUtc,
    isUtc: true,
  );
  final timestamp = DateFormatter.stampLine(
    capturedAt,
    request.timezoneOffsetMinutes,
  );

  final jobName = StampText.sanitize(request.projectName);
  final job = jobName.isEmpty ? 'Untitled job' : jobName;

  final address = StampText.sanitize(request.address ?? request.jobAddress);
  final addressLabel = request.addressSource == AddressSource.geocoder
      ? 'Geocoded'
      : 'Project Address';
  final addressLine = address.isEmpty
      ? 'Address: Not recorded'
      : 'Address: $address ($addressLabel)';

  return [
    '${StampText.sanitize(timestamp)} | Job: $job',
    addressLine,
    _locationLine(request),
  ];
}

/// `GPS: 34.0522 N, 118.2437 W (+/- 8m)` or the reason it is missing.
///
/// "GPS" here is the device-reported position, never a survey measurement.
String _locationLine(StampRequest request) {
  final latitude = request.latitude;
  final longitude = request.longitude;

  if (!request.locationStatus.hasCoordinates ||
      latitude == null ||
      longitude == null) {
    return request.locationStatus == LocationStatus.denied
        ? 'GPS: Unavailable - Permission Denied'
        : 'GPS: Unavailable - Indoor/Offline';
  }

  final lat =
      '${latitude.abs().toStringAsFixed(AppLimits.coordinateDecimals)} '
      '${latitude < 0 ? 'S' : 'N'}';
  final lng =
      '${longitude.abs().toStringAsFixed(AppLimits.coordinateDecimals)} '
      '${longitude < 0 ? 'W' : 'E'}';

  final accuracy = request.accuracyM;
  final tolerance = accuracy == null ? '' : ' (+/- ${accuracy.round()}m)';

  return 'GPS: $lat, $lng$tolerance';
}
