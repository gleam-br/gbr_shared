//// GBR: Shared Either Monad

import gleam/list
import gleam/option.{type Option, None, Some}

/// Monad representing a Left or Right
pub opaque type Either(left, right) {
  /// left
  Left(value: left)
  /// right
  Right(value: right)
}

/// Returns True if the supplied value is a Left
///```gleam
///  assert either.is_left(either.Left(1))
///```
pub fn is_left(either: Either(left, right)) -> Bool {
  !is_right(either)
}

/// Returns True if the supplied value is a Right
///```gleam
///  assert either.is_right(either.Right(1))
///```
pub fn is_right(either: Either(left, right)) -> Bool {
  case either {
    Left(_) -> False
    Right(_) -> True
  }
}

/// Get the value of a Left or None
///```gleam
///  let assert option.Some(1) = either.get_left(either.Left(1))
///```
pub fn get_left(either: Either(left, right)) -> Option(left) {
  case either {
    Left(val) -> Some(val)
    Right(_) -> None
  }
}

/// Get the value of a Right or None
///```gleam
///  let assert option.Some(1) = either.get_right(either.Right(1))
///```
pub fn get_right(either: Either(left, right)) -> Option(right) {
  case either {
    Right(val) -> Some(val)
    Left(_) -> None
  }
}

/// Alias for get_right
/// Get the value of a Right or None
///```gleam
///  let assert option.Some(1) = either.get(either.Right(1))
///  let assert option.None = either.get(either.Left(1))
///```
pub const get = get_right

/// Get the value of a Left or default
///```gleam
///  assert either.get_left_with_default(either.Left(1), -1) == 1
///  assert either.get_left_with_default(either.Right(1), -1) == -1
///```
pub fn get_left_with_default(
  either: Either(left, right),
  default: left,
) -> left {
  either |> get_left() |> option.unwrap(default)
}

/// Get the value of a Right or default
///```gleam
///  assert either.get_right_with_default(either.Right(1), -1) == 1
///  assert either.get_right_with_default(either.Left(1), -1) == -1
///```
pub fn get_right_with_default(
  either: Either(left, right),
  default: right,
) -> right {
  either |> get_right() |> option.unwrap(default)
}

/// Alias for get_right_with_default
///```gleam
///  assert either.get_with_default(either.Right(1), -1) == either.get_right_with_default(either.Right(1), -1)
///  assert either.get_with_default(either.Left(1), -1) == either.get_right_with_default(either.Left(1), -1)
///```
pub const get_with_default = get_right_with_default

/// Apply a function to the Left or preserve the Right
///```gleam
///  let assert either.Left(2) = either.map_left(either.Left(1), int.add(_, 1))
///  let assert either.Right(1) = either.map_left(either.Right(1), int.add(_, 1))
///```
pub fn map_left(
  either: Either(left, right),
  func: fn(left) -> new,
) -> Either(new, right) {
  case either {
    Left(l) -> Left(func(l))
    Right(r) -> Right(r)
  }
}

/// Apply a function to the Right or preserve the Left
///```gleam
///  let assert either.Left(1) = either.map_right(either.Left(1), int.add(_, 1))
///  let assert either.Right(2) = either.map_right(either.Right(1), int.add(_, 1))
///```
pub fn map_right(
  either: Either(left, right),
  func: fn(right) -> new,
) -> Either(left, new) {
  case either {
    Right(r) -> Right(func(r))
    Left(l) -> Left(l)
  }
}

/// Alias for map_right
///```gleam
///  let assert either.Left(1) = either.map(either.Left(1), int.add(_, 1))
///  let assert either.Right(2) = either.map(either.Right(1), int.add(_, 1))
///```
pub const map = map_right

/// Map either potential value
///```gleam
///  let assert either.Left(2) = either.full_map(either.Left(1), int.add(_, 1), int.add(_, 1))
///  let assert either.Right(2) = either.full_map(either.Right(1), int.add(_, 1), int.add(_, 1))
///```
pub fn map_both(
  either: Either(left, right),
  left_func: fn(left) -> new_left,
  right_func: fn(right) -> new_right,
) -> Either(new_left, new_right) {
  either |> map_left(left_func) |> map_right(right_func)
}

/// Flatten a nested Left
///```gleam
///  let assert either.Left(1) = either.flatten_left(either.Left(either.Left(1)))
///```
pub fn flatten_left(
  either: Either(Either(left, right), right),
) -> Either(left, right) {
  case either {
    Left(inner) -> inner
    Right(r) -> Right(r)
  }
}

/// Flatten a nested Right
///```gleam
///  let assert either.Right(1) = either.flatten_right(either.Right(either.Right(1)))
///```
pub fn flatten_right(
  either: Either(left, Either(left, right)),
) -> Either(left, right) {
  case either {
    Right(inner) -> inner
    Left(l) -> Left(l)
  }
}

/// Alias for flatten_right
///```gleam
///  let assert either.Right(1) = either.flatten_right(either.Right(either.Right(1)))
///```
pub const flatten = flatten_right

/// Flatten both
///```gleam
///  let assert either.Left(1) = either.flatten_both(either.Left(either.Left(1)))
///  let assert either.Right(1) = either.flatten_both(either.Right(either.Right(1)))
///```
pub fn flatten_both(
  either: Either(Either(left, right), Either(left, right)),
) -> Either(left, right) {
  case either {
    Right(inner) -> inner
    Left(inner) -> inner
  }
}

/// Map and flatten a Left
///```gleam
///  let assert either.Left(2) =
///      either.Left(1)
///      |> either.flat_map_left(fn(x) { either.Left(x + 1) })
///```
pub fn flat_map_left(
  either: Either(left, right),
  func: fn(left) -> Either(left_prime, right),
) -> Either(left_prime, right) {
  either |> map_left(func) |> flatten_left
}

/// Map and flatten a Right
///```gleam
///  let assert either.Right(2) =
///      either.Right(1)
///      |> either.flat_map_right(fn(x) { either.Right(x + 1) })
///```
pub fn flat_map_right(
  either: Either(left, right),
  func: fn(right) -> Either(left, right_prime),
) -> Either(left, right_prime) {
  either |> map_right(func) |> flatten_right
}

/// Alias for flat_map_right
///```gleam
///  let assert either.Right(2) =
///      either.Right(1)
///      |> either.flat_map(fn(x) { either.Right(x + 1) })
///```
pub const flat_map = flat_map_right

/// flat_map either potential value
///```gleam
///  let assert either.Left(2) =
///      either.Left(1)
///      |> either.full_flat_map(fn(x) { either.Left(x + 1) }, fn(x) { either.Right(x * 3) })
///```
///```gleam
///  let assert either.Right(3) =
///      either.Right(1)
///      |> either.full_flat_map(fn(x) { either.Left(x + 1) }, fn(x) { either.Right(x * 3) })
///```
pub fn flat_map_both(
  either: Either(left, right),
  left_func: fn(left) -> Either(left_prime, right_prime),
  right_func: fn(right) -> Either(left_prime, right_prime),
) -> Either(left_prime, right_prime) {
  either
  |> map_left(left_func)
  |> map_right(right_func)
  |> flatten_both
}

/// Convert a Left to a Right and vice versa
///```gleam
///  let assert either.Right(1) = either.swap(either.Left(1))
///```
pub fn swap(either: Either(left, right)) -> Either(right, left) {
  case either {
    Right(r) -> Left(r)
    Left(l) -> Right(l)
  }
}

/// Convert a Result to an Either, mapping Ok to Left and Error to Right
///```gleam
///  let assert either.Left(1) = either.from_result(Ok(1))
///  let assert either.Right(1) = either.from_result(Error(1))
///```
pub fn from_result(result: Result(left, right)) -> Either(left, right) {
  case result {
    Ok(l) -> Left(l)
    Error(r) -> Right(r)
  }
}

/// Group consecutive Left-elements of a List(Either) into sublists,
/// Converting a List(Either(left, right)) to a List(Either(List(left), right))
///
/// ### Example
///
/// group_left([
///   Left(1), Left(5), Left(4), Right("a"), Right("b"), Left(6), Right("c")
/// ])
/// // -> [
/// //    Left([1, 5, 4]), Right("a"), Left([]), Right("b"), Left([6]),
/// //    Right("c"), Left([])
/// // ]
pub fn group_left(
  vals: List(Either(left, right)),
) -> List(Either(List(left), right)) {
  group_left_acc([], [], vals)
}

/// Group consecutive Left-elements of a List(Either) into sublists,
/// Converting a List(Either(left, right)) to a List(Either(List(left), right)),
/// While discarding empty lists
///
/// ### Example
///
/// group_left([
///   Left(1), Left(5), Left(4), Right("a"), Right("b"), Left(6), Right("c")
/// ])
/// // -> [Left([1, 5, 4]), Right("a"), Right("b"), Left([6]), Right("c")]
pub fn nonempty_group_left(
  vals: List(Either(left, right)),
) -> List(Either(List(left), right)) {
  use val <- list.filter(group_left_acc([], [], vals))
  case val {
    Left(y) -> !{ list.is_empty(y) }
    Right(_) -> True
  }
}

/// Group consecutive Right-elements of a List(Either) into sublists,
/// Converting a List(Either(left, right)) to a List(Either(left, List(right)))
///
/// ### Example
///
/// group_right([
///   Left(1), Left(5), Left(4), Right("a"), Right("b"), Left(6), Right("c")
/// ])
/// // -> [
/// //    Right([]), Left(1), Left(5), Left(4), Right(["a", "b"]),
/// //    Left(6), Right(["c"])
/// // ]
pub fn group_right(
  vals: List(Either(left, right)),
) -> List(Either(left, List(right))) {
  group_right_acc([], [], vals)
}

/// Group consecutive Right-elements of a List(Either) into sublists,
/// Converting a List(Either(left, right)) to a List(Either(left, List(right))),
/// While discarding empty lists
///
/// ### Example
///
/// group_right([
///   Left(1), Left(5), Left(4), Right("a"), Right("b"), Left(6), Right("c")
/// ])
/// // -> [
/// //    Left(1), Left(5), Left(4), Right(["a", "b"]), Left(6),
/// //    Right(["c"])
/// // ]
pub fn nonempty_group_right(
  vals: List(Either(left, right)),
) -> List(Either(left, List(right))) {
  use val <- list.filter(group_right_acc([], [], vals))
  case val {
    Left(_) -> True
    Right(y) -> !{ list.is_empty(y) }
  }
}

/// Maps an Either(left, right) value to a value of a third type by applying
/// separate Left and Right mappers that both map to the third type.
pub fn resolve(
  val: Either(left, right),
  left_map: fn(left) -> new,
  right_map: fn(right) -> new,
) -> new {
  case val {
    Left(left) -> left_map(left)
    Right(right) -> right_map(right)
  }
}

/// A shorthand to list.map either.resolve
pub fn map_resolve(
  vals: List(Either(left, right)),
  left_map: fn(left) -> new,
  right_map: fn(right) -> new,
) -> List(new) {
  use val <- list.map(vals)
  resolve(val, left_map, right_map)
}

/// Constructs an Either from a value and a Bool by wrapping the value with Left
/// if the Bool is False, Right if the Bool is True.
pub fn from_bool(val: a, bool: Bool) -> Either(a, a) {
  case bool {
    False -> Left(val)
    True -> Right(val)
  }
}

/// Constructs an Either from a value val : a and a condition fn(a) -> Bool,
/// wrapping the value with Left or Right according to whether the condition
/// evaluates to False or True, respectively, at the value.
pub fn from_condition(val: a, condition: fn(a) -> Bool) -> Either(a, a) {
  from_bool(val, condition(val))
}

/// Shorthand to list.map either.from_condition over a list of values,
/// creating a List(Either(a, a)) from a List(a) via a
/// - condition: fn(a) -> Bool
pub fn map_from_condition(
  vals: List(a),
  condition: fn(a) -> Bool,
) -> List(Either(a, a)) {
  use val <- list.map(vals)
  from_condition(val, condition)
}

// --- Internal

fn group_left_acc(
  already_packaged: List(Either(List(left), right)),
  under_construction: List(left),
  upcoming: List(Either(left, right)),
) -> List(Either(List(left), right)) {
  case upcoming {
    [] ->
      [under_construction |> list.reverse |> Left, ..already_packaged]
      |> list.reverse

    [Left(left), ..rest] ->
      group_left_acc(already_packaged, [left, ..under_construction], rest)

    [Right(right), ..rest] ->
      group_left_acc(
        [
          Right(right),
          under_construction |> list.reverse |> Left,
          ..already_packaged
        ],
        [],
        rest,
      )
  }
}

fn group_right_acc(
  already_packaged: List(Either(left, List(right))),
  under_construction: List(right),
  upcoming: List(Either(left, right)),
) -> List(Either(left, List(right))) {
  case upcoming {
    [] ->
      [under_construction |> list.reverse |> Right, ..already_packaged]
      |> list.reverse

    [Right(right), ..rest] ->
      group_right_acc(already_packaged, [right, ..under_construction], rest)

    [Left(left), ..rest] ->
      group_right_acc(
        [
          Left(left),
          under_construction |> list.reverse |> Right,
          ..already_packaged
        ],
        [],
        rest,
      )
  }
}
