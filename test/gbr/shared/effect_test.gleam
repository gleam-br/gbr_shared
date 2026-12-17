//// TDD tests for gbr/shared/effect (cross-target Erlang & JavaScript).

import gleam/option.{None, Some}
import gleeunit/should

import gbr/shared/effect

pub fn continue_and_pure_deliver_value_test() {
  use val <- effect.pure(effect.continue(42))
  val |> should.equal(42)
}

pub fn throw_short_circuits_then_chain_test() {
  let fx = {
    use a <- effect.then(effect.continue(10))
    use _ <- effect.then(effect.throw("boom"))
    effect.continue(a + 1)
  }

  use res <- effect.perform(fx)
  res |> should.equal(Error("boom"))
}

pub fn map_and_map_early_transform_branches_test() {
  let ok_fx =
    effect.continue(21)
    |> effect.map(fn(n) { n * 2 })
  let err_fx =
    effect.throw("raw")
    |> effect.map_early(fn(e) { "wrapped:" <> e })

  effect.perform(ok_fx, fn(res) { res |> should.equal(Ok(42)) })
  effect.perform(err_fx, fn(res) { res |> should.equal(Error("wrapped:raw")) })
}

pub fn wrap_result_and_wrap_option_test() {
  effect.perform(effect.wrap_result(Ok("yes")), fn(res) {
    res |> should.equal(Ok("yes"))
  })
  effect.perform(effect.wrap_result(Error("no")), fn(res) {
    res |> should.equal(Error("no"))
  })
  effect.perform(effect.wrap_option(Some(7), "missing"), fn(res) {
    res |> should.equal(Ok(7))
  })
  effect.perform(effect.wrap_option(None, "missing"), fn(res) {
    res |> should.equal(Error("missing"))
  })
}

pub fn handle_recovers_from_early_error_test() {
  let fx = {
    use res <- effect.handle(effect.throw("io_fail"))
    case res {
      Ok(v) -> effect.continue(v)
      Error(e) -> effect.continue("recovered:" <> e)
    }
  }

  use res <- effect.perform(fx)
  res |> should.equal(Ok("recovered:io_fail"))
}

pub fn from_box_unboxes_and_chains_result_test() {
  let sync_box = fn(box, cb) { cb(box) }
  let fx = {
    use res <- effect.from_box(Ok(99), sync_box)
    effect.wrap_result(res)
  }

  use res <- effect.perform(fx)
  res |> should.equal(Ok(99))
}

pub fn none_and_batch_compose_effects_test() {
  effect.perform(effect.none(), fn(_) { should.fail() })

  let fx =
    effect.batch([
      effect.none(),
      effect.continue("ok_item"),
      effect.throw("err_item"),
    ])

  use res <- effect.perform(fx)
  case res {
    Ok(v) -> v |> should.equal("ok_item")
    Error(e) -> e |> should.equal("err_item")
  }
}

pub fn from_helpers_and_unbox_compose_effects_test() {
  let fx_ok = {
    use a <- effect.from(10)
    use b <- effect.from_result(Ok(a + 5))
    use c <- effect.from_option(Some(b * 2), "none")
    effect.continue(c)
  }
  effect.perform(fx_ok, fn(res) { res |> should.equal(Ok(30)) })

  let fx_mapped = {
    use _ <- effect.from_result_map_error(Error(404), fn(n) {
      "code:"
      <> case n {
        404 -> "not_found"
        _ -> "other"
      }
    })
    effect.continue(Nil)
  }
  effect.perform(fx_mapped, fn(res) {
    res |> should.equal(Error("code:not_found"))
  })

  let sync_box = fn(val, cb) { cb(val) }
  let fx_unbox = effect.unbox("boxed", sync_box)
  effect.perform(fx_unbox, fn(res) { res |> should.equal(Ok("boxed")) })
}

pub fn try_each_runs_in_order_and_short_circuits_test() {
  let ok_fx = effect.try_each([1, 2, 3], fn(n) { effect.continue(n * 2) })
  effect.perform(ok_fx, fn(res) { res |> should.equal(Ok(Nil)) })

  let err_fx =
    effect.try_each([1, 2, 3], fn(n) {
      case n == 2 {
        True -> effect.throw("stopped_at_2")
        False -> effect.continue(n)
      }
    })
  effect.perform(err_fx, fn(res) { res |> should.equal(Error("stopped_at_2")) })
}

pub fn all_preserves_order_and_propagates_error_test() {
  let ok_fx =
    effect.all([effect.continue(1), effect.continue(2), effect.continue(3)])
  effect.perform(ok_fx, fn(res) { res |> should.equal(Ok([1, 2, 3])) })

  let err_fx =
    effect.all([
      effect.continue(1),
      effect.throw("boom"),
      effect.continue(3),
    ])
  effect.perform(err_fx, fn(res) { res |> should.equal(Error("boom")) })
}
