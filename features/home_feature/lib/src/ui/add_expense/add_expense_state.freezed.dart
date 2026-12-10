// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'add_expense_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AddExpenseState {
  DateTime get date;
  AddExpenseStatus get status;
  HomeGroup? get group;
  String get title;
  String get categoryEmoji;
  String get amount;
  int? get payerIndex;
  Set<int> get splitIndices;
  Set<ExpenseField> get errors;
  bool get saveFailed;

  /// Create a copy of AddExpenseState
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AddExpenseStateCopyWith<AddExpenseState> get copyWith =>
      _$AddExpenseStateCopyWithImpl<AddExpenseState>(this as AddExpenseState, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AddExpenseState &&
            (identical(other.date, date) || other.date == date) &&
            (identical(other.status, status) || other.status == status) &&
            (identical(other.group, group) || other.group == group) &&
            (identical(other.title, title) || other.title == title) &&
            (identical(other.categoryEmoji, categoryEmoji) || other.categoryEmoji == categoryEmoji) &&
            (identical(other.amount, amount) || other.amount == amount) &&
            (identical(other.payerIndex, payerIndex) || other.payerIndex == payerIndex) &&
            const DeepCollectionEquality().equals(other.splitIndices, splitIndices) &&
            const DeepCollectionEquality().equals(other.errors, errors) &&
            (identical(other.saveFailed, saveFailed) || other.saveFailed == saveFailed));
  }

  @override
  int get hashCode => Object.hash(
    runtimeType,
    date,
    status,
    group,
    title,
    categoryEmoji,
    amount,
    payerIndex,
    const DeepCollectionEquality().hash(splitIndices),
    const DeepCollectionEquality().hash(errors),
    saveFailed,
  );
}

/// @nodoc
abstract mixin class $AddExpenseStateCopyWith<$Res> {
  factory $AddExpenseStateCopyWith(AddExpenseState value, $Res Function(AddExpenseState) _then) =
      _$AddExpenseStateCopyWithImpl;
  @useResult
  $Res call({
    DateTime date,
    AddExpenseStatus status,
    HomeGroup? group,
    String title,
    String categoryEmoji,
    String amount,
    int? payerIndex,
    Set<int> splitIndices,
    Set<ExpenseField> errors,
    bool saveFailed,
  });
}

/// @nodoc
class _$AddExpenseStateCopyWithImpl<$Res> implements $AddExpenseStateCopyWith<$Res> {
  _$AddExpenseStateCopyWithImpl(this._self, this._then);

  final AddExpenseState _self;
  final $Res Function(AddExpenseState) _then;

  /// Create a copy of AddExpenseState
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? date = null,
    Object? status = null,
    Object? group = freezed,
    Object? title = null,
    Object? categoryEmoji = null,
    Object? amount = null,
    Object? payerIndex = freezed,
    Object? splitIndices = null,
    Object? errors = null,
    Object? saveFailed = null,
  }) {
    return _then(
      _self.copyWith(
        date: null == date
            ? _self.date
            : date // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        status: null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as AddExpenseStatus,
        group: freezed == group
            ? _self.group
            : group // ignore: cast_nullable_to_non_nullable
                  as HomeGroup?,
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        categoryEmoji: null == categoryEmoji
            ? _self.categoryEmoji
            : categoryEmoji // ignore: cast_nullable_to_non_nullable
                  as String,
        amount: null == amount
            ? _self.amount
            : amount // ignore: cast_nullable_to_non_nullable
                  as String,
        payerIndex: freezed == payerIndex
            ? _self.payerIndex
            : payerIndex // ignore: cast_nullable_to_non_nullable
                  as int?,
        splitIndices: null == splitIndices
            ? _self.splitIndices
            : splitIndices // ignore: cast_nullable_to_non_nullable
                  as Set<int>,
        errors: null == errors
            ? _self.errors
            : errors // ignore: cast_nullable_to_non_nullable
                  as Set<ExpenseField>,
        saveFailed: null == saveFailed
            ? _self.saveFailed
            : saveFailed // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AddExpenseState].
extension AddExpenseStatePatterns on AddExpenseState {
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
    TResult Function(_AddExpenseState value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AddExpenseState() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AddExpenseState value) $default) {
    final _that = this;
    switch (_that) {
      case _AddExpenseState():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AddExpenseState value)? $default) {
    final _that = this;
    switch (_that) {
      case _AddExpenseState() when $default != null:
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
      DateTime date,
      AddExpenseStatus status,
      HomeGroup? group,
      String title,
      String categoryEmoji,
      String amount,
      int? payerIndex,
      Set<int> splitIndices,
      Set<ExpenseField> errors,
      bool saveFailed,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AddExpenseState() when $default != null:
        return $default(
          _that.date,
          _that.status,
          _that.group,
          _that.title,
          _that.categoryEmoji,
          _that.amount,
          _that.payerIndex,
          _that.splitIndices,
          _that.errors,
          _that.saveFailed,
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
      DateTime date,
      AddExpenseStatus status,
      HomeGroup? group,
      String title,
      String categoryEmoji,
      String amount,
      int? payerIndex,
      Set<int> splitIndices,
      Set<ExpenseField> errors,
      bool saveFailed,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AddExpenseState():
        return $default(
          _that.date,
          _that.status,
          _that.group,
          _that.title,
          _that.categoryEmoji,
          _that.amount,
          _that.payerIndex,
          _that.splitIndices,
          _that.errors,
          _that.saveFailed,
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
      DateTime date,
      AddExpenseStatus status,
      HomeGroup? group,
      String title,
      String categoryEmoji,
      String amount,
      int? payerIndex,
      Set<int> splitIndices,
      Set<ExpenseField> errors,
      bool saveFailed,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AddExpenseState() when $default != null:
        return $default(
          _that.date,
          _that.status,
          _that.group,
          _that.title,
          _that.categoryEmoji,
          _that.amount,
          _that.payerIndex,
          _that.splitIndices,
          _that.errors,
          _that.saveFailed,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc

class _AddExpenseState extends AddExpenseState {
  const _AddExpenseState({
    required this.date,
    this.status = AddExpenseStatus.loading,
    this.group,
    this.title = '',
    this.categoryEmoji = '🧾',
    this.amount = '',
    this.payerIndex,
    this.splitIndices = const <int>{},
    this.errors = const <ExpenseField>{},
    this.saveFailed = false,
  }) : super._();

  @override
  final DateTime date;
  @override
  @JsonKey()
  final AddExpenseStatus status;
  @override
  final HomeGroup? group;
  @override
  @JsonKey()
  final String title;
  @override
  @JsonKey()
  final String categoryEmoji;
  @override
  @JsonKey()
  final String amount;
  @override
  final int? payerIndex;
  @override
  @JsonKey()
  final Set<int> splitIndices;
  @override
  @JsonKey()
  final Set<ExpenseField> errors;
  @override
  @JsonKey()
  final bool saveFailed;

  /// Create a copy of AddExpenseState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AddExpenseStateCopyWith<_AddExpenseState> get copyWith =>
      __$AddExpenseStateCopyWithImpl<_AddExpenseState>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AddExpenseState &&
            (identical(other.date, date) || other.date == date) &&
            (identical(other.status, status) || other.status == status) &&
            (identical(other.group, group) || other.group == group) &&
            (identical(other.title, title) || other.title == title) &&
            (identical(other.categoryEmoji, categoryEmoji) || other.categoryEmoji == categoryEmoji) &&
            (identical(other.amount, amount) || other.amount == amount) &&
            (identical(other.payerIndex, payerIndex) || other.payerIndex == payerIndex) &&
            const DeepCollectionEquality().equals(other.splitIndices, splitIndices) &&
            const DeepCollectionEquality().equals(other.errors, errors) &&
            (identical(other.saveFailed, saveFailed) || other.saveFailed == saveFailed));
  }

  @override
  int get hashCode => Object.hash(
    runtimeType,
    date,
    status,
    group,
    title,
    categoryEmoji,
    amount,
    payerIndex,
    const DeepCollectionEquality().hash(splitIndices),
    const DeepCollectionEquality().hash(errors),
    saveFailed,
  );
}

/// @nodoc
abstract mixin class _$AddExpenseStateCopyWith<$Res> implements $AddExpenseStateCopyWith<$Res> {
  factory _$AddExpenseStateCopyWith(_AddExpenseState value, $Res Function(_AddExpenseState) _then) =
      __$AddExpenseStateCopyWithImpl;
  @override
  @useResult
  $Res call({
    DateTime date,
    AddExpenseStatus status,
    HomeGroup? group,
    String title,
    String categoryEmoji,
    String amount,
    int? payerIndex,
    Set<int> splitIndices,
    Set<ExpenseField> errors,
    bool saveFailed,
  });
}

/// @nodoc
class __$AddExpenseStateCopyWithImpl<$Res> implements _$AddExpenseStateCopyWith<$Res> {
  __$AddExpenseStateCopyWithImpl(this._self, this._then);

  final _AddExpenseState _self;
  final $Res Function(_AddExpenseState) _then;

  /// Create a copy of AddExpenseState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? date = null,
    Object? status = null,
    Object? group = freezed,
    Object? title = null,
    Object? categoryEmoji = null,
    Object? amount = null,
    Object? payerIndex = freezed,
    Object? splitIndices = null,
    Object? errors = null,
    Object? saveFailed = null,
  }) {
    return _then(
      _AddExpenseState(
        date: null == date
            ? _self.date
            : date // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        status: null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as AddExpenseStatus,
        group: freezed == group
            ? _self.group
            : group // ignore: cast_nullable_to_non_nullable
                  as HomeGroup?,
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        categoryEmoji: null == categoryEmoji
            ? _self.categoryEmoji
            : categoryEmoji // ignore: cast_nullable_to_non_nullable
                  as String,
        amount: null == amount
            ? _self.amount
            : amount // ignore: cast_nullable_to_non_nullable
                  as String,
        payerIndex: freezed == payerIndex
            ? _self.payerIndex
            : payerIndex // ignore: cast_nullable_to_non_nullable
                  as int?,
        splitIndices: null == splitIndices
            ? _self.splitIndices
            : splitIndices // ignore: cast_nullable_to_non_nullable
                  as Set<int>,
        errors: null == errors
            ? _self.errors
            : errors // ignore: cast_nullable_to_non_nullable
                  as Set<ExpenseField>,
        saveFailed: null == saveFailed
            ? _self.saveFailed
            : saveFailed // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}
