import 'dart:math' as math;
import 'dart:typed_data';

import 'package:database/services/pdf/signature_weights.dart';
import 'package:image/image.dart' as img;

/// White RGB with a soft ink mask. Recolouring the mask uses the same
/// source-in blend in the preview and in the final transparent PNG.
class SignatureMatte {
  const SignatureMatte(this.png, this.width, this.height);
  final Uint8List png;
  final int width, height;
}

// Quantise both inputs so millions of source pixels need only a table lookup.
final _opacity = Uint8List.fromList(
  List.generate(256 * 64, (i) {
    const w = signatureWeights;
    final contrast = (i >> 6) / 255;
    final support = (i & 63) / 63;
    var z = w[48];
    for (var j = 0; j < 12; j++) {
      final h = w[j] * contrast + w[j + 12] * support + w[j + 24];
      z += w[j + 36] * (2 / (1 + math.exp(-2 * h)) - 1);
    }
    return (255 / (1 + math.exp(-z))).round();
  }),
);

/// Estimate paper intensity on a grid using a percentile insensitive to ink.
/// Interpolate at pixel centres to follow soft shadows without seams.
Uint8List _contrast(Uint8List pixels, int width, int height) {
  final dark = Uint8List(width * height);
  for (var i = 0; i < dark.length; i++) {
    final k = i * 4;
    // The darkest channel retains saturated red and blue pen strokes.
    final low = math.min(pixels[k], math.min(pixels[k + 1], pixels[k + 2]));
    dark[i] = 255 - ((255 - low) * pixels[k + 3] ~/ 255);
  }
  final side = math.max(20, math.max(width, height) ~/ 36);
  final cols = (width / side).ceil(), rows = (height / side).ceil();
  final paper = Uint8List(cols * rows);
  final hist = Int32List(256);
  for (int r = 0; r < rows; r++) {
    for (int c = 0; c < cols; c++) {
      hist.fillRange(0, 256, 0);
      final top = r * height ~/ rows, bottom = (r + 1) * height ~/ rows;
      final left = c * width ~/ cols, right = (c + 1) * width ~/ cols;
      for (int y = top; y < bottom; y++) {
        for (int x = left; x < right; x++) {
          hist[dark[y * width + x]]++;
        }
      }
      var count = (bottom - top) * (right - left) ~/ 5;
      int n = 255;
      while (n > 0 && count >= hist[n]) {
        count -= hist[n];
        n--;
      }
      paper[r * cols + c] = n;
    }
  }
  // Reject dark tiles fully occupied by a thick pen stroke.
  final smooth = Uint8List.fromList(paper);
  for (int y = 1; y < rows - 1; y++) {
    for (int x = 1; x < cols - 1; x++) {
      final i = y * cols + x;
      smooth[i] = math.max(
        paper[i],
        math.max(
          math.min(paper[i - 1], paper[i + 1]),
          math.min(paper[i - cols], paper[i + cols]),
        ),
      );
    }
  }
  final line = Float64List(cols);
  for (int y = 0; y < height; y++) {
    final fy = ((y + .5) * rows / height - .5).clamp(0.0, rows - 1.0);
    final y0 = fy.floor(), y1 = math.min(rows - 1, y0 + 1);
    for (int x = 0; x < cols; x++) {
      final a = smooth[y0 * cols + x];
      line[x] = a + (smooth[y1 * cols + x] - a) * (fy - y0);
    }
    for (int x = 0; x < width; x++) {
      final fx = ((x + .5) * cols / width - .5).clamp(0.0, cols - 1.0);
      final left = fx.floor(), right = math.min(cols - 1, left + 1);
      final bg = line[left] + (line[right] - line[left]) * (fx - left);
      final i = y * width + x;
      dark[i] = ((bg - dark[i]) * 255 / math.max(80, bg)).round().clamp(0, 255);
    }
  }
  return dark;
}

/// Runs on a worker isolate. No file paths, document metadata or network access.
SignatureMatte? extractSignature(Uint8List pixels, int width, int height) {
  if (width < 3 || height < 3 || pixels.length != 4 * width * height)
    return null;
  final mask = Uint8List(width * height);
  var transparent = 0;
  for (int i = 3; i < pixels.length; i += 4) {
    if (pixels[i] < 12) transparent++;
  }
  if (transparent > mask.length * .5) {
    // An existing cut-out already has a matte. Keep its antialiased edges.
    for (int i = 0; i < mask.length; i++) {
      mask[i] = pixels[4 * i + 3];
    }
  } else {
    final dark = _contrast(pixels, width, height);
    final lookup = _opacity;
    final offsets = [
      -width - 1,
      -width,
      -width + 1,
      -1,
      1,
      width - 1,
      width,
      width + 1,
    ];
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final i = y * width + x;
        if (dark[i] < 8) continue;
        int first = 0, second = 0;
        if (x == 0 || x == width - 1 || y == 0 || y == height - 1) {
          second = dark[i];
        } else {
          for (final delta in offsets) {
            final d = dark[i + delta];
            if (d > first) {
              second = first;
              first = d;
            } else if (d > second) {
              second = d;
            }
          }
        }
        final a = lookup[(dark[i] << 6) | (second >> 2)];
        if (a > 9) mask[i] = a;
      }
    }
  }
  int left = width, top = height, right = -1, bottom = -1, ink = 0;
  // Only confident pixels define the crop. Keep a margin for fine ends.
  for (int i = 0; i < mask.length; i++) {
    if (mask[i] < 90) continue;
    ink++;
    final x = i % width, y = i ~/ width;
    left = math.min(x, left);
    right = math.max(x, right);
    top = math.min(y, top);
    bottom = math.max(y, bottom);
  }
  if (ink < math.max(12, mask.length ~/ 20000) ||
      ink > mask.length * .5 ||
      right - left < 4)
    return null;
  final pad = math.max(3, (right - left) ~/ 48);
  left = math.max(0, left - pad);
  top = math.max(0, top - pad);
  right = math.min(width - 1, right + pad);
  bottom = math.min(height - 1, bottom + pad);
  final w = right - left + 1, h = bottom - top + 1;
  final rgba = Uint8List(w * h * 4)..fillRange(0, w * h * 4, 255);
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      rgba[4 * (y * w + x) + 3] = mask[(y + top) * width + x + left];
    }
  }
  final image = img.Image.fromBytes(
    width: w,
    height: h,
    bytes: rgba.buffer,
    numChannels: 4,
  );
  return SignatureMatte(img.encodePng(image, level: 3), w, h);
}
