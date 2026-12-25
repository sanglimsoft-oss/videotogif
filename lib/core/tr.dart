import 'package:flutter/widgets.dart';

/// Picks the Korean or English text for the current locale.
String tr(BuildContext context, String en, String ko) =>
    Localizations.localeOf(context).languageCode == 'ko' ? ko : en;

/// A short file size such as `820 KB` or `3.4 MB`.
String formatBytes(int bytes) => bytes < 1000 * 1000
    ? '${(bytes / 1000).ceil()} KB'
    : '${(bytes / 1000 / 1000).toStringAsFixed(1)} MB';

/// Seconds with one decimal.
String formatSeconds(Duration d) =>
    (d.inMilliseconds / 1000).toStringAsFixed(1);
