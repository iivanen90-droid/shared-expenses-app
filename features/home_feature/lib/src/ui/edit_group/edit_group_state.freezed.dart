// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'edit_group_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

/// @nodoc
mixin _$EditGroupState {
  EditGroupStatus get status;
  HomeGroup? get group;
  String get name;
  String get emoji;
  List<EditParticipant> get participants;
  Set<int>? get participantKeysWithHistory;
  int? get adminId;
  bool get showFieldErrors;
  GroupEditFailure? get saveFailure;

  /// Create a copy of EditGroupState
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $EditGroupStateCopyWith<EditGroupState> get copyWith =>
      _$EditGroupStateCopyWithImpl<EditGroupState>(this as EditGroupState, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is EditGroupState &&
            (identical(other.status, status) || other.status == status) &&
            (identical(other.group, group) || other.group == group) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.emoji, emoji) || other.emoji == emoji) &&
            const DeepCollectionEquality().equals(other.participants, participants) &&
            const DeepCollectionEquality().equals(other.participantKeysWithHistory, participantKeysWithHistory) &&
            (identical(other.adminId, adminId) || other.adminId == adminId) &&
            (identical(other.showFieldErrors, showFieldErrors) || other.showFieldErrors == showFieldErrors) &&
            (identical(other.saveFailure, saveFailure) || other.saveFailure == saveFailure));
  }

  @override
  int get hashCode => Object.hash(
    runtimeType,
    status,
    group,
    name,
    emoji,
    const DeepCollectionEquality().hash(participants),
    const DeepCollectionEquality().hash(participantKeysWithHistory),
    adminId,
    showFieldErrors,
    saveFailure,
  );
}

/// @nodoc
abstract mixin class $EditGroupStateCopyWith<$Res> {
  factory $EditGroupStateCopyWith(EditGroupState value, $Res Function(EditGroupState) _then) =
      _$EditGroupStateCopyWithImpl;
  @useResult
  $Res call({
    EditGroupStatus status,
    HomeGroup? group,
    String name,
    String emoji,
    List<EditParticipant> participants,
    Set<int>? participantKeysWithHistory,
    int? adminId,
    bool showFieldErrors,
    GroupEditFailure? saveFailure,
  });
}

/// @nodoc
class _$EditGroupStateCopyWithImpl<$Res> implements $EditGroupStateCopyWith<$Res> {
  _$EditGroupStateCopyWithImpl(this._self, this._then);

  final EditGroupState _self;
  final $Res Function(EditGroupState) _then;

  /// Create a copy of EditGroupState
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? status = null,
    Object? group = freezed,
    Object? name = null,
    Object? emoji = null,
    Object? participants = null,
    Object? participantKeysWithHistory = freezed,
    Object? adminId = freezed,
    Object? showFieldErrors = null,
    Object? saveFailure = freezed,
  }) {
    return _then(
      _self.copyWith(
        status: null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as EditGroupStatus,
        group: freezed == group
            ? _self.group
            : group // ignore: cast_nullable_to_non_nullable
                  as HomeGroup?,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        emoji: null == emoji
            ? _self.emoji
            : emoji // ignore: cast_nullable_to_non_nullable
                  as String,
        participants: null == participants
            ? _self.participants
            : participants // ignore: cast_nullable_to_non_nullable
                  as List<EditParticipant>,
        participantKeysWithHistory: freezed == participantKeysWithHistory
            ? _self.participantKeysWithHistory
            : participantKeysWithHistory // ignore: cast_nullable_to_non_nullable
                  as Set<int>?,
        adminId: freezed == adminId
            ? _self.adminId
            : adminId // ignore: cast_nullable_to_non_nullable
                  as int?,
        showFieldErrors: null == showFieldErrors
            ? _self.showFieldErrors
            : showFieldErrors // ignore: cast_nullable_to_non_nullable
                  as bool,
        saveFailure: freezed == saveFailure
            ? _self.saveFailure
            : saveFailure // ignore: cast_nullable_to_non_nullable
                  as GroupEditFailure?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [EditGroupState].
extension EditGroupStatePatterns on EditGroupState {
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
    TResult Function(_EditGroupState value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _EditGroupState() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_EditGroupState value) $default) {
    final _that = this;
    switch (_that) {
      case _EditGroupState():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_EditGroupState value)? $default) {
    final _that = this;
    switch (_that) {
      case _EditGroupState() when $default != null:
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
      EditGroupStatus status,
      HomeGroup? group,
      String name,
      String emoji,
      List<EditParticipant> participants,
      Set<int>? participantKeysWithHistory,
      int? adminId,
      bool showFieldErrors,
      GroupEditFailure? saveFailure,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _EditGroupState() when $default != null:
        return $default(
          _that.status,
          _that.group,
          _that.name,
          _that.emoji,
          _that.participants,
          _that.participantKeysWithHistory,
          _that.adminId,
          _that.showFieldErrors,
          _that.saveFailure,
        );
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
      EditGroupStatus status,
      HomeGroup? group,
      String name,
      String emoji,
      List<EditParticipant> participants,
      Set<int>? participantKeysWithHistory,
      int? adminId,
      bool showFieldErrors,
      GroupEditFailure? saveFailure,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _EditGroupState():
        return $default(
          _that.status,
          _that.group,
          _that.name,
          _that.emoji,
          _that.participants,
          _that.participantKeysWithHistory,
          _that.adminId,
          _that.showFieldErrors,
          _that.saveFailure,
        );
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
      EditGroupStatus status,
      HomeGroup? group,
      String name,
      String emoji,
      List<EditParticipant> participants,
      Set<int>? participantKeysWithHistory,
      int? adminId,
      bool showFieldErrors,
      GroupEditFailure? saveFailure,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _EditGroupState() when $default != null:
        return $default(
          _that.status,
          _that.group,
          _that.name,
          _that.emoji,
          _that.participants,
          _that.participantKeysWithHistory,
          _that.adminId,
          _that.showFieldErrors,
          _that.saveFailure,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc

class _EditGroupState extends EditGroupState {
  const _EditGroupState({
    this.status = EditGroupStatus.loading,
    this.group,
    this.name = '',
    this.emoji = '',
    this.participants = const <EditParticipant>[],
    this.participantKeysWithHistory,
    this.adminId,
    this.showFieldErrors = false,
    this.saveFailure,
  }) : super._();

  @override
  @JsonKey()
  final EditGroupStatus status;
  @override
  final HomeGroup? group;
  @override
  @JsonKey()
  final String name;
  @override
  @JsonKey()
  final String emoji;
  @override
  @JsonKey()
  final List<EditParticipant> participants;
  @override
  final Set<int>? participantKeysWithHistory;
  @override
  final int? adminId;
  @override
  @JsonKey()
  final bool showFieldErrors;
  @override
  final GroupEditFailure? saveFailure;

  /// Create a copy of EditGroupState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$EditGroupStateCopyWith<_EditGroupState> get copyWith =>
      __$EditGroupStateCopyWithImpl<_EditGroupState>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _EditGroupState &&
            (identical(other.status, status) || other.status == status) &&
            (identical(other.group, group) || other.group == group) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.emoji, emoji) || other.emoji == emoji) &&
            const DeepCollectionEquality().equals(other.participants, participants) &&
            const DeepCollectionEquality().equals(other.participantKeysWithHistory, participantKeysWithHistory) &&
            (identical(other.adminId, adminId) || other.adminId == adminId) &&
            (identical(other.showFieldErrors, showFieldErrors) || other.showFieldErrors == showFieldErrors) &&
            (identical(other.saveFailure, saveFailure) || other.saveFailure == saveFailure));
  }

  @override
  int get hashCode => Object.hash(
    runtimeType,
    status,
    group,
    name,
    emoji,
    const DeepCollectionEquality().hash(participants),
    const DeepCollectionEquality().hash(participantKeysWithHistory),
    adminId,
    showFieldErrors,
    saveFailure,
  );
}

/// @nodoc
abstract mixin class _$EditGroupStateCopyWith<$Res> implements $EditGroupStateCopyWith<$Res> {
  factory _$EditGroupStateCopyWith(_EditGroupState value, $Res Function(_EditGroupState) _then) =
      __$EditGroupStateCopyWithImpl;
  @override
  @useResult
  $Res call({
    EditGroupStatus status,
    HomeGroup? group,
    String name,
    String emoji,
    List<EditParticipant> participants,
    Set<int>? participantKeysWithHistory,
    int? adminId,
    bool showFieldErrors,
    GroupEditFailure? saveFailure,
  });
}

/// @nodoc
class __$EditGroupStateCopyWithImpl<$Res> implements _$EditGroupStateCopyWith<$Res> {
  __$EditGroupStateCopyWithImpl(this._self, this._then);

  final _EditGroupState _self;
  final $Res Function(_EditGroupState) _then;

  /// Create a copy of EditGroupState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? status = null,
    Object? group = freezed,
    Object? name = null,
    Object? emoji = null,
    Object? participants = null,
    Object? participantKeysWithHistory = freezed,
    Object? adminId = freezed,
    Object? showFieldErrors = null,
    Object? saveFailure = freezed,
  }) {
    return _then(
      _EditGroupState(
        status: null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as EditGroupStatus,
        group: freezed == group
            ? _self.group
            : group // ignore: cast_nullable_to_non_nullable
                  as HomeGroup?,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        emoji: null == emoji
            ? _self.emoji
            : emoji // ignore: cast_nullable_to_non_nullable
                  as String,
        participants: null == participants
            ? _self.participants
            : participants // ignore: cast_nullable_to_non_nullable
                  as List<EditParticipant>,
        participantKeysWithHistory: freezed == participantKeysWithHistory
            ? _self.participantKeysWithHistory
            : participantKeysWithHistory // ignore: cast_nullable_to_non_nullable
                  as Set<int>?,
        adminId: freezed == adminId
            ? _self.adminId
            : adminId // ignore: cast_nullable_to_non_nullable
                  as int?,
        showFieldErrors: null == showFieldErrors
            ? _self.showFieldErrors
            : showFieldErrors // ignore: cast_nullable_to_non_nullable
                  as bool,
        saveFailure: freezed == saveFailure
            ? _self.saveFailure
            : saveFailure // ignore: cast_nullable_to_non_nullable
                  as GroupEditFailure?,
      ),
    );
  }
}
