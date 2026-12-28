String formatBytes(num bytes, {int fractionDigits = 1}) {
  final value = bytes.toDouble();
  if (value.isNaN || value.isInfinite) return '—';
  if (value.abs() < 1024) return '${value.toStringAsFixed(0)} B';

  const units = ['KB', 'MB', 'GB', 'TB', 'PB'];
  var unitIndex = 0;
  var current = value / 1024;
  while (current.abs() >= 1024 && unitIndex < units.length - 1) {
    current /= 1024;
    unitIndex++;
  }

  return '${current.toStringAsFixed(fractionDigits)} ${units[unitIndex]}';
}

String formatBytesPerSecond(num bytesPerSecond, {int fractionDigits = 1}) =>
    '${formatBytes(bytesPerSecond, fractionDigits: fractionDigits)}/s';

/// `11.8 GB`, `32 GB`, `1256 GB`: one decimal below 100, none when whole.
String formatGigabytes(double gigabytes) => '${formatGbNumber(gigabytes)} GB';

String formatGbNumber(double gigabytes) {
  final text = gigabytes.toStringAsFixed(gigabytes >= 100 ? 0 : 1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}
