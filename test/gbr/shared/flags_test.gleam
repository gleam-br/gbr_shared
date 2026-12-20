//// Testes unitarios de `gbr/shared/flags` (ADR-0018).

import gleam/dict
import gleam/list
import gleam/option.{None, Some}
import gleeunit/should

import gbr/shared/flags.{
  type FlagDefinition, Always, BoolVal, ExperimentToggle, FlagDefinition,
  FlagMeta, Multivariate, PercentageRollout, PermissionToggle, ReleaseToggle,
  TenantAllow, TenantDeny, VariantVal,
}

fn sample_catalog() -> List(FlagDefinition) {
  [
    FlagDefinition(
      meta: FlagMeta(
        key: "pdv_commercial_launch",
        kind: ReleaseToggle,
        owner: "gti_site",
        expires_on: Some("2027-02-28"),
      ),
      default: BoolVal(False),
      rules: [],
    ),
    FlagDefinition(
      meta: FlagMeta(
        key: "nfce_sp",
        kind: PermissionToggle,
        owner: "gti_pdv",
        expires_on: None,
      ),
      default: BoolVal(False),
      rules: [
        TenantDeny(["bloqueado"], BoolVal(False)),
        TenantAllow(["quiosque-sol", "pousada-mar"], BoolVal(True)),
      ],
    ),
    FlagDefinition(
      meta: FlagMeta(
        key: "checkout_experiment",
        kind: ExperimentToggle,
        owner: "gti_pdv",
        expires_on: Some("2027-03-31"),
      ),
      default: VariantVal("control"),
      rules: [
        Multivariate("checkout_v2", [#("control", 50), #("express", 50)]),
      ],
    ),
  ]
}

pub fn precedence_four_layers_test() {
  let ctx = flags.empty_context()
  let base = flags.new(sample_catalog())
  flags.evaluate_bool(base, "pdv_commercial_launch", ctx, True)
  |> should.be_false()

  let with_env =
    base
    |> flags.with_env_overrides(
      dict.from_list([#("pdv_commercial_launch", BoolVal(True))]),
    )
  flags.evaluate_bool(with_env, "pdv_commercial_launch", ctx, False)
  |> should.be_true()

  let with_remote =
    with_env
    |> flags.with_remote_overrides(
      dict.from_list([#("pdv_commercial_launch", BoolVal(False))]),
    )
  flags.evaluate_bool(with_remote, "pdv_commercial_launch", ctx, True)
  |> should.be_false()

  let with_local =
    with_remote
    |> flags.with_local_overrides(
      dict.from_list([#("pdv_commercial_launch", BoolVal(True))]),
    )
  flags.evaluate_bool(with_local, "pdv_commercial_launch", ctx, False)
  |> should.be_true()
}

pub fn tenant_allow_and_deny_rules_test() {
  let set = flags.new(sample_catalog())
  let allowed = flags.empty_context() |> flags.with_tenant("Quiosque-Sol")
  let denied = flags.empty_context() |> flags.with_tenant("bloqueado")
  let other = flags.empty_context() |> flags.with_tenant("padaria-centro")

  flags.evaluate_bool(set, "nfce_sp", allowed, False) |> should.be_true()
  flags.evaluate_bool(set, "nfce_sp", denied, True) |> should.be_false()
  flags.evaluate_bool(set, "nfce_sp", other, True) |> should.be_false()
}

pub fn fnv1a_bucket_determinism_and_range_test() {
  let first = flags.bucket_percent("salt-a", "node-42")
  let second = flags.bucket_percent("salt-a", "node-42")
  first |> should.equal(second)
  { first >= 0 && first < 100 } |> should.be_true()

  let set = flags.new(sample_catalog())
  let ctx = flags.empty_context() |> flags.with_subject("terminal-123")
  let v1 = flags.evaluate_variant(set, "checkout_experiment", ctx, "fallback")
  let v2 = flags.evaluate_variant(set, "checkout_experiment", ctx, "fallback")
  v1 |> should.equal(v2)
  { v1 == "control" || v1 == "express" } |> should.be_true()
}

pub fn percentage_rollout_boundaries_test() {
  let def_zero =
    FlagDefinition(
      meta: FlagMeta("r0", ReleaseToggle, "core", None),
      default: BoolVal(False),
      rules: [PercentageRollout(0, "s", BoolVal(True))],
    )
  let def_full =
    FlagDefinition(
      meta: FlagMeta("r100", ReleaseToggle, "core", None),
      default: BoolVal(False),
      rules: [PercentageRollout(100, "s", BoolVal(True))],
    )
  let def_always =
    FlagDefinition(
      meta: FlagMeta("always", ReleaseToggle, "core", None),
      default: BoolVal(False),
      rules: [Always(BoolVal(True))],
    )
  let set = flags.new([def_zero, def_full, def_always])
  let ctx = flags.empty_context() |> flags.with_subject("u1")
  flags.evaluate_bool(set, "r0", ctx, True) |> should.be_false()
  flags.evaluate_bool(set, "r100", ctx, False) |> should.be_true()
  flags.evaluate_bool(set, "always", ctx, False) |> should.be_true()
  list.length(flags.definitions(set)) |> should.equal(3)
}

pub fn merge_json_valid_and_invalid_safe_test() {
  let set = flags.new(sample_catalog())
  let ctx = flags.empty_context()
  let ok_json =
    "{\"pdv_commercial_launch\":true,\"checkout_experiment\":\"express\"}"
  case flags.merge_json(set, ok_json) {
    Ok(merged) -> {
      flags.evaluate_bool(merged, "pdv_commercial_launch", ctx, False)
      |> should.be_true()
      flags.evaluate_variant(merged, "checkout_experiment", ctx, "control")
      |> should.equal("express")
    }
    Error(_) -> should.fail()
  }

  flags.merge_json(set, "{invalid-json") |> should.be_error()
  flags.evaluate_bool(set, "unknown_flag", ctx, True) |> should.be_true()
}
