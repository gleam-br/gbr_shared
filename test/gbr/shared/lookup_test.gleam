//// Unit tests for gbr/shared/lookup (cross-target Erlang & JavaScript).

import gleam/option.{type Option, None, Some}
import gleeunit/should

import gbr/shared/lookup.{type Lookup, Done, Lookup}

fn resolve(
  step: Lookup(t),
  resolver: fn(String) -> #(Option(String), String),
) -> t {
  case step {
    Done(val) -> val
    Lookup(ref, next) -> {
      let #(mod, name) = resolver(ref)
      resolve(next(mod, name), resolver)
    }
  }
}

fn sample_resolver(ref: String) -> #(Option(String), String) {
  case ref {
    "a" -> #(Some("mod_a"), "Alpha")
    "b" -> #(None, "Beta")
    other -> #(Some("ext"), other)
  }
}

pub fn then_chains_done_and_lookup_steps_test() {
  let step = {
    use first <- lookup.then(Lookup("a", fn(mod, name) { Done(#(mod, name)) }))
    use second <- lookup.then(Done("tail"))
    Done(#(first, second))
  }

  resolve(step, sample_resolver)
  |> should.equal(#(#(Some("mod_a"), "Alpha"), "tail"))
}

pub fn seq_preserves_order_across_mixed_lookups_test() {
  let items = [
    Done("zero"),
    Lookup("a", fn(_, name) { Done(name) }),
    Lookup("b", fn(_, name) { Done(name) }),
  ]

  resolve(lookup.sequence(items), sample_resolver)
  |> should.equal(["zero", "Alpha", "Beta"])

  resolve(lookup.sequence([]), sample_resolver)
  |> should.equal([])
}

pub fn fold_accumulates_resolved_values_test() {
  let step =
    lookup.fold(["a", "b", "c"], "", fn(acc, ref) {
      Lookup(ref, fn(_, name) { Done(acc <> name <> ";") })
    })

  resolve(step, sample_resolver)
  |> should.equal("Alpha;Beta;c;")
}

pub fn map_fold_returns_final_state_and_mapped_list_in_order_test() {
  let step =
    lookup.map_fold(["a", "b"], 0, fn(count, ref) {
      Lookup(ref, fn(mod, name) {
        let label = case mod {
          Some(m) -> m <> "." <> name
          None -> name
        }
        Done(#(count + 1, label))
      })
    })

  resolve(step, sample_resolver)
  |> should.equal(#(2, ["mod_a.Alpha", "Beta"]))
}
