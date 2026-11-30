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
