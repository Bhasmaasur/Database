// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'accounts.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$AccountsError {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError()';
}


}

/// @nodoc
class $AccountsErrorCopyWith<$Res>  {
$AccountsErrorCopyWith(AccountsError _, $Res Function(AccountsError) __);
}


/// Adds pattern-matching-related methods to [AccountsError].
extension AccountsErrorPatterns on AccountsError {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( AccountsError_NotRegistered value)?  notRegistered,TResult Function( AccountsError_AlreadyRegistered value)?  alreadyRegistered,TResult Function( AccountsError_SignupIncomplete value)?  signupIncomplete,TResult Function( AccountsError_EmailAlreadyInUse value)?  emailAlreadyInUse,TResult Function( AccountsError_SrpNotConfigured value)?  srpNotConfigured,TResult Function( AccountsError_IncorrectPassword value)?  incorrectPassword,TResult Function( AccountsError_IncorrectRecoveryKey value)?  incorrectRecoveryKey,TResult Function( AccountsError_MalformedRecoveryKey value)?  malformedRecoveryKey,TResult Function( AccountsError_IncorrectEmailCode value)?  incorrectEmailCode,TResult Function( AccountsError_EmailCodeExpired value)?  emailCodeExpired,TResult Function( AccountsError_EmailCodeRateLimited value)?  emailCodeRateLimited,TResult Function( AccountsError_IncorrectTotp value)?  incorrectTotp,TResult Function( AccountsError_TotpRateLimited value)?  totpRateLimited,TResult Function( AccountsError_SessionExpired value)?  sessionExpired,TResult Function( AccountsError_SessionInvalid value)?  sessionInvalid,TResult Function( AccountsError_TwoFactorRecoveryNotConfigured value)?  twoFactorRecoveryNotConfigured,TResult Function( AccountsError_KeyDerivation value)?  keyDerivation,TResult Function( AccountsError_Network value)?  network,TResult Function( AccountsError_Other value)?  other,required TResult orElse(),}){
final _that = this;
switch (_that) {
case AccountsError_NotRegistered() when notRegistered != null:
return notRegistered(_that);case AccountsError_AlreadyRegistered() when alreadyRegistered != null:
return alreadyRegistered(_that);case AccountsError_SignupIncomplete() when signupIncomplete != null:
return signupIncomplete(_that);case AccountsError_EmailAlreadyInUse() when emailAlreadyInUse != null:
return emailAlreadyInUse(_that);case AccountsError_SrpNotConfigured() when srpNotConfigured != null:
return srpNotConfigured(_that);case AccountsError_IncorrectPassword() when incorrectPassword != null:
return incorrectPassword(_that);case AccountsError_IncorrectRecoveryKey() when incorrectRecoveryKey != null:
return incorrectRecoveryKey(_that);case AccountsError_MalformedRecoveryKey() when malformedRecoveryKey != null:
return malformedRecoveryKey(_that);case AccountsError_IncorrectEmailCode() when incorrectEmailCode != null:
return incorrectEmailCode(_that);case AccountsError_EmailCodeExpired() when emailCodeExpired != null:
return emailCodeExpired(_that);case AccountsError_EmailCodeRateLimited() when emailCodeRateLimited != null:
return emailCodeRateLimited(_that);case AccountsError_IncorrectTotp() when incorrectTotp != null:
return incorrectTotp(_that);case AccountsError_TotpRateLimited() when totpRateLimited != null:
return totpRateLimited(_that);case AccountsError_SessionExpired() when sessionExpired != null:
return sessionExpired(_that);case AccountsError_SessionInvalid() when sessionInvalid != null:
return sessionInvalid(_that);case AccountsError_TwoFactorRecoveryNotConfigured() when twoFactorRecoveryNotConfigured != null:
return twoFactorRecoveryNotConfigured(_that);case AccountsError_KeyDerivation() when keyDerivation != null:
return keyDerivation(_that);case AccountsError_Network() when network != null:
return network(_that);case AccountsError_Other() when other != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( AccountsError_NotRegistered value)  notRegistered,required TResult Function( AccountsError_AlreadyRegistered value)  alreadyRegistered,required TResult Function( AccountsError_SignupIncomplete value)  signupIncomplete,required TResult Function( AccountsError_EmailAlreadyInUse value)  emailAlreadyInUse,required TResult Function( AccountsError_SrpNotConfigured value)  srpNotConfigured,required TResult Function( AccountsError_IncorrectPassword value)  incorrectPassword,required TResult Function( AccountsError_IncorrectRecoveryKey value)  incorrectRecoveryKey,required TResult Function( AccountsError_MalformedRecoveryKey value)  malformedRecoveryKey,required TResult Function( AccountsError_IncorrectEmailCode value)  incorrectEmailCode,required TResult Function( AccountsError_EmailCodeExpired value)  emailCodeExpired,required TResult Function( AccountsError_EmailCodeRateLimited value)  emailCodeRateLimited,required TResult Function( AccountsError_IncorrectTotp value)  incorrectTotp,required TResult Function( AccountsError_TotpRateLimited value)  totpRateLimited,required TResult Function( AccountsError_SessionExpired value)  sessionExpired,required TResult Function( AccountsError_SessionInvalid value)  sessionInvalid,required TResult Function( AccountsError_TwoFactorRecoveryNotConfigured value)  twoFactorRecoveryNotConfigured,required TResult Function( AccountsError_KeyDerivation value)  keyDerivation,required TResult Function( AccountsError_Network value)  network,required TResult Function( AccountsError_Other value)  other,}){
final _that = this;
switch (_that) {
case AccountsError_NotRegistered():
return notRegistered(_that);case AccountsError_AlreadyRegistered():
return alreadyRegistered(_that);case AccountsError_SignupIncomplete():
return signupIncomplete(_that);case AccountsError_EmailAlreadyInUse():
return emailAlreadyInUse(_that);case AccountsError_SrpNotConfigured():
return srpNotConfigured(_that);case AccountsError_IncorrectPassword():
return incorrectPassword(_that);case AccountsError_IncorrectRecoveryKey():
return incorrectRecoveryKey(_that);case AccountsError_MalformedRecoveryKey():
return malformedRecoveryKey(_that);case AccountsError_IncorrectEmailCode():
return incorrectEmailCode(_that);case AccountsError_EmailCodeExpired():
return emailCodeExpired(_that);case AccountsError_EmailCodeRateLimited():
return emailCodeRateLimited(_that);case AccountsError_IncorrectTotp():
return incorrectTotp(_that);case AccountsError_TotpRateLimited():
return totpRateLimited(_that);case AccountsError_SessionExpired():
return sessionExpired(_that);case AccountsError_SessionInvalid():
return sessionInvalid(_that);case AccountsError_TwoFactorRecoveryNotConfigured():
return twoFactorRecoveryNotConfigured(_that);case AccountsError_KeyDerivation():
return keyDerivation(_that);case AccountsError_Network():
return network(_that);case AccountsError_Other():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( AccountsError_NotRegistered value)?  notRegistered,TResult? Function( AccountsError_AlreadyRegistered value)?  alreadyRegistered,TResult? Function( AccountsError_SignupIncomplete value)?  signupIncomplete,TResult? Function( AccountsError_EmailAlreadyInUse value)?  emailAlreadyInUse,TResult? Function( AccountsError_SrpNotConfigured value)?  srpNotConfigured,TResult? Function( AccountsError_IncorrectPassword value)?  incorrectPassword,TResult? Function( AccountsError_IncorrectRecoveryKey value)?  incorrectRecoveryKey,TResult? Function( AccountsError_MalformedRecoveryKey value)?  malformedRecoveryKey,TResult? Function( AccountsError_IncorrectEmailCode value)?  incorrectEmailCode,TResult? Function( AccountsError_EmailCodeExpired value)?  emailCodeExpired,TResult? Function( AccountsError_EmailCodeRateLimited value)?  emailCodeRateLimited,TResult? Function( AccountsError_IncorrectTotp value)?  incorrectTotp,TResult? Function( AccountsError_TotpRateLimited value)?  totpRateLimited,TResult? Function( AccountsError_SessionExpired value)?  sessionExpired,TResult? Function( AccountsError_SessionInvalid value)?  sessionInvalid,TResult? Function( AccountsError_TwoFactorRecoveryNotConfigured value)?  twoFactorRecoveryNotConfigured,TResult? Function( AccountsError_KeyDerivation value)?  keyDerivation,TResult? Function( AccountsError_Network value)?  network,TResult? Function( AccountsError_Other value)?  other,}){
final _that = this;
switch (_that) {
case AccountsError_NotRegistered() when notRegistered != null:
return notRegistered(_that);case AccountsError_AlreadyRegistered() when alreadyRegistered != null:
return alreadyRegistered(_that);case AccountsError_SignupIncomplete() when signupIncomplete != null:
return signupIncomplete(_that);case AccountsError_EmailAlreadyInUse() when emailAlreadyInUse != null:
return emailAlreadyInUse(_that);case AccountsError_SrpNotConfigured() when srpNotConfigured != null:
return srpNotConfigured(_that);case AccountsError_IncorrectPassword() when incorrectPassword != null:
return incorrectPassword(_that);case AccountsError_IncorrectRecoveryKey() when incorrectRecoveryKey != null:
return incorrectRecoveryKey(_that);case AccountsError_MalformedRecoveryKey() when malformedRecoveryKey != null:
return malformedRecoveryKey(_that);case AccountsError_IncorrectEmailCode() when incorrectEmailCode != null:
return incorrectEmailCode(_that);case AccountsError_EmailCodeExpired() when emailCodeExpired != null:
return emailCodeExpired(_that);case AccountsError_EmailCodeRateLimited() when emailCodeRateLimited != null:
return emailCodeRateLimited(_that);case AccountsError_IncorrectTotp() when incorrectTotp != null:
return incorrectTotp(_that);case AccountsError_TotpRateLimited() when totpRateLimited != null:
return totpRateLimited(_that);case AccountsError_SessionExpired() when sessionExpired != null:
return sessionExpired(_that);case AccountsError_SessionInvalid() when sessionInvalid != null:
return sessionInvalid(_that);case AccountsError_TwoFactorRecoveryNotConfigured() when twoFactorRecoveryNotConfigured != null:
return twoFactorRecoveryNotConfigured(_that);case AccountsError_KeyDerivation() when keyDerivation != null:
return keyDerivation(_that);case AccountsError_Network() when network != null:
return network(_that);case AccountsError_Other() when other != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  notRegistered,TResult Function()?  alreadyRegistered,TResult Function()?  signupIncomplete,TResult Function()?  emailAlreadyInUse,TResult Function()?  srpNotConfigured,TResult Function()?  incorrectPassword,TResult Function()?  incorrectRecoveryKey,TResult Function()?  malformedRecoveryKey,TResult Function()?  incorrectEmailCode,TResult Function()?  emailCodeExpired,TResult Function()?  emailCodeRateLimited,TResult Function()?  incorrectTotp,TResult Function()?  totpRateLimited,TResult Function()?  sessionExpired,TResult Function()?  sessionInvalid,TResult Function()?  twoFactorRecoveryNotConfigured,TResult Function()?  keyDerivation,TResult Function( bool timeout)?  network,TResult Function( String message)?  other,required TResult orElse(),}) {final _that = this;
switch (_that) {
case AccountsError_NotRegistered() when notRegistered != null:
return notRegistered();case AccountsError_AlreadyRegistered() when alreadyRegistered != null:
return alreadyRegistered();case AccountsError_SignupIncomplete() when signupIncomplete != null:
return signupIncomplete();case AccountsError_EmailAlreadyInUse() when emailAlreadyInUse != null:
return emailAlreadyInUse();case AccountsError_SrpNotConfigured() when srpNotConfigured != null:
return srpNotConfigured();case AccountsError_IncorrectPassword() when incorrectPassword != null:
return incorrectPassword();case AccountsError_IncorrectRecoveryKey() when incorrectRecoveryKey != null:
return incorrectRecoveryKey();case AccountsError_MalformedRecoveryKey() when malformedRecoveryKey != null:
return malformedRecoveryKey();case AccountsError_IncorrectEmailCode() when incorrectEmailCode != null:
return incorrectEmailCode();case AccountsError_EmailCodeExpired() when emailCodeExpired != null:
return emailCodeExpired();case AccountsError_EmailCodeRateLimited() when emailCodeRateLimited != null:
return emailCodeRateLimited();case AccountsError_IncorrectTotp() when incorrectTotp != null:
return incorrectTotp();case AccountsError_TotpRateLimited() when totpRateLimited != null:
return totpRateLimited();case AccountsError_SessionExpired() when sessionExpired != null:
return sessionExpired();case AccountsError_SessionInvalid() when sessionInvalid != null:
return sessionInvalid();case AccountsError_TwoFactorRecoveryNotConfigured() when twoFactorRecoveryNotConfigured != null:
return twoFactorRecoveryNotConfigured();case AccountsError_KeyDerivation() when keyDerivation != null:
return keyDerivation();case AccountsError_Network() when network != null:
return network(_that.timeout);case AccountsError_Other() when other != null:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  notRegistered,required TResult Function()  alreadyRegistered,required TResult Function()  signupIncomplete,required TResult Function()  emailAlreadyInUse,required TResult Function()  srpNotConfigured,required TResult Function()  incorrectPassword,required TResult Function()  incorrectRecoveryKey,required TResult Function()  malformedRecoveryKey,required TResult Function()  incorrectEmailCode,required TResult Function()  emailCodeExpired,required TResult Function()  emailCodeRateLimited,required TResult Function()  incorrectTotp,required TResult Function()  totpRateLimited,required TResult Function()  sessionExpired,required TResult Function()  sessionInvalid,required TResult Function()  twoFactorRecoveryNotConfigured,required TResult Function()  keyDerivation,required TResult Function( bool timeout)  network,required TResult Function( String message)  other,}) {final _that = this;
switch (_that) {
case AccountsError_NotRegistered():
return notRegistered();case AccountsError_AlreadyRegistered():
return alreadyRegistered();case AccountsError_SignupIncomplete():
return signupIncomplete();case AccountsError_EmailAlreadyInUse():
return emailAlreadyInUse();case AccountsError_SrpNotConfigured():
return srpNotConfigured();case AccountsError_IncorrectPassword():
return incorrectPassword();case AccountsError_IncorrectRecoveryKey():
return incorrectRecoveryKey();case AccountsError_MalformedRecoveryKey():
return malformedRecoveryKey();case AccountsError_IncorrectEmailCode():
return incorrectEmailCode();case AccountsError_EmailCodeExpired():
return emailCodeExpired();case AccountsError_EmailCodeRateLimited():
return emailCodeRateLimited();case AccountsError_IncorrectTotp():
return incorrectTotp();case AccountsError_TotpRateLimited():
return totpRateLimited();case AccountsError_SessionExpired():
return sessionExpired();case AccountsError_SessionInvalid():
return sessionInvalid();case AccountsError_TwoFactorRecoveryNotConfigured():
return twoFactorRecoveryNotConfigured();case AccountsError_KeyDerivation():
return keyDerivation();case AccountsError_Network():
return network(_that.timeout);case AccountsError_Other():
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  notRegistered,TResult? Function()?  alreadyRegistered,TResult? Function()?  signupIncomplete,TResult? Function()?  emailAlreadyInUse,TResult? Function()?  srpNotConfigured,TResult? Function()?  incorrectPassword,TResult? Function()?  incorrectRecoveryKey,TResult? Function()?  malformedRecoveryKey,TResult? Function()?  incorrectEmailCode,TResult? Function()?  emailCodeExpired,TResult? Function()?  emailCodeRateLimited,TResult? Function()?  incorrectTotp,TResult? Function()?  totpRateLimited,TResult? Function()?  sessionExpired,TResult? Function()?  sessionInvalid,TResult? Function()?  twoFactorRecoveryNotConfigured,TResult? Function()?  keyDerivation,TResult? Function( bool timeout)?  network,TResult? Function( String message)?  other,}) {final _that = this;
switch (_that) {
case AccountsError_NotRegistered() when notRegistered != null:
return notRegistered();case AccountsError_AlreadyRegistered() when alreadyRegistered != null:
return alreadyRegistered();case AccountsError_SignupIncomplete() when signupIncomplete != null:
return signupIncomplete();case AccountsError_EmailAlreadyInUse() when emailAlreadyInUse != null:
return emailAlreadyInUse();case AccountsError_SrpNotConfigured() when srpNotConfigured != null:
return srpNotConfigured();case AccountsError_IncorrectPassword() when incorrectPassword != null:
return incorrectPassword();case AccountsError_IncorrectRecoveryKey() when incorrectRecoveryKey != null:
return incorrectRecoveryKey();case AccountsError_MalformedRecoveryKey() when malformedRecoveryKey != null:
return malformedRecoveryKey();case AccountsError_IncorrectEmailCode() when incorrectEmailCode != null:
return incorrectEmailCode();case AccountsError_EmailCodeExpired() when emailCodeExpired != null:
return emailCodeExpired();case AccountsError_EmailCodeRateLimited() when emailCodeRateLimited != null:
return emailCodeRateLimited();case AccountsError_IncorrectTotp() when incorrectTotp != null:
return incorrectTotp();case AccountsError_TotpRateLimited() when totpRateLimited != null:
return totpRateLimited();case AccountsError_SessionExpired() when sessionExpired != null:
return sessionExpired();case AccountsError_SessionInvalid() when sessionInvalid != null:
return sessionInvalid();case AccountsError_TwoFactorRecoveryNotConfigured() when twoFactorRecoveryNotConfigured != null:
return twoFactorRecoveryNotConfigured();case AccountsError_KeyDerivation() when keyDerivation != null:
return keyDerivation();case AccountsError_Network() when network != null:
return network(_that.timeout);case AccountsError_Other() when other != null:
return other(_that.message);case _:
  return null;

}
}

}

/// @nodoc


class AccountsError_NotRegistered extends AccountsError {
  const AccountsError_NotRegistered(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_NotRegistered);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.notRegistered()';
}


}




/// @nodoc


class AccountsError_AlreadyRegistered extends AccountsError {
  const AccountsError_AlreadyRegistered(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_AlreadyRegistered);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.alreadyRegistered()';
}


}




/// @nodoc


class AccountsError_SignupIncomplete extends AccountsError {
  const AccountsError_SignupIncomplete(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_SignupIncomplete);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.signupIncomplete()';
}


}




/// @nodoc


class AccountsError_EmailAlreadyInUse extends AccountsError {
  const AccountsError_EmailAlreadyInUse(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_EmailAlreadyInUse);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.emailAlreadyInUse()';
}


}




/// @nodoc


class AccountsError_SrpNotConfigured extends AccountsError {
  const AccountsError_SrpNotConfigured(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_SrpNotConfigured);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.srpNotConfigured()';
}


}




/// @nodoc


class AccountsError_IncorrectPassword extends AccountsError {
  const AccountsError_IncorrectPassword(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_IncorrectPassword);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.incorrectPassword()';
}


}




/// @nodoc


class AccountsError_IncorrectRecoveryKey extends AccountsError {
  const AccountsError_IncorrectRecoveryKey(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_IncorrectRecoveryKey);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.incorrectRecoveryKey()';
}


}




/// @nodoc


class AccountsError_MalformedRecoveryKey extends AccountsError {
  const AccountsError_MalformedRecoveryKey(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_MalformedRecoveryKey);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.malformedRecoveryKey()';
}


}




/// @nodoc


class AccountsError_IncorrectEmailCode extends AccountsError {
  const AccountsError_IncorrectEmailCode(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_IncorrectEmailCode);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.incorrectEmailCode()';
}


}




/// @nodoc


class AccountsError_EmailCodeExpired extends AccountsError {
  const AccountsError_EmailCodeExpired(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_EmailCodeExpired);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.emailCodeExpired()';
}


}




/// @nodoc


class AccountsError_EmailCodeRateLimited extends AccountsError {
  const AccountsError_EmailCodeRateLimited(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_EmailCodeRateLimited);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.emailCodeRateLimited()';
}


}




/// @nodoc


class AccountsError_IncorrectTotp extends AccountsError {
  const AccountsError_IncorrectTotp(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_IncorrectTotp);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.incorrectTotp()';
}


}




/// @nodoc


class AccountsError_TotpRateLimited extends AccountsError {
  const AccountsError_TotpRateLimited(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_TotpRateLimited);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.totpRateLimited()';
}


}




/// @nodoc


class AccountsError_SessionExpired extends AccountsError {
  const AccountsError_SessionExpired(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_SessionExpired);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.sessionExpired()';
}


}




/// @nodoc


class AccountsError_SessionInvalid extends AccountsError {
  const AccountsError_SessionInvalid(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_SessionInvalid);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.sessionInvalid()';
}


}




/// @nodoc


class AccountsError_TwoFactorRecoveryNotConfigured extends AccountsError {
  const AccountsError_TwoFactorRecoveryNotConfigured(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_TwoFactorRecoveryNotConfigured);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.twoFactorRecoveryNotConfigured()';
}


}




/// @nodoc


class AccountsError_KeyDerivation extends AccountsError {
  const AccountsError_KeyDerivation(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_KeyDerivation);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'AccountsError.keyDerivation()';
}


}




/// @nodoc


class AccountsError_Network extends AccountsError {
  const AccountsError_Network({required this.timeout}): super._();
  

 final  bool timeout;

/// Create a copy of AccountsError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AccountsError_NetworkCopyWith<AccountsError_Network> get copyWith => _$AccountsError_NetworkCopyWithImpl<AccountsError_Network>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_Network&&(identical(other.timeout, timeout) || other.timeout == timeout));
}


@override
int get hashCode => Object.hash(runtimeType,timeout);

@override
String toString() {
  return 'AccountsError.network(timeout: $timeout)';
}


}

/// @nodoc
abstract mixin class $AccountsError_NetworkCopyWith<$Res> implements $AccountsErrorCopyWith<$Res> {
  factory $AccountsError_NetworkCopyWith(AccountsError_Network value, $Res Function(AccountsError_Network) _then) = _$AccountsError_NetworkCopyWithImpl;
@useResult
$Res call({
 bool timeout
});




}
/// @nodoc
class _$AccountsError_NetworkCopyWithImpl<$Res>
    implements $AccountsError_NetworkCopyWith<$Res> {
  _$AccountsError_NetworkCopyWithImpl(this._self, this._then);

  final AccountsError_Network _self;
  final $Res Function(AccountsError_Network) _then;

/// Create a copy of AccountsError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? timeout = null,}) {
  return _then(AccountsError_Network(
timeout: null == timeout ? _self.timeout : timeout // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc


class AccountsError_Other extends AccountsError {
  const AccountsError_Other({required this.message}): super._();
  

 final  String message;

/// Create a copy of AccountsError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AccountsError_OtherCopyWith<AccountsError_Other> get copyWith => _$AccountsError_OtherCopyWithImpl<AccountsError_Other>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountsError_Other&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'AccountsError.other(message: $message)';
}


}

/// @nodoc
abstract mixin class $AccountsError_OtherCopyWith<$Res> implements $AccountsErrorCopyWith<$Res> {
  factory $AccountsError_OtherCopyWith(AccountsError_Other value, $Res Function(AccountsError_Other) _then) = _$AccountsError_OtherCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$AccountsError_OtherCopyWithImpl<$Res>
    implements $AccountsError_OtherCopyWith<$Res> {
  _$AccountsError_OtherCopyWithImpl(this._self, this._then);

  final AccountsError_Other _self;
  final $Res Function(AccountsError_Other) _then;

/// Create a copy of AccountsError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(AccountsError_Other(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$LoginCompletion {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LoginCompletion);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'LoginCompletion()';
}


}

/// @nodoc
class $LoginCompletionCopyWith<$Res>  {
$LoginCompletionCopyWith(LoginCompletion _, $Res Function(LoginCompletion) __);
}


/// Adds pattern-matching-related methods to [LoginCompletion].
extension LoginCompletionPatterns on LoginCompletion {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( LoginCompletion_PasswordRequired value)?  passwordRequired,TResult Function( LoginCompletion_Unlocked value)?  unlocked,required TResult orElse(),}){
final _that = this;
switch (_that) {
case LoginCompletion_PasswordRequired() when passwordRequired != null:
return passwordRequired(_that);case LoginCompletion_Unlocked() when unlocked != null:
return unlocked(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( LoginCompletion_PasswordRequired value)  passwordRequired,required TResult Function( LoginCompletion_Unlocked value)  unlocked,}){
final _that = this;
switch (_that) {
case LoginCompletion_PasswordRequired():
return passwordRequired(_that);case LoginCompletion_Unlocked():
return unlocked(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( LoginCompletion_PasswordRequired value)?  passwordRequired,TResult? Function( LoginCompletion_Unlocked value)?  unlocked,}){
final _that = this;
switch (_that) {
case LoginCompletion_PasswordRequired() when passwordRequired != null:
return passwordRequired(_that);case LoginCompletion_Unlocked() when unlocked != null:
return unlocked(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  passwordRequired,TResult Function( UnlockedAccount account)?  unlocked,required TResult orElse(),}) {final _that = this;
switch (_that) {
case LoginCompletion_PasswordRequired() when passwordRequired != null:
return passwordRequired();case LoginCompletion_Unlocked() when unlocked != null:
return unlocked(_that.account);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  passwordRequired,required TResult Function( UnlockedAccount account)  unlocked,}) {final _that = this;
switch (_that) {
case LoginCompletion_PasswordRequired():
return passwordRequired();case LoginCompletion_Unlocked():
return unlocked(_that.account);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  passwordRequired,TResult? Function( UnlockedAccount account)?  unlocked,}) {final _that = this;
switch (_that) {
case LoginCompletion_PasswordRequired() when passwordRequired != null:
return passwordRequired();case LoginCompletion_Unlocked() when unlocked != null:
return unlocked(_that.account);case _:
  return null;

}
}

}

/// @nodoc


class LoginCompletion_PasswordRequired extends LoginCompletion {
  const LoginCompletion_PasswordRequired(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LoginCompletion_PasswordRequired);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'LoginCompletion.passwordRequired()';
}


}




/// @nodoc


class LoginCompletion_Unlocked extends LoginCompletion {
  const LoginCompletion_Unlocked({required this.account}): super._();
  

 final  UnlockedAccount account;

/// Create a copy of LoginCompletion
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LoginCompletion_UnlockedCopyWith<LoginCompletion_Unlocked> get copyWith => _$LoginCompletion_UnlockedCopyWithImpl<LoginCompletion_Unlocked>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LoginCompletion_Unlocked&&(identical(other.account, account) || other.account == account));
}


@override
int get hashCode => Object.hash(runtimeType,account);

@override
String toString() {
  return 'LoginCompletion.unlocked(account: $account)';
}


}

/// @nodoc
abstract mixin class $LoginCompletion_UnlockedCopyWith<$Res> implements $LoginCompletionCopyWith<$Res> {
  factory $LoginCompletion_UnlockedCopyWith(LoginCompletion_Unlocked value, $Res Function(LoginCompletion_Unlocked) _then) = _$LoginCompletion_UnlockedCopyWithImpl;
@useResult
$Res call({
 UnlockedAccount account
});




}
/// @nodoc
class _$LoginCompletion_UnlockedCopyWithImpl<$Res>
    implements $LoginCompletion_UnlockedCopyWith<$Res> {
  _$LoginCompletion_UnlockedCopyWithImpl(this._self, this._then);

  final LoginCompletion_Unlocked _self;
  final $Res Function(LoginCompletion_Unlocked) _then;

/// Create a copy of LoginCompletion
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? account = null,}) {
  return _then(LoginCompletion_Unlocked(
account: null == account ? _self.account : account // ignore: cast_nullable_to_non_nullable
as UnlockedAccount,
  ));
}


}

// dart format on
