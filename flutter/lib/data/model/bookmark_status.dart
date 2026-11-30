import '../../core/utils/json.dart';

class BookmarkStatus {
  const BookmarkStatus({this.bookmarked = false});

  final bool bookmarked;

  factory BookmarkStatus.fromJson(Map<String, dynamic> json) {
    return BookmarkStatus(bookmarked: asBool(json['bookmarked']));
  }
}
