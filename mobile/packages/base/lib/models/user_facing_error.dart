/// An error whose [message] is written for the person who uses the app.
abstract interface class UserFacingError implements Exception {
  String get message;
}
