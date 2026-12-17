//// Structured error handling with contextual call stacks on top of `Result`.
////
//// `Try(error)` wraps a domain error alongside a list of context messages
//// (`stack`) pushed as the error bubbles up through layers of your
//// application, making it easy to inspect and format the full failure trail.
////
//// ## Example
////
//// Parsing a service port from a config map while attaching context at each
//// layer with `try.new`, `try.with_context`, `try.context`, and
//// `try.print_line`:
////
//// ```gleam
//// import gleam/dict.{type Dict}
//// import gleam/int
//// import gleam/result
//// import gbr/shared/try.{type Try}
////
//// fn parse_port(raw: String) -> Result(Int, Try(String)) {
////   use <- try.with_context("parsing port")
////   int.parse(raw)
////   |> result.replace_error("invalid integer: " <> raw)
////   |> try.new()
//// }
////
//// fn load_port(env: Dict(String, String)) -> Result(Int, Try(String)) {
////   use <- try.with_context("loading server config")
////   let lookup =
////     dict.get(env, "PORT")
////     |> result.replace_error("missing PORT")
////     |> try.context_result("reading env")
////
////   use raw <- result.try(lookup)
////   parse_port(raw)
//// }
////
//// pub fn main() {
////   let env = dict.from_list([#("PORT", "abc")])
////   case load_port(env) {
////     Ok(port) -> int.to_string(port)
////     Error(err) -> try.print_line(err, fn(e) { e })
////     // -> "invalid integer: abc < parsing port < loading server config"
////   }
//// }
//// ```

import gleam/list
import gleam/result
import gleam/string

/// An opaque error container that pairs an underlying `error` value with an
/// ordered stack of contextual descriptions.
pub opaque type Try(error) {
  Try(error: Wrapper(error), stack: Stack)
}

type Stack =
  List(String)

type Wrapper(error) =
  error

type ResultTry(t, error) =
  Result(t, Try(error))

/// Lifts a standard `Result(t, error)` into `Result(t, Try(error))` with an
/// empty context stack when it is `Error`.
pub fn new(from result: Result(t, error)) -> ResultTry(t, error) {
  case result {
    Ok(t) -> Ok(t)
    Error(_) -> result.map_error(result, Try(error: _, stack: []))
  }
}

/// Extracts the underlying `Result(t, error)`, discarding the `Try` context
/// stack.
pub fn unwrap(in try: ResultTry(t, error)) -> Result(t, error) {
  case try {
    Ok(t) -> Ok(t)
    Error(_) -> result.map_error(try, try_unwrap)
  }
}

/// Transforms the underlying error inside `Try` using `mapper` while
/// preserving its accumulated context stack.
pub fn map_error(
  in try: ResultTry(t, error),
  map mapper: fn(error) -> error_map,
) -> ResultTry(t, error_map) {
  result.map_error(try, try_map_error(_, mapper))
}

/// Transforms the `Ok` value of a `Result(t, Try(error))` using `parser`,
/// leaving any `Error(Try(error))` untouched.
pub fn map(
  in try: ResultTry(t, error),
  map parser: fn(t) -> c,
) -> ResultTry(c, error) {
  result.map(try, parser)
}

/// Unwraps `try`, passes the raw `Result` through `parser`, and re-wraps any
/// resulting error in `Try` while recording `describe(e)` onto the stack.
pub fn wrap(
  in try: ResultTry(t, error),
  map parser: fn(Result(t, error)) -> Result(a, b),
  like describe: fn(Try(error)) -> String,
) -> ResultTry(a, b) {
  let stack = case try {
    Ok(_) -> []
    Error(e) -> [describe(e), ..e.stack]
  }

  try
  |> unwrap()
  |> parser()
  |> new()
  |> result.map_error(fn(t) { Try(error: t.error, stack: stack) })
}

/// Creates from result with context.
pub fn context_result(in result, error error_context) {
  new(result) |> context(error_context)
}

/// Runs `next()` and appends `error_context` to the error stack if it fails;
/// designed for `use <- try.with_context("...")` blocks.
pub fn with_context(error_context: String, next) {
  next() |> context(error_context)
}

/// Appends a `context` message to the error stack of `try` when it is `Error`,
/// leaving `Ok` values unchanged.
pub fn context(in try: ResultTry(t, error), with context: String) {
  let add = fn(error) { stack_add(error, context) }
  result.map_error(try, add)
}

/// Formats `try` and its context stack as a single line separated by `" < "`,
/// using `describe` to render the root error.
pub fn print_line(
  try: Try(error),
  like describe: fn(error) -> String,
) -> String {
  pretty_print_with_joins(try, " < ", " < ", describe)
}

/// Formats `try` and its context stack across multiple indented lines under a
/// `stack:` section, using `describe` to render the root error.
pub fn print(in try: Try(error), like describe: fn(error) -> String) -> String {
  pretty_print_with_joins(try, "\n\nstack:\n  ", "\n  ", describe)
}

// --- Internal

fn pretty_print_with_joins(
  try,
  join_current: String,
  join_stack: String,
  to_s: fn(err) -> String,
) -> String {
  let current = to_s(try_unwrap(try))

  let stack =
    join_current
    <> try.stack
    |> stack_to_lines
    |> string.join(join_stack)

  let stack = case try.stack {
    [] -> ""
    _ -> stack
  }

  current <> stack
}

fn try_map_error(try, mapper) {
  Try(..try, error: mapper(try.error))
}

fn try_unwrap(try: Try(error)) {
  try.error
}

fn stack_to_lines(stack: Stack) -> List(String) {
  stack |> list.reverse
}

fn stack_add(error, context) {
  Try(..error, stack: [context, ..error.stack])
}
