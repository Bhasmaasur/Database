// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'telegram_api.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$TelegramError {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramError()';
}


}

/// @nodoc
class $TelegramErrorCopyWith<$Res>  {
$TelegramErrorCopyWith(TelegramError _, $Res Function(TelegramError) __);
}


/// Adds pattern-matching-related methods to [TelegramError].
extension TelegramErrorPatterns on TelegramError {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( TelegramError_ApiCredentialsInvalid value)?  apiCredentialsInvalid,TResult Function( TelegramError_PhoneNumberInvalid value)?  phoneNumberInvalid,TResult Function( TelegramError_PhoneNumberBanned value)?  phoneNumberBanned,TResult Function( TelegramError_NotRegistered value)?  notRegistered,TResult Function( TelegramError_CodeInvalid value)?  codeInvalid,TResult Function( TelegramError_CodeExpired value)?  codeExpired,TResult Function( TelegramError_PasswordInvalid value)?  passwordInvalid,TResult Function( TelegramError_LoginEmailSetupRequired value)?  loginEmailSetupRequired,TResult Function( TelegramError_FloodWait value)?  floodWait,TResult Function( TelegramError_SessionInvalid value)?  sessionInvalid,TResult Function( TelegramError_FileMissing value)?  fileMissing,TResult Function( TelegramError_Cancelled value)?  cancelled,TResult Function( TelegramError_Network value)?  network,TResult Function( TelegramError_Other value)?  other,required TResult orElse(),}){
final _that = this;
switch (_that) {
case TelegramError_ApiCredentialsInvalid() when apiCredentialsInvalid != null:
return apiCredentialsInvalid(_that);case TelegramError_PhoneNumberInvalid() when phoneNumberInvalid != null:
return phoneNumberInvalid(_that);case TelegramError_PhoneNumberBanned() when phoneNumberBanned != null:
return phoneNumberBanned(_that);case TelegramError_NotRegistered() when notRegistered != null:
return notRegistered(_that);case TelegramError_CodeInvalid() when codeInvalid != null:
return codeInvalid(_that);case TelegramError_CodeExpired() when codeExpired != null:
return codeExpired(_that);case TelegramError_PasswordInvalid() when passwordInvalid != null:
return passwordInvalid(_that);case TelegramError_LoginEmailSetupRequired() when loginEmailSetupRequired != null:
return loginEmailSetupRequired(_that);case TelegramError_FloodWait() when floodWait != null:
return floodWait(_that);case TelegramError_SessionInvalid() when sessionInvalid != null:
return sessionInvalid(_that);case TelegramError_FileMissing() when fileMissing != null:
return fileMissing(_that);case TelegramError_Cancelled() when cancelled != null:
return cancelled(_that);case TelegramError_Network() when network != null:
return network(_that);case TelegramError_Other() when other != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( TelegramError_ApiCredentialsInvalid value)  apiCredentialsInvalid,required TResult Function( TelegramError_PhoneNumberInvalid value)  phoneNumberInvalid,required TResult Function( TelegramError_PhoneNumberBanned value)  phoneNumberBanned,required TResult Function( TelegramError_NotRegistered value)  notRegistered,required TResult Function( TelegramError_CodeInvalid value)  codeInvalid,required TResult Function( TelegramError_CodeExpired value)  codeExpired,required TResult Function( TelegramError_PasswordInvalid value)  passwordInvalid,required TResult Function( TelegramError_LoginEmailSetupRequired value)  loginEmailSetupRequired,required TResult Function( TelegramError_FloodWait value)  floodWait,required TResult Function( TelegramError_SessionInvalid value)  sessionInvalid,required TResult Function( TelegramError_FileMissing value)  fileMissing,required TResult Function( TelegramError_Cancelled value)  cancelled,required TResult Function( TelegramError_Network value)  network,required TResult Function( TelegramError_Other value)  other,}){
final _that = this;
switch (_that) {
case TelegramError_ApiCredentialsInvalid():
return apiCredentialsInvalid(_that);case TelegramError_PhoneNumberInvalid():
return phoneNumberInvalid(_that);case TelegramError_PhoneNumberBanned():
return phoneNumberBanned(_that);case TelegramError_NotRegistered():
return notRegistered(_that);case TelegramError_CodeInvalid():
return codeInvalid(_that);case TelegramError_CodeExpired():
return codeExpired(_that);case TelegramError_PasswordInvalid():
return passwordInvalid(_that);case TelegramError_LoginEmailSetupRequired():
return loginEmailSetupRequired(_that);case TelegramError_FloodWait():
return floodWait(_that);case TelegramError_SessionInvalid():
return sessionInvalid(_that);case TelegramError_FileMissing():
return fileMissing(_that);case TelegramError_Cancelled():
return cancelled(_that);case TelegramError_Network():
return network(_that);case TelegramError_Other():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( TelegramError_ApiCredentialsInvalid value)?  apiCredentialsInvalid,TResult? Function( TelegramError_PhoneNumberInvalid value)?  phoneNumberInvalid,TResult? Function( TelegramError_PhoneNumberBanned value)?  phoneNumberBanned,TResult? Function( TelegramError_NotRegistered value)?  notRegistered,TResult? Function( TelegramError_CodeInvalid value)?  codeInvalid,TResult? Function( TelegramError_CodeExpired value)?  codeExpired,TResult? Function( TelegramError_PasswordInvalid value)?  passwordInvalid,TResult? Function( TelegramError_LoginEmailSetupRequired value)?  loginEmailSetupRequired,TResult? Function( TelegramError_FloodWait value)?  floodWait,TResult? Function( TelegramError_SessionInvalid value)?  sessionInvalid,TResult? Function( TelegramError_FileMissing value)?  fileMissing,TResult? Function( TelegramError_Cancelled value)?  cancelled,TResult? Function( TelegramError_Network value)?  network,TResult? Function( TelegramError_Other value)?  other,}){
final _that = this;
switch (_that) {
case TelegramError_ApiCredentialsInvalid() when apiCredentialsInvalid != null:
return apiCredentialsInvalid(_that);case TelegramError_PhoneNumberInvalid() when phoneNumberInvalid != null:
return phoneNumberInvalid(_that);case TelegramError_PhoneNumberBanned() when phoneNumberBanned != null:
return phoneNumberBanned(_that);case TelegramError_NotRegistered() when notRegistered != null:
return notRegistered(_that);case TelegramError_CodeInvalid() when codeInvalid != null:
return codeInvalid(_that);case TelegramError_CodeExpired() when codeExpired != null:
return codeExpired(_that);case TelegramError_PasswordInvalid() when passwordInvalid != null:
return passwordInvalid(_that);case TelegramError_LoginEmailSetupRequired() when loginEmailSetupRequired != null:
return loginEmailSetupRequired(_that);case TelegramError_FloodWait() when floodWait != null:
return floodWait(_that);case TelegramError_SessionInvalid() when sessionInvalid != null:
return sessionInvalid(_that);case TelegramError_FileMissing() when fileMissing != null:
return fileMissing(_that);case TelegramError_Cancelled() when cancelled != null:
return cancelled(_that);case TelegramError_Network() when network != null:
return network(_that);case TelegramError_Other() when other != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  apiCredentialsInvalid,TResult Function()?  phoneNumberInvalid,TResult Function()?  phoneNumberBanned,TResult Function()?  notRegistered,TResult Function()?  codeInvalid,TResult Function()?  codeExpired,TResult Function()?  passwordInvalid,TResult Function()?  loginEmailSetupRequired,TResult Function( int seconds)?  floodWait,TResult Function()?  sessionInvalid,TResult Function()?  fileMissing,TResult Function()?  cancelled,TResult Function( String message)?  network,TResult Function( String message)?  other,required TResult orElse(),}) {final _that = this;
switch (_that) {
case TelegramError_ApiCredentialsInvalid() when apiCredentialsInvalid != null:
return apiCredentialsInvalid();case TelegramError_PhoneNumberInvalid() when phoneNumberInvalid != null:
return phoneNumberInvalid();case TelegramError_PhoneNumberBanned() when phoneNumberBanned != null:
return phoneNumberBanned();case TelegramError_NotRegistered() when notRegistered != null:
return notRegistered();case TelegramError_CodeInvalid() when codeInvalid != null:
return codeInvalid();case TelegramError_CodeExpired() when codeExpired != null:
return codeExpired();case TelegramError_PasswordInvalid() when passwordInvalid != null:
return passwordInvalid();case TelegramError_LoginEmailSetupRequired() when loginEmailSetupRequired != null:
return loginEmailSetupRequired();case TelegramError_FloodWait() when floodWait != null:
return floodWait(_that.seconds);case TelegramError_SessionInvalid() when sessionInvalid != null:
return sessionInvalid();case TelegramError_FileMissing() when fileMissing != null:
return fileMissing();case TelegramError_Cancelled() when cancelled != null:
return cancelled();case TelegramError_Network() when network != null:
return network(_that.message);case TelegramError_Other() when other != null:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  apiCredentialsInvalid,required TResult Function()  phoneNumberInvalid,required TResult Function()  phoneNumberBanned,required TResult Function()  notRegistered,required TResult Function()  codeInvalid,required TResult Function()  codeExpired,required TResult Function()  passwordInvalid,required TResult Function()  loginEmailSetupRequired,required TResult Function( int seconds)  floodWait,required TResult Function()  sessionInvalid,required TResult Function()  fileMissing,required TResult Function()  cancelled,required TResult Function( String message)  network,required TResult Function( String message)  other,}) {final _that = this;
switch (_that) {
case TelegramError_ApiCredentialsInvalid():
return apiCredentialsInvalid();case TelegramError_PhoneNumberInvalid():
return phoneNumberInvalid();case TelegramError_PhoneNumberBanned():
return phoneNumberBanned();case TelegramError_NotRegistered():
return notRegistered();case TelegramError_CodeInvalid():
return codeInvalid();case TelegramError_CodeExpired():
return codeExpired();case TelegramError_PasswordInvalid():
return passwordInvalid();case TelegramError_LoginEmailSetupRequired():
return loginEmailSetupRequired();case TelegramError_FloodWait():
return floodWait(_that.seconds);case TelegramError_SessionInvalid():
return sessionInvalid();case TelegramError_FileMissing():
return fileMissing();case TelegramError_Cancelled():
return cancelled();case TelegramError_Network():
return network(_that.message);case TelegramError_Other():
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  apiCredentialsInvalid,TResult? Function()?  phoneNumberInvalid,TResult? Function()?  phoneNumberBanned,TResult? Function()?  notRegistered,TResult? Function()?  codeInvalid,TResult? Function()?  codeExpired,TResult? Function()?  passwordInvalid,TResult? Function()?  loginEmailSetupRequired,TResult? Function( int seconds)?  floodWait,TResult? Function()?  sessionInvalid,TResult? Function()?  fileMissing,TResult? Function()?  cancelled,TResult? Function( String message)?  network,TResult? Function( String message)?  other,}) {final _that = this;
switch (_that) {
case TelegramError_ApiCredentialsInvalid() when apiCredentialsInvalid != null:
return apiCredentialsInvalid();case TelegramError_PhoneNumberInvalid() when phoneNumberInvalid != null:
return phoneNumberInvalid();case TelegramError_PhoneNumberBanned() when phoneNumberBanned != null:
return phoneNumberBanned();case TelegramError_NotRegistered() when notRegistered != null:
return notRegistered();case TelegramError_CodeInvalid() when codeInvalid != null:
return codeInvalid();case TelegramError_CodeExpired() when codeExpired != null:
return codeExpired();case TelegramError_PasswordInvalid() when passwordInvalid != null:
return passwordInvalid();case TelegramError_LoginEmailSetupRequired() when loginEmailSetupRequired != null:
return loginEmailSetupRequired();case TelegramError_FloodWait() when floodWait != null:
return floodWait(_that.seconds);case TelegramError_SessionInvalid() when sessionInvalid != null:
return sessionInvalid();case TelegramError_FileMissing() when fileMissing != null:
return fileMissing();case TelegramError_Cancelled() when cancelled != null:
return cancelled();case TelegramError_Network() when network != null:
return network(_that.message);case TelegramError_Other() when other != null:
return other(_that.message);case _:
  return null;

}
}

}

/// @nodoc


class TelegramError_ApiCredentialsInvalid extends TelegramError {
  const TelegramError_ApiCredentialsInvalid(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_ApiCredentialsInvalid);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramError.apiCredentialsInvalid()';
}


}




/// @nodoc


class TelegramError_PhoneNumberInvalid extends TelegramError {
  const TelegramError_PhoneNumberInvalid(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_PhoneNumberInvalid);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramError.phoneNumberInvalid()';
}


}




/// @nodoc


class TelegramError_PhoneNumberBanned extends TelegramError {
  const TelegramError_PhoneNumberBanned(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_PhoneNumberBanned);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramError.phoneNumberBanned()';
}


}




/// @nodoc


class TelegramError_NotRegistered extends TelegramError {
  const TelegramError_NotRegistered(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_NotRegistered);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramError.notRegistered()';
}


}




/// @nodoc


class TelegramError_CodeInvalid extends TelegramError {
  const TelegramError_CodeInvalid(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_CodeInvalid);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramError.codeInvalid()';
}


}




/// @nodoc


class TelegramError_CodeExpired extends TelegramError {
  const TelegramError_CodeExpired(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_CodeExpired);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramError.codeExpired()';
}


}




/// @nodoc


class TelegramError_PasswordInvalid extends TelegramError {
  const TelegramError_PasswordInvalid(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_PasswordInvalid);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramError.passwordInvalid()';
}


}




/// @nodoc


class TelegramError_LoginEmailSetupRequired extends TelegramError {
  const TelegramError_LoginEmailSetupRequired(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_LoginEmailSetupRequired);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramError.loginEmailSetupRequired()';
}


}




/// @nodoc


class TelegramError_FloodWait extends TelegramError {
  const TelegramError_FloodWait({required this.seconds}): super._();
  

 final  int seconds;

/// Create a copy of TelegramError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TelegramError_FloodWaitCopyWith<TelegramError_FloodWait> get copyWith => _$TelegramError_FloodWaitCopyWithImpl<TelegramError_FloodWait>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_FloodWait&&(identical(other.seconds, seconds) || other.seconds == seconds));
}


@override
int get hashCode => Object.hash(runtimeType,seconds);

@override
String toString() {
  return 'TelegramError.floodWait(seconds: $seconds)';
}


}

/// @nodoc
abstract mixin class $TelegramError_FloodWaitCopyWith<$Res> implements $TelegramErrorCopyWith<$Res> {
  factory $TelegramError_FloodWaitCopyWith(TelegramError_FloodWait value, $Res Function(TelegramError_FloodWait) _then) = _$TelegramError_FloodWaitCopyWithImpl;
@useResult
$Res call({
 int seconds
});




}
/// @nodoc
class _$TelegramError_FloodWaitCopyWithImpl<$Res>
    implements $TelegramError_FloodWaitCopyWith<$Res> {
  _$TelegramError_FloodWaitCopyWithImpl(this._self, this._then);

  final TelegramError_FloodWait _self;
  final $Res Function(TelegramError_FloodWait) _then;

/// Create a copy of TelegramError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? seconds = null,}) {
  return _then(TelegramError_FloodWait(
seconds: null == seconds ? _self.seconds : seconds // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class TelegramError_SessionInvalid extends TelegramError {
  const TelegramError_SessionInvalid(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_SessionInvalid);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramError.sessionInvalid()';
}


}




/// @nodoc


class TelegramError_FileMissing extends TelegramError {
  const TelegramError_FileMissing(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_FileMissing);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramError.fileMissing()';
}


}




/// @nodoc


class TelegramError_Cancelled extends TelegramError {
  const TelegramError_Cancelled(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_Cancelled);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramError.cancelled()';
}


}




/// @nodoc


class TelegramError_Network extends TelegramError {
  const TelegramError_Network({required this.message}): super._();
  

 final  String message;

/// Create a copy of TelegramError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TelegramError_NetworkCopyWith<TelegramError_Network> get copyWith => _$TelegramError_NetworkCopyWithImpl<TelegramError_Network>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_Network&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'TelegramError.network(message: $message)';
}


}

/// @nodoc
abstract mixin class $TelegramError_NetworkCopyWith<$Res> implements $TelegramErrorCopyWith<$Res> {
  factory $TelegramError_NetworkCopyWith(TelegramError_Network value, $Res Function(TelegramError_Network) _then) = _$TelegramError_NetworkCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$TelegramError_NetworkCopyWithImpl<$Res>
    implements $TelegramError_NetworkCopyWith<$Res> {
  _$TelegramError_NetworkCopyWithImpl(this._self, this._then);

  final TelegramError_Network _self;
  final $Res Function(TelegramError_Network) _then;

/// Create a copy of TelegramError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(TelegramError_Network(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TelegramError_Other extends TelegramError {
  const TelegramError_Other({required this.message}): super._();
  

 final  String message;

/// Create a copy of TelegramError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TelegramError_OtherCopyWith<TelegramError_Other> get copyWith => _$TelegramError_OtherCopyWithImpl<TelegramError_Other>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramError_Other&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'TelegramError.other(message: $message)';
}


}

/// @nodoc
abstract mixin class $TelegramError_OtherCopyWith<$Res> implements $TelegramErrorCopyWith<$Res> {
  factory $TelegramError_OtherCopyWith(TelegramError_Other value, $Res Function(TelegramError_Other) _then) = _$TelegramError_OtherCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$TelegramError_OtherCopyWithImpl<$Res>
    implements $TelegramError_OtherCopyWith<$Res> {
  _$TelegramError_OtherCopyWithImpl(this._self, this._then);

  final TelegramError_Other _self;
  final $Res Function(TelegramError_Other) _then;

/// Create a copy of TelegramError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(TelegramError_Other(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$TelegramSignIn {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramSignIn);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramSignIn()';
}


}

/// @nodoc
class $TelegramSignInCopyWith<$Res>  {
$TelegramSignInCopyWith(TelegramSignIn _, $Res Function(TelegramSignIn) __);
}


/// Adds pattern-matching-related methods to [TelegramSignIn].
extension TelegramSignInPatterns on TelegramSignIn {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( TelegramSignIn_Done value)?  done,TResult Function( TelegramSignIn_PasswordNeeded value)?  passwordNeeded,required TResult orElse(),}){
final _that = this;
switch (_that) {
case TelegramSignIn_Done() when done != null:
return done(_that);case TelegramSignIn_PasswordNeeded() when passwordNeeded != null:
return passwordNeeded(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( TelegramSignIn_Done value)  done,required TResult Function( TelegramSignIn_PasswordNeeded value)  passwordNeeded,}){
final _that = this;
switch (_that) {
case TelegramSignIn_Done():
return done(_that);case TelegramSignIn_PasswordNeeded():
return passwordNeeded(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( TelegramSignIn_Done value)?  done,TResult? Function( TelegramSignIn_PasswordNeeded value)?  passwordNeeded,}){
final _that = this;
switch (_that) {
case TelegramSignIn_Done() when done != null:
return done(_that);case TelegramSignIn_PasswordNeeded() when passwordNeeded != null:
return passwordNeeded(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  done,TResult Function( String? hint)?  passwordNeeded,required TResult orElse(),}) {final _that = this;
switch (_that) {
case TelegramSignIn_Done() when done != null:
return done();case TelegramSignIn_PasswordNeeded() when passwordNeeded != null:
return passwordNeeded(_that.hint);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  done,required TResult Function( String? hint)  passwordNeeded,}) {final _that = this;
switch (_that) {
case TelegramSignIn_Done():
return done();case TelegramSignIn_PasswordNeeded():
return passwordNeeded(_that.hint);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  done,TResult? Function( String? hint)?  passwordNeeded,}) {final _that = this;
switch (_that) {
case TelegramSignIn_Done() when done != null:
return done();case TelegramSignIn_PasswordNeeded() when passwordNeeded != null:
return passwordNeeded(_that.hint);case _:
  return null;

}
}

}

/// @nodoc


class TelegramSignIn_Done extends TelegramSignIn {
  const TelegramSignIn_Done(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramSignIn_Done);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelegramSignIn.done()';
}


}




/// @nodoc


class TelegramSignIn_PasswordNeeded extends TelegramSignIn {
  const TelegramSignIn_PasswordNeeded({this.hint}): super._();
  

 final  String? hint;

/// Create a copy of TelegramSignIn
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TelegramSignIn_PasswordNeededCopyWith<TelegramSignIn_PasswordNeeded> get copyWith => _$TelegramSignIn_PasswordNeededCopyWithImpl<TelegramSignIn_PasswordNeeded>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelegramSignIn_PasswordNeeded&&(identical(other.hint, hint) || other.hint == hint));
}


@override
int get hashCode => Object.hash(runtimeType,hint);

@override
String toString() {
  return 'TelegramSignIn.passwordNeeded(hint: $hint)';
}


}

/// @nodoc
abstract mixin class $TelegramSignIn_PasswordNeededCopyWith<$Res> implements $TelegramSignInCopyWith<$Res> {
  factory $TelegramSignIn_PasswordNeededCopyWith(TelegramSignIn_PasswordNeeded value, $Res Function(TelegramSignIn_PasswordNeeded) _then) = _$TelegramSignIn_PasswordNeededCopyWithImpl;
@useResult
$Res call({
 String? hint
});




}
/// @nodoc
class _$TelegramSignIn_PasswordNeededCopyWithImpl<$Res>
    implements $TelegramSignIn_PasswordNeededCopyWith<$Res> {
  _$TelegramSignIn_PasswordNeededCopyWithImpl(this._self, this._then);

  final TelegramSignIn_PasswordNeeded _self;
  final $Res Function(TelegramSignIn_PasswordNeeded) _then;

/// Create a copy of TelegramSignIn
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? hint = freezed,}) {
  return _then(TelegramSignIn_PasswordNeeded(
hint: freezed == hint ? _self.hint : hint // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
