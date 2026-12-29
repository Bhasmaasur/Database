// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'collections.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$CollectionsError {

 String get message;
/// Create a copy of CollectionsError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CollectionsErrorCopyWith<CollectionsError> get copyWith => _$CollectionsErrorCopyWithImpl<CollectionsError>(this as CollectionsError, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CollectionsError&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'CollectionsError(message: $message)';
}


}

/// @nodoc
abstract mixin class $CollectionsErrorCopyWith<$Res>  {
  factory $CollectionsErrorCopyWith(CollectionsError value, $Res Function(CollectionsError) _then) = _$CollectionsErrorCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$CollectionsErrorCopyWithImpl<$Res>
    implements $CollectionsErrorCopyWith<$Res> {
  _$CollectionsErrorCopyWithImpl(this._self, this._then);

  final CollectionsError _self;
  final $Res Function(CollectionsError) _then;

/// Create a copy of CollectionsError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? message = null,}) {
  return _then(_self.copyWith(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [CollectionsError].
extension CollectionsErrorPatterns on CollectionsError {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( CollectionsError_KeyNotShareable value)?  keyNotShareable,TResult Function( CollectionsError_Other value)?  other,required TResult orElse(),}){
final _that = this;
switch (_that) {
case CollectionsError_KeyNotShareable() when keyNotShareable != null:
return keyNotShareable(_that);case CollectionsError_Other() when other != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( CollectionsError_KeyNotShareable value)  keyNotShareable,required TResult Function( CollectionsError_Other value)  other,}){
final _that = this;
switch (_that) {
case CollectionsError_KeyNotShareable():
return keyNotShareable(_that);case CollectionsError_Other():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( CollectionsError_KeyNotShareable value)?  keyNotShareable,TResult? Function( CollectionsError_Other value)?  other,}){
final _that = this;
switch (_that) {
case CollectionsError_KeyNotShareable() when keyNotShareable != null:
return keyNotShareable(_that);case CollectionsError_Other() when other != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String message)?  keyNotShareable,TResult Function( String message)?  other,required TResult orElse(),}) {final _that = this;
switch (_that) {
case CollectionsError_KeyNotShareable() when keyNotShareable != null:
return keyNotShareable(_that.message);case CollectionsError_Other() when other != null:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String message)  keyNotShareable,required TResult Function( String message)  other,}) {final _that = this;
switch (_that) {
case CollectionsError_KeyNotShareable():
return keyNotShareable(_that.message);case CollectionsError_Other():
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String message)?  keyNotShareable,TResult? Function( String message)?  other,}) {final _that = this;
switch (_that) {
case CollectionsError_KeyNotShareable() when keyNotShareable != null:
return keyNotShareable(_that.message);case CollectionsError_Other() when other != null:
return other(_that.message);case _:
  return null;

}
}

}

/// @nodoc


class CollectionsError_KeyNotShareable extends CollectionsError {
  const CollectionsError_KeyNotShareable({required this.message}): super._();
  

@override final  String message;

/// Create a copy of CollectionsError
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CollectionsError_KeyNotShareableCopyWith<CollectionsError_KeyNotShareable> get copyWith => _$CollectionsError_KeyNotShareableCopyWithImpl<CollectionsError_KeyNotShareable>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CollectionsError_KeyNotShareable&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'CollectionsError.keyNotShareable(message: $message)';
}


}

/// @nodoc
abstract mixin class $CollectionsError_KeyNotShareableCopyWith<$Res> implements $CollectionsErrorCopyWith<$Res> {
  factory $CollectionsError_KeyNotShareableCopyWith(CollectionsError_KeyNotShareable value, $Res Function(CollectionsError_KeyNotShareable) _then) = _$CollectionsError_KeyNotShareableCopyWithImpl;
@override @useResult
$Res call({
 String message
});




}
/// @nodoc
class _$CollectionsError_KeyNotShareableCopyWithImpl<$Res>
    implements $CollectionsError_KeyNotShareableCopyWith<$Res> {
  _$CollectionsError_KeyNotShareableCopyWithImpl(this._self, this._then);

  final CollectionsError_KeyNotShareable _self;
  final $Res Function(CollectionsError_KeyNotShareable) _then;

/// Create a copy of CollectionsError
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(CollectionsError_KeyNotShareable(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class CollectionsError_Other extends CollectionsError {
  const CollectionsError_Other({required this.message}): super._();
  

@override final  String message;

/// Create a copy of CollectionsError
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CollectionsError_OtherCopyWith<CollectionsError_Other> get copyWith => _$CollectionsError_OtherCopyWithImpl<CollectionsError_Other>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CollectionsError_Other&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'CollectionsError.other(message: $message)';
}


}

/// @nodoc
abstract mixin class $CollectionsError_OtherCopyWith<$Res> implements $CollectionsErrorCopyWith<$Res> {
  factory $CollectionsError_OtherCopyWith(CollectionsError_Other value, $Res Function(CollectionsError_Other) _then) = _$CollectionsError_OtherCopyWithImpl;
@override @useResult
$Res call({
 String message
});




}
/// @nodoc
class _$CollectionsError_OtherCopyWithImpl<$Res>
    implements $CollectionsError_OtherCopyWith<$Res> {
  _$CollectionsError_OtherCopyWithImpl(this._self, this._then);

  final CollectionsError_Other _self;
  final $Res Function(CollectionsError_Other) _then;

/// Create a copy of CollectionsError
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(CollectionsError_Other(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
