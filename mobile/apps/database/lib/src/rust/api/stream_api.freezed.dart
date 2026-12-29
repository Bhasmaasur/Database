// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'stream_api.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$FileCryptError {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is FileCryptError);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'FileCryptError()';
}


}

/// @nodoc
class $FileCryptErrorCopyWith<$Res>  {
$FileCryptErrorCopyWith(FileCryptError _, $Res Function(FileCryptError) __);
}


/// Adds pattern-matching-related methods to [FileCryptError].
extension FileCryptErrorPatterns on FileCryptError {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( FileCryptError_NoSpace value)?  noSpace,TResult Function( FileCryptError_Damaged value)?  damaged,TResult Function( FileCryptError_Other value)?  other,required TResult orElse(),}){
final _that = this;
switch (_that) {
case FileCryptError_NoSpace() when noSpace != null:
return noSpace(_that);case FileCryptError_Damaged() when damaged != null:
return damaged(_that);case FileCryptError_Other() when other != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( FileCryptError_NoSpace value)  noSpace,required TResult Function( FileCryptError_Damaged value)  damaged,required TResult Function( FileCryptError_Other value)  other,}){
final _that = this;
switch (_that) {
case FileCryptError_NoSpace():
return noSpace(_that);case FileCryptError_Damaged():
return damaged(_that);case FileCryptError_Other():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( FileCryptError_NoSpace value)?  noSpace,TResult? Function( FileCryptError_Damaged value)?  damaged,TResult? Function( FileCryptError_Other value)?  other,}){
final _that = this;
switch (_that) {
case FileCryptError_NoSpace() when noSpace != null:
return noSpace(_that);case FileCryptError_Damaged() when damaged != null:
return damaged(_that);case FileCryptError_Other() when other != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  noSpace,TResult Function()?  damaged,TResult Function( String message)?  other,required TResult orElse(),}) {final _that = this;
switch (_that) {
case FileCryptError_NoSpace() when noSpace != null:
return noSpace();case FileCryptError_Damaged() when damaged != null:
return damaged();case FileCryptError_Other() when other != null:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  noSpace,required TResult Function()  damaged,required TResult Function( String message)  other,}) {final _that = this;
switch (_that) {
case FileCryptError_NoSpace():
return noSpace();case FileCryptError_Damaged():
return damaged();case FileCryptError_Other():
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  noSpace,TResult? Function()?  damaged,TResult? Function( String message)?  other,}) {final _that = this;
switch (_that) {
case FileCryptError_NoSpace() when noSpace != null:
return noSpace();case FileCryptError_Damaged() when damaged != null:
return damaged();case FileCryptError_Other() when other != null:
return other(_that.message);case _:
  return null;

}
}

}

/// @nodoc


class FileCryptError_NoSpace extends FileCryptError {
  const FileCryptError_NoSpace(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is FileCryptError_NoSpace);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'FileCryptError.noSpace()';
}


}




/// @nodoc


class FileCryptError_Damaged extends FileCryptError {
  const FileCryptError_Damaged(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is FileCryptError_Damaged);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'FileCryptError.damaged()';
}


}




/// @nodoc


class FileCryptError_Other extends FileCryptError {
  const FileCryptError_Other({required this.message}): super._();
  

 final  String message;

/// Create a copy of FileCryptError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$FileCryptError_OtherCopyWith<FileCryptError_Other> get copyWith => _$FileCryptError_OtherCopyWithImpl<FileCryptError_Other>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is FileCryptError_Other&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'FileCryptError.other(message: $message)';
}


}

/// @nodoc
abstract mixin class $FileCryptError_OtherCopyWith<$Res> implements $FileCryptErrorCopyWith<$Res> {
  factory $FileCryptError_OtherCopyWith(FileCryptError_Other value, $Res Function(FileCryptError_Other) _then) = _$FileCryptError_OtherCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$FileCryptError_OtherCopyWithImpl<$Res>
    implements $FileCryptError_OtherCopyWith<$Res> {
  _$FileCryptError_OtherCopyWithImpl(this._self, this._then);

  final FileCryptError_Other _self;
  final $Res Function(FileCryptError_Other) _then;

/// Create a copy of FileCryptError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(FileCryptError_Other(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
