// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'contacts.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ContactsError {

 String get message;
/// Create a copy of ContactsError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ContactsErrorCopyWith<ContactsError> get copyWith => _$ContactsErrorCopyWithImpl<ContactsError>(this as ContactsError, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ContactsError&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'ContactsError(message: $message)';
}


}

/// @nodoc
abstract mixin class $ContactsErrorCopyWith<$Res>  {
  factory $ContactsErrorCopyWith(ContactsError value, $Res Function(ContactsError) _then) = _$ContactsErrorCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$ContactsErrorCopyWithImpl<$Res>
    implements $ContactsErrorCopyWith<$Res> {
  _$ContactsErrorCopyWithImpl(this._self, this._then);

  final ContactsError _self;
  final $Res Function(ContactsError) _then;

/// Create a copy of ContactsError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? message = null,}) {
  return _then(_self.copyWith(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [ContactsError].
extension ContactsErrorPatterns on ContactsError {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ContactsError_Other value)?  other,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ContactsError_Other() when other != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ContactsError_Other value)  other,}){
final _that = this;
switch (_that) {
case ContactsError_Other():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ContactsError_Other value)?  other,}){
final _that = this;
switch (_that) {
case ContactsError_Other() when other != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String message)?  other,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ContactsError_Other() when other != null:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String message)  other,}) {final _that = this;
switch (_that) {
case ContactsError_Other():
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String message)?  other,}) {final _that = this;
switch (_that) {
case ContactsError_Other() when other != null:
return other(_that.message);case _:
  return null;

}
}

}

/// @nodoc


class ContactsError_Other extends ContactsError {
  const ContactsError_Other({required this.message}): super._();
  

@override final  String message;

/// Create a copy of ContactsError
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ContactsError_OtherCopyWith<ContactsError_Other> get copyWith => _$ContactsError_OtherCopyWithImpl<ContactsError_Other>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ContactsError_Other&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'ContactsError.other(message: $message)';
}


}

/// @nodoc
abstract mixin class $ContactsError_OtherCopyWith<$Res> implements $ContactsErrorCopyWith<$Res> {
  factory $ContactsError_OtherCopyWith(ContactsError_Other value, $Res Function(ContactsError_Other) _then) = _$ContactsError_OtherCopyWithImpl;
@override @useResult
$Res call({
 String message
});




}
/// @nodoc
class _$ContactsError_OtherCopyWithImpl<$Res>
    implements $ContactsError_OtherCopyWith<$Res> {
  _$ContactsError_OtherCopyWithImpl(this._self, this._then);

  final ContactsError_Other _self;
  final $Res Function(ContactsError_Other) _then;

/// Create a copy of ContactsError
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(ContactsError_Other(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
