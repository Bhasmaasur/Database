// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'vault.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$VaultError {

 String get message;
/// Create a copy of VaultError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VaultErrorCopyWith<VaultError> get copyWith => _$VaultErrorCopyWithImpl<VaultError>(this as VaultError, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is VaultError&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'VaultError(message: $message)';
}


}

/// @nodoc
abstract mixin class $VaultErrorCopyWith<$Res>  {
  factory $VaultErrorCopyWith(VaultError value, $Res Function(VaultError) _then) = _$VaultErrorCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$VaultErrorCopyWithImpl<$Res>
    implements $VaultErrorCopyWith<$Res> {
  _$VaultErrorCopyWithImpl(this._self, this._then);

  final VaultError _self;
  final $Res Function(VaultError) _then;

/// Create a copy of VaultError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? message = null,}) {
  return _then(_self.copyWith(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [VaultError].
extension VaultErrorPatterns on VaultError {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( VaultError_Other value)?  other,required TResult orElse(),}){
final _that = this;
switch (_that) {
case VaultError_Other() when other != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( VaultError_Other value)  other,}){
final _that = this;
switch (_that) {
case VaultError_Other():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( VaultError_Other value)?  other,}){
final _that = this;
switch (_that) {
case VaultError_Other() when other != null:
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
case VaultError_Other() when other != null:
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
case VaultError_Other():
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
case VaultError_Other() when other != null:
return other(_that.message);case _:
  return null;

}
}

}

/// @nodoc


class VaultError_Other extends VaultError {
  const VaultError_Other({required this.message}): super._();
  

@override final  String message;

/// Create a copy of VaultError
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VaultError_OtherCopyWith<VaultError_Other> get copyWith => _$VaultError_OtherCopyWithImpl<VaultError_Other>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is VaultError_Other&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'VaultError.other(message: $message)';
}


}

/// @nodoc
abstract mixin class $VaultError_OtherCopyWith<$Res> implements $VaultErrorCopyWith<$Res> {
  factory $VaultError_OtherCopyWith(VaultError_Other value, $Res Function(VaultError_Other) _then) = _$VaultError_OtherCopyWithImpl;
@override @useResult
$Res call({
 String message
});




}
/// @nodoc
class _$VaultError_OtherCopyWithImpl<$Res>
    implements $VaultError_OtherCopyWith<$Res> {
  _$VaultError_OtherCopyWithImpl(this._self, this._then);

  final VaultError_Other _self;
  final $Res Function(VaultError_Other) _then;

/// Create a copy of VaultError
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(VaultError_Other(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
