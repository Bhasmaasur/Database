// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'legacy.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$LegacyError {

 String get message;
/// Create a copy of LegacyError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LegacyErrorCopyWith<LegacyError> get copyWith => _$LegacyErrorCopyWithImpl<LegacyError>(this as LegacyError, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LegacyError&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'LegacyError(message: $message)';
}


}

/// @nodoc
abstract mixin class $LegacyErrorCopyWith<$Res>  {
  factory $LegacyErrorCopyWith(LegacyError value, $Res Function(LegacyError) _then) = _$LegacyErrorCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$LegacyErrorCopyWithImpl<$Res>
    implements $LegacyErrorCopyWith<$Res> {
  _$LegacyErrorCopyWithImpl(this._self, this._then);

  final LegacyError _self;
  final $Res Function(LegacyError) _then;

/// Create a copy of LegacyError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? message = null,}) {
  return _then(_self.copyWith(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [LegacyError].
extension LegacyErrorPatterns on LegacyError {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( LegacyError_ContactUnavailable value)?  contactUnavailable,TResult Function( LegacyError_ActiveRecoverySession value)?  activeRecoverySession,TResult Function( LegacyError_Other value)?  other,required TResult orElse(),}){
final _that = this;
switch (_that) {
case LegacyError_ContactUnavailable() when contactUnavailable != null:
return contactUnavailable(_that);case LegacyError_ActiveRecoverySession() when activeRecoverySession != null:
return activeRecoverySession(_that);case LegacyError_Other() when other != null:
return other(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( LegacyError_ContactUnavailable value)  contactUnavailable,required TResult Function( LegacyError_ActiveRecoverySession value)  activeRecoverySession,required TResult Function( LegacyError_Other value)  other,}){
final _that = this;
switch (_that) {
case LegacyError_ContactUnavailable():
return contactUnavailable(_that);case LegacyError_ActiveRecoverySession():
return activeRecoverySession(_that);case LegacyError_Other():
return other(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( LegacyError_ContactUnavailable value)?  contactUnavailable,TResult? Function( LegacyError_ActiveRecoverySession value)?  activeRecoverySession,TResult? Function( LegacyError_Other value)?  other,}){
final _that = this;
switch (_that) {
case LegacyError_ContactUnavailable() when contactUnavailable != null:
return contactUnavailable(_that);case LegacyError_ActiveRecoverySession() when activeRecoverySession != null:
return activeRecoverySession(_that);case LegacyError_Other() when other != null:
return other(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String message)?  contactUnavailable,TResult Function( String message)?  activeRecoverySession,TResult Function( String message)?  other,required TResult orElse(),}) {final _that = this;
switch (_that) {
case LegacyError_ContactUnavailable() when contactUnavailable != null:
return contactUnavailable(_that.message);case LegacyError_ActiveRecoverySession() when activeRecoverySession != null:
return activeRecoverySession(_that.message);case LegacyError_Other() when other != null:
return other(_that.message);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String message)  contactUnavailable,required TResult Function( String message)  activeRecoverySession,required TResult Function( String message)  other,}) {final _that = this;
switch (_that) {
case LegacyError_ContactUnavailable():
return contactUnavailable(_that.message);case LegacyError_ActiveRecoverySession():
return activeRecoverySession(_that.message);case LegacyError_Other():
return other(_that.message);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String message)?  contactUnavailable,TResult? Function( String message)?  activeRecoverySession,TResult? Function( String message)?  other,}) {final _that = this;
switch (_that) {
case LegacyError_ContactUnavailable() when contactUnavailable != null:
return contactUnavailable(_that.message);case LegacyError_ActiveRecoverySession() when activeRecoverySession != null:
return activeRecoverySession(_that.message);case LegacyError_Other() when other != null:
return other(_that.message);case _:
  return null;

}
}

}

/// @nodoc


class LegacyError_ContactUnavailable extends LegacyError {
  const LegacyError_ContactUnavailable({required this.message}): super._();
  

@override final  String message;

/// Create a copy of LegacyError
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LegacyError_ContactUnavailableCopyWith<LegacyError_ContactUnavailable> get copyWith => _$LegacyError_ContactUnavailableCopyWithImpl<LegacyError_ContactUnavailable>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LegacyError_ContactUnavailable&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'LegacyError.contactUnavailable(message: $message)';
}


}

/// @nodoc
abstract mixin class $LegacyError_ContactUnavailableCopyWith<$Res> implements $LegacyErrorCopyWith<$Res> {
  factory $LegacyError_ContactUnavailableCopyWith(LegacyError_ContactUnavailable value, $Res Function(LegacyError_ContactUnavailable) _then) = _$LegacyError_ContactUnavailableCopyWithImpl;
@override @useResult
$Res call({
 String message
});




}
/// @nodoc
class _$LegacyError_ContactUnavailableCopyWithImpl<$Res>
    implements $LegacyError_ContactUnavailableCopyWith<$Res> {
  _$LegacyError_ContactUnavailableCopyWithImpl(this._self, this._then);

  final LegacyError_ContactUnavailable _self;
  final $Res Function(LegacyError_ContactUnavailable) _then;

/// Create a copy of LegacyError
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(LegacyError_ContactUnavailable(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class LegacyError_ActiveRecoverySession extends LegacyError {
  const LegacyError_ActiveRecoverySession({required this.message}): super._();
  

@override final  String message;

/// Create a copy of LegacyError
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LegacyError_ActiveRecoverySessionCopyWith<LegacyError_ActiveRecoverySession> get copyWith => _$LegacyError_ActiveRecoverySessionCopyWithImpl<LegacyError_ActiveRecoverySession>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LegacyError_ActiveRecoverySession&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'LegacyError.activeRecoverySession(message: $message)';
}


}

/// @nodoc
abstract mixin class $LegacyError_ActiveRecoverySessionCopyWith<$Res> implements $LegacyErrorCopyWith<$Res> {
  factory $LegacyError_ActiveRecoverySessionCopyWith(LegacyError_ActiveRecoverySession value, $Res Function(LegacyError_ActiveRecoverySession) _then) = _$LegacyError_ActiveRecoverySessionCopyWithImpl;
@override @useResult
$Res call({
 String message
});




}
/// @nodoc
class _$LegacyError_ActiveRecoverySessionCopyWithImpl<$Res>
    implements $LegacyError_ActiveRecoverySessionCopyWith<$Res> {
  _$LegacyError_ActiveRecoverySessionCopyWithImpl(this._self, this._then);

  final LegacyError_ActiveRecoverySession _self;
  final $Res Function(LegacyError_ActiveRecoverySession) _then;

/// Create a copy of LegacyError
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(LegacyError_ActiveRecoverySession(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class LegacyError_Other extends LegacyError {
  const LegacyError_Other({required this.message}): super._();
  

@override final  String message;

/// Create a copy of LegacyError
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LegacyError_OtherCopyWith<LegacyError_Other> get copyWith => _$LegacyError_OtherCopyWithImpl<LegacyError_Other>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LegacyError_Other&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'LegacyError.other(message: $message)';
}


}

/// @nodoc
abstract mixin class $LegacyError_OtherCopyWith<$Res> implements $LegacyErrorCopyWith<$Res> {
  factory $LegacyError_OtherCopyWith(LegacyError_Other value, $Res Function(LegacyError_Other) _then) = _$LegacyError_OtherCopyWithImpl;
@override @useResult
$Res call({
 String message
});




}
/// @nodoc
class _$LegacyError_OtherCopyWithImpl<$Res>
    implements $LegacyError_OtherCopyWith<$Res> {
  _$LegacyError_OtherCopyWithImpl(this._self, this._then);

  final LegacyError_Other _self;
  final $Res Function(LegacyError_Other) _then;

/// Create a copy of LegacyError
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(LegacyError_Other(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
