import 'package:intl/intl.dart';

final DateFormat _dateFormat = DateFormat('yyyy-MM-dd');

String formatDate(DateTime? date) => date == null ? '' : _dateFormat.format(date);

String formatCount(int value) {
  if (value >= 10000) {
    final wan = value / 10000;
    return '${wan.toStringAsFixed(wan >= 10 ? 0 : 1)}w';
  }
  return value.toString();
}

final DateFormat _dateTimeFormat = DateFormat('yyyy-MM-dd HH:mm');

String formatDateTime(DateTime? date) =>
    date == null ? '' : _dateTimeFormat.format(date);

final DateFormat _timeFormat = DateFormat('HH:mm');

String formatTime(DateTime? date) =>
    date == null ? '' : _timeFormat.format(date);

String formatDuration(Duration duration) {
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}
