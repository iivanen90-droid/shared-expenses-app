// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'join_group_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

/// @nodoc
mixin _$JoinGroupState {
  JoinGroupStatus get status;
  String get link;
  String get name;
  GroupInvitationPreview? get preview;
  GroupSharingFailure? get failure;
  int? get groupId;

  /// Create a copy of JoinGroupState
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $JoinGroupStateCopyWith<JoinGroupState> get copyWith =>
      _$JoinGroupStateCopyWithImpl<JoinGroupState>(this as JoinGroupState, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is JoinGroupState &&
            (identical(other.status, status) || other.status == status) &&
            (identical(other.link, link) || other.link == link) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.preview, preview) || other.preview == preview) &&
            (identical(other.failure, failure) || other.failure == failure) &&
            (identical(other.groupId, groupId) || other.groupId == groupId));
  }

  @override
  int get hashCode => Object.hash(runtimeType, status, link, name, preview, failure, groupId);
}

/// @nodoc
abstract mixin class $JoinGroupStateCopyWith<$Res> {
  factory $JoinGroupStateCopyWith(JoinGroupState value, $Res Function(JoinGroupState) _then) =
      _$JoinGroupStateCopyWithImpl;
  @useResult
  $Res call({
    JoinGroupStatus status,
    String link,
    String name,
    GroupInvitationPreview? preview,
    GroupSharingFailure? failure,
    int? groupId,
  });
}

/// @nodoc
class _$JoinGroupStateCopyWithImpl<$Res> implements $JoinGroupStateCopyWith<$Res> {
  _$JoinGroupStateCopyWithImpl(this._self, this._then);

  final JoinGroupState _self;
  final $Res Function(JoinGroupState) _then;

  /// Create a copy of JoinGroupState
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? status = null,
    Object? link = null,
    Object? name = null,
    Object? preview = freezed,
    Object? failure = freezed,
    Object? groupId = freezed,
  }) {
    return _then(
      _self.copyWith(
        status: null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as JoinGroupStatus,
        link: null == link
            ? _self.link
            : link // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        preview: freezed == preview
            ? _self.preview
            : preview // ignore: cast_nullable_to_non_nullable
                  as GroupInvitationPreview?,
        failure: freezed == failure
            ? _self.failure
            : failure // ignore: cast_nullable_to_non_nullable
                  as GroupSharingFailure?,
        groupId: freezed == groupId
            ? _self.groupId
            : groupId // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [JoinGroupState].
extension JoinGroupStatePatterns on JoinGroupState {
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

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_JoinGroupState value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _JoinGroupState() when $default != null:
        return $default(_that);
      case _:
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

  @optionalTypeArgs
  TResult map<TResult extends Object?>(TResult Function(_JoinGroupState value) $default) {
    final _that = this;
    switch (_that) {
      case _JoinGroupState():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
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

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_JoinGroupState value)? $default) {
    final _that = this;
    switch (_that) {
      case _JoinGroupState() when $default != null:
        return $default(_that);
      case _:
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

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(
      JoinGroupStatus status,
      String link,
      String name,
      GroupInvitationPreview? preview,
      GroupSharingFailure? failure,
      int? groupId,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _JoinGroupState() when $default != null:
        return $default(_that.status, _that.link, _that.name, _that.preview, _that.failure, _that.groupId);
      case _:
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

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(
      JoinGroupStatus status,
      String link,
      String name,
      GroupInvitationPreview? preview,
      GroupSharingFailure? failure,
      int? groupId,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _JoinGroupState():
        return $default(_that.status, _that.link, _that.name, _that.preview, _that.failure, _that.groupId);
      case _:
        throw StateError('Unexpected subclass');
    }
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

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(
      JoinGroupStatus status,
      String link,
      String name,
      GroupInvitationPreview? preview,
      GroupSharingFailure? failure,
      int? groupId,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _JoinGroupState() when $default != null:
        return $default(_that.status, _that.link, _that.name, _that.preview, _that.failure, _that.groupId);
      case _:
        return null;
    }
  }
}

/// @nodoc

class _JoinGroupState extends JoinGroupState {
  const _JoinGroupState({
    this.status = JoinGroupStatus.empty,
    this.link = '',
    this.name = '',
    this.preview,
    this.failure,
    this.groupId,
  }) : super._();

  @override
  @JsonKey()
  final JoinGroupStatus status;
  @override
  @JsonKey()
  final String link;
  @override
  @JsonKey()
  final String name;
  @override
  final GroupInvitationPreview? preview;
  @override
  final GroupSharingFailure? failure;
  @override
  final int? groupId;

  /// Create a copy of JoinGroupState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$JoinGroupStateCopyWith<_JoinGroupState> get copyWith =>
      __$JoinGroupStateCopyWithImpl<_JoinGroupState>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _JoinGroupState &&
            (identical(other.status, status) || other.status == status) &&
            (identical(other.link, link) || other.link == link) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.preview, preview) || other.preview == preview) &&
            (identical(other.failure, failure) || other.failure == failure) &&
            (identical(other.groupId, groupId) || other.groupId == groupId));
  }

  @override
  int get hashCode => Object.hash(runtimeType, status, link, name, preview, failure, groupId);
}

/// @nodoc
abstract mixin class _$JoinGroupStateCopyWith<$Res> implements $JoinGroupStateCopyWith<$Res> {
  factory _$JoinGroupStateCopyWith(_JoinGroupState value, $Res Function(_JoinGroupState) _then) =
      __$JoinGroupStateCopyWithImpl;
  @override
  @useResult
  $Res call({
    JoinGroupStatus status,
    String link,
    String name,
    GroupInvitationPreview? preview,
    GroupSharingFailure? failure,
    int? groupId,
  });
}

/// @nodoc
class __$JoinGroupStateCopyWithImpl<$Res> implements _$JoinGroupStateCopyWith<$Res> {
  __$JoinGroupStateCopyWithImpl(this._self, this._then);

  final _JoinGroupState _self;
  final $Res Function(_JoinGroupState) _then;

  /// Create a copy of JoinGroupState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? status = null,
    Object? link = null,
    Object? name = null,
    Object? preview = freezed,
    Object? failure = freezed,
    Object? groupId = freezed,
  }) {
    return _then(
      _JoinGroupState(
        status: null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as JoinGroupStatus,
        link: null == link
            ? _self.link
            : link // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        preview: freezed == preview
            ? _self.preview
            : preview // ignore: cast_nullable_to_non_nullable
                  as GroupInvitationPreview?,
        failure: freezed == failure
            ? _self.failure
            : failure // ignore: cast_nullable_to_non_nullable
                  as GroupSharingFailure?,
        groupId: freezed == groupId
            ? _self.groupId
            : groupId // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}
