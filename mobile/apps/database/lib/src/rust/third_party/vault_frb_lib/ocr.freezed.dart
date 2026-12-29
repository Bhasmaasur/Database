// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'ocr.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$RustOcrError {

 String get message;
/// Create a copy of RustOcrError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RustOcrErrorCopyWith<RustOcrError> get copyWith => _$RustOcrErrorCopyWithImpl<RustOcrError>(this as RustOcrError, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RustOcrError&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'RustOcrError(message: $message)';
}


}

/// @nodoc
abstract mixin class $RustOcrErrorCopyWith<$Res>  {
  factory $RustOcrErrorCopyWith(RustOcrError value, $Res Function(RustOcrError) _then) = _$RustOcrErrorCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$RustOcrErrorCopyWithImpl<$Res>
    implements $RustOcrErrorCopyWith<$Res> {
  _$RustOcrErrorCopyWithImpl(this._self, this._then);

  final RustOcrError _self;
  final $Res Function(RustOcrError) _then;

/// Create a copy of RustOcrError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? message = null,}) {
  return _then(_self.copyWith(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [RustOcrError].
extension RustOcrErrorPatterns on RustOcrError {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( RustOcrError_ImageNotFound value)?  imageNotFound,TResult Function( RustOcrError_InvalidImage value)?  invalidImage,TResult Function( RustOcrError_CorruptModel value)?  corruptModel,TResult Function( RustOcrError_Other value)?  other,required TResult orElse(),}){
final _that = this;
switch (_that) {
case RustOcrError_ImageNotFound() when imageNotFound != null:
return imageNotFound(_that);case RustOcrError_InvalidImage() when invalidImage != null:
return invalidImage(_that);case RustOcrError_CorruptModel() when corruptModel != null:
return corruptModel(_that);case RustOcrError_Other() when other != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( RustOcrError_ImageNotFound value)  imageNotFound,required TResult Function( RustOcrError_InvalidImage value)  invalidImage,required TResult Function( RustOcrError_CorruptModel value)  corruptModel,required TResult Function( RustOcrError_Other value)  other,}){
final _that = this;
switch (_that) {
case RustOcrError_ImageNotFound():
return imageNotFound(_that);case RustOcrError_InvalidImage():
return invalidImage(_that);case RustOcrError_CorruptModel():
return corruptModel(_that);case RustOcrError_Other():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( RustOcrError_ImageNotFound value)?  imageNotFound,TResult? Function( RustOcrError_InvalidImage value)?  invalidImage,TResult? Function( RustOcrError_CorruptModel value)?  corruptModel,TResult? Function( RustOcrError_Other value)?  other,}){
final _that = this;
switch (_that) {
case RustOcrError_ImageNotFound() when imageNotFound != null:
return imageNotFound(_that);case RustOcrError_InvalidImage() when invalidImage != null:
return invalidImage(_that);case RustOcrError_CorruptModel() when corruptModel != null:
return corruptModel(_that);case RustOcrError_Other() when other != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String message)?  imageNotFound,TResult Function( String message)?  invalidImage,TResult Function( String message)?  corruptModel,TResult Function( String message)?  other,required TResult orElse(),}) {final _that = this;
switch (_that) {
case RustOcrError_ImageNotFound() when imageNotFound != null:
return imageNotFound(_that.message);case RustOcrError_InvalidImage() when invalidImage != null:
return invalidImage(_that.message);case RustOcrError_CorruptModel() when corruptModel != null:
return corruptModel(_that.message);case RustOcrError_Other() when other != null:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String message)  imageNotFound,required TResult Function( String message)  invalidImage,required TResult Function( String message)  corruptModel,required TResult Function( String message)  other,}) {final _that = this;
switch (_that) {
case RustOcrError_ImageNotFound():
return imageNotFound(_that.message);case RustOcrError_InvalidImage():
return invalidImage(_that.message);case RustOcrError_CorruptModel():
return corruptModel(_that.message);case RustOcrError_Other():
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String message)?  imageNotFound,TResult? Function( String message)?  invalidImage,TResult? Function( String message)?  corruptModel,TResult? Function( String message)?  other,}) {final _that = this;
switch (_that) {
case RustOcrError_ImageNotFound() when imageNotFound != null:
return imageNotFound(_that.message);case RustOcrError_InvalidImage() when invalidImage != null:
return invalidImage(_that.message);case RustOcrError_CorruptModel() when corruptModel != null:
return corruptModel(_that.message);case RustOcrError_Other() when other != null:
return other(_that.message);case _:
  return null;

}
}

}

/// @nodoc


class RustOcrError_ImageNotFound extends RustOcrError {
  const RustOcrError_ImageNotFound({required this.message}): super._();
  

@override final  String message;

/// Create a copy of RustOcrError
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RustOcrError_ImageNotFoundCopyWith<RustOcrError_ImageNotFound> get copyWith => _$RustOcrError_ImageNotFoundCopyWithImpl<RustOcrError_ImageNotFound>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RustOcrError_ImageNotFound&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'RustOcrError.imageNotFound(message: $message)';
}


}

/// @nodoc
abstract mixin class $RustOcrError_ImageNotFoundCopyWith<$Res> implements $RustOcrErrorCopyWith<$Res> {
  factory $RustOcrError_ImageNotFoundCopyWith(RustOcrError_ImageNotFound value, $Res Function(RustOcrError_ImageNotFound) _then) = _$RustOcrError_ImageNotFoundCopyWithImpl;
@override @useResult
$Res call({
 String message
});




}
/// @nodoc
class _$RustOcrError_ImageNotFoundCopyWithImpl<$Res>
    implements $RustOcrError_ImageNotFoundCopyWith<$Res> {
  _$RustOcrError_ImageNotFoundCopyWithImpl(this._self, this._then);

  final RustOcrError_ImageNotFound _self;
  final $Res Function(RustOcrError_ImageNotFound) _then;

/// Create a copy of RustOcrError
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(RustOcrError_ImageNotFound(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class RustOcrError_InvalidImage extends RustOcrError {
  const RustOcrError_InvalidImage({required this.message}): super._();
  

@override final  String message;

/// Create a copy of RustOcrError
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RustOcrError_InvalidImageCopyWith<RustOcrError_InvalidImage> get copyWith => _$RustOcrError_InvalidImageCopyWithImpl<RustOcrError_InvalidImage>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RustOcrError_InvalidImage&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'RustOcrError.invalidImage(message: $message)';
}


}

/// @nodoc
abstract mixin class $RustOcrError_InvalidImageCopyWith<$Res> implements $RustOcrErrorCopyWith<$Res> {
  factory $RustOcrError_InvalidImageCopyWith(RustOcrError_InvalidImage value, $Res Function(RustOcrError_InvalidImage) _then) = _$RustOcrError_InvalidImageCopyWithImpl;
@override @useResult
$Res call({
 String message
});




}
/// @nodoc
class _$RustOcrError_InvalidImageCopyWithImpl<$Res>
    implements $RustOcrError_InvalidImageCopyWith<$Res> {
  _$RustOcrError_InvalidImageCopyWithImpl(this._self, this._then);

  final RustOcrError_InvalidImage _self;
  final $Res Function(RustOcrError_InvalidImage) _then;

/// Create a copy of RustOcrError
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(RustOcrError_InvalidImage(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class RustOcrError_CorruptModel extends RustOcrError {
  const RustOcrError_CorruptModel({required this.message}): super._();
  

@override final  String message;

/// Create a copy of RustOcrError
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RustOcrError_CorruptModelCopyWith<RustOcrError_CorruptModel> get copyWith => _$RustOcrError_CorruptModelCopyWithImpl<RustOcrError_CorruptModel>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RustOcrError_CorruptModel&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'RustOcrError.corruptModel(message: $message)';
}


}

/// @nodoc
abstract mixin class $RustOcrError_CorruptModelCopyWith<$Res> implements $RustOcrErrorCopyWith<$Res> {
  factory $RustOcrError_CorruptModelCopyWith(RustOcrError_CorruptModel value, $Res Function(RustOcrError_CorruptModel) _then) = _$RustOcrError_CorruptModelCopyWithImpl;
@override @useResult
$Res call({
 String message
});




}
/// @nodoc
class _$RustOcrError_CorruptModelCopyWithImpl<$Res>
    implements $RustOcrError_CorruptModelCopyWith<$Res> {
  _$RustOcrError_CorruptModelCopyWithImpl(this._self, this._then);

  final RustOcrError_CorruptModel _self;
  final $Res Function(RustOcrError_CorruptModel) _then;

/// Create a copy of RustOcrError
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(RustOcrError_CorruptModel(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class RustOcrError_Other extends RustOcrError {
  const RustOcrError_Other({required this.message}): super._();
  

@override final  String message;

/// Create a copy of RustOcrError
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RustOcrError_OtherCopyWith<RustOcrError_Other> get copyWith => _$RustOcrError_OtherCopyWithImpl<RustOcrError_Other>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RustOcrError_Other&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'RustOcrError.other(message: $message)';
}


}

/// @nodoc
abstract mixin class $RustOcrError_OtherCopyWith<$Res> implements $RustOcrErrorCopyWith<$Res> {
  factory $RustOcrError_OtherCopyWith(RustOcrError_Other value, $Res Function(RustOcrError_Other) _then) = _$RustOcrError_OtherCopyWithImpl;
@override @useResult
$Res call({
 String message
});




}
/// @nodoc
class _$RustOcrError_OtherCopyWithImpl<$Res>
    implements $RustOcrError_OtherCopyWith<$Res> {
  _$RustOcrError_OtherCopyWithImpl(this._self, this._then);

  final RustOcrError_Other _self;
  final $Res Function(RustOcrError_Other) _then;

/// Create a copy of RustOcrError
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(RustOcrError_Other(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
