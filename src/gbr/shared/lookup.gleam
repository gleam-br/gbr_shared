//// Deferred reference resolution using a continuation-based state machine.
////
//// `Lookup(t)` separates pure traversal or transformation logic from how
//// external references (`ref`) are actually resolved. A computation either
//// finishes with `Done(value)` or suspends with `Lookup(ref, next)` until an
//// external driver resolves `ref` into `#(Option(String), String)` (optional
//// module and resolved name) and feeds it back to `next`.
////
//// ## Example
////
//// Resolving schema `$ref` targets into Gleam field types while collecting
//// required module imports with `lookup.map_fold` and `lookup.then`:
////
//// ```gleam
//// import gleam/dict.{type Dict}
//// import gleam/option.{type Option, None, Some}
//// import gleam/result
//// import gbr/shared/lookup.{type Lookup, Done, Lookup}
////
//// fn resolve_ref(ref: String) -> Lookup(#(Option(String), String)) {
////   Lookup(ref, fn(mod, name) { Done(#(mod, name)) })
//// }
////
//// fn resolve_fields(
////   fields: List(#(String, String)),
//// ) -> Lookup(#(List(String), List(#(String, String)))) {
////   lookup.map_fold(fields, [], fn(imports, field) {
////     let #(field_name, ref) = field
////     use #(mod, type_name) <- lookup.then(resolve_ref(ref))
////     let imports = case mod {
////       Some(m) -> [m, ..imports]
////       None -> imports
////     }
////     Done(#(imports, #(field_name, type_name)))
////   })
//// }
////
//// fn run(
////   step: Lookup(t),
////   registry: Dict(String, #(Option(String), String)),
//// ) -> t {
////   case step {
////     Done(value) -> value
////     Lookup(ref, next) -> {
////       let #(mod, name) =
////         dict.get(registry, ref)
////         |> result.unwrap(#(None, ref))
////       run(next(mod, name), registry)
////     }
////   }
//// }
////
//// pub fn main() {
////   let registry =
////     dict.from_list([
////       #("#/User", #(Some("domain/user"), "User")),
////       #("#/Money", #(None, "Int")),
////     ])
////   let fields = [#("owner", "#/User"), #("total", "#/Money")]
////
////   run(resolve_fields(fields), registry)
////   // -> #(["domain/user"], [#("owner", "User"), #("total", "Int")])
//// }
//// ```

import gleam/list
import gleam/option.{type Option}

/// Represents a computation that may suspend to resolve external references.
///
/// - `Lookup(ref, next)`: suspends asking the driver to resolve `ref` and pass
///   `(module, name)` into `next` to continue.
/// - `Done(value)`: completes the computation with `value`.
pub type Lookup(t) {
  Lookup(ref: String, next: fn(Option(String), String) -> Lookup(t))
  Done(t)
}

/// Chains a `Lookup` with a function `next` that receives the resolved value
/// and produces the subsequent `Lookup` step (monadic bind).
pub fn then(lookup: Lookup(t), next: fn(t) -> Lookup(u)) -> Lookup(u) {
  case lookup {
    Lookup(ref, inner) ->
      Lookup(ref, fn(mod, name) { then(inner(mod, name), next) })
    Done(value) -> next(value)
  }
}

/// Evaluates a list of `Lookup` computations in order and collects all
/// resolved values into `Lookup(List(t))`.
pub fn sequence(lookups: List(Lookup(t))) -> Lookup(List(t)) {
  do_seq(lookups, [])
}

/// Folds over `items` from left to right starting at `initial`, allowing each
/// step `func` to suspend via `Lookup`.
pub fn fold(
  items: List(t),
  initial: a,
  func: fn(a, t) -> Lookup(a),
) -> Lookup(a) {
  case items {
    [] -> Done(initial)
    [next, ..rest] -> {
      use acc <- then(func(initial, next))
      fold(rest, acc, func)
    }
  }
}

/// Maps and folds over `items` while threading state `initial`, allowing each
/// step `func` to suspend via `Lookup` and preserving output order.
pub fn map_fold(
  items: List(t),
  initial: a,
  func: fn(a, t) -> Lookup(#(a, b)),
) -> Lookup(#(a, List(b))) {
  use #(inner, buffer) <- then(
    fold(items, #(initial, []), fn(acc, item) {
      let #(inner, buffer) = acc
      use #(inner, next) <- then(func(inner, item))
      Done(#(inner, [next, ..buffer]))
    }),
  )
  Done(#(inner, list.reverse(buffer)))
}

// --- Internal

fn do_seq(lookups, acc) {
  case lookups {
    [] -> Done(list.reverse(acc))
    [Done(value), ..rest] -> do_seq(rest, [value, ..acc])
    [Lookup(ref, inner), ..rest] ->
      Lookup(ref, fn(mod, name) { do_seq([inner(mod, name), ..rest], acc) })
  }
}
