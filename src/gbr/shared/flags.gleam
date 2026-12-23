//// GBR Shared Feature Flags — Engine pura alvo-agnostica (JS & Erlang).
//// Suporta Release, Experiment (A/B FNV-1a), Permission por tenant e Ops,
//// com precedencia deterministica em 4 camadas e zero FFI.

import gbr/shared/error
import gleam/bit_array
import gleam/dict.{type Dict}
import gleam/dynamic/decode
import gleam/int
import gleam/json
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string

const fnv_offset_basis = 2_166_136_261

const fnv_prime_low = 403

const fnv_prime_high = 16_777_216

const fnv_mask_32 = 4_294_967_295

/// Taxonomia de ciclos de vida de feature flags.
pub type FlagKind {
  ReleaseToggle
  ExperimentToggle
  PermissionToggle
  OpsToggle
}

/// Valor tipado avaliado para uma flag.
pub type FlagValue {
  BoolVal(Bool)
  VariantVal(String)
}

/// Metadados de governanca para mitigar zombie flags.
pub type FlagMeta {
  FlagMeta(
    key: String,
    kind: FlagKind,
    owner: String,
    expires_on: Option(String),
  )
}

/// Contexto de avaliacao (sujeito A/B, tenant e atributos extras).
pub type Context {
  Context(
    subject_id: Option(String),
    tenant_id: Option(String),
    attributes: Dict(String, String),
  )
}

/// Regra de avaliacao para uma definicao de flag.
pub type Rule {
  Always(FlagValue)
  TenantAllow(tenants: List(String), value: FlagValue)
  TenantDeny(tenants: List(String), value: FlagValue)
  PercentageRollout(percentage: Int, salt: String, value: FlagValue)
  Multivariate(salt: String, buckets: List(#(String, Int)))
}

/// Definicao completa de uma flag no catalogo.
pub type FlagDefinition {
  FlagDefinition(meta: FlagMeta, default: FlagValue, rules: List(Rule))
}

/// Conjunto de flags com precedencia em 4 camadas.
pub opaque type FlagSet {
  FlagSet(
    definitions: Dict(String, FlagDefinition),
    ordered_defs: List(FlagDefinition),
    env_overrides: Dict(String, FlagValue),
    remote_overrides: Dict(String, FlagValue),
    local_overrides: Dict(String, FlagValue),
  )
}

/// Cria um contexto vazio de avaliacao.
pub fn empty_context() -> Context {
  Context(subject_id: None, tenant_id: None, attributes: dict.new())
}

/// Define o identificador de sujeito usado no bucketing A/B.
pub fn with_subject(ctx: Context, subject_id: String) -> Context {
  Context(..ctx, subject_id: Some(subject_id))
}

/// Define o tenant/cliente usado em regras de permissao e rollout.
pub fn with_tenant(ctx: Context, tenant_id: String) -> Context {
  Context(..ctx, tenant_id: Some(tenant_id))
}

/// Adiciona ou substitui um atributo auxiliar no contexto.
pub fn with_attribute(ctx: Context, key: String, value: String) -> Context {
  Context(..ctx, attributes: dict.insert(ctx.attributes, key, value))
}

/// Constroi um `FlagSet` a partir do catalogo de definicoes.
pub fn new(ordered_defs: List(FlagDefinition)) -> FlagSet {
  let definitions = {
    use acc, def <- list.fold(ordered_defs, dict.new())
    dict.insert(acc, def.meta.key, def)
  }

  FlagSet(
    definitions:,
    ordered_defs:,
    env_overrides: dict.new(),
    remote_overrides: dict.new(),
    local_overrides: dict.new(),
  )
}

/// Define overrides vindos de variaveis de ambiente (camada 2).
pub fn with_env_overrides(
  set: FlagSet,
  overrides: Dict(String, FlagValue),
) -> FlagSet {
  FlagSet(..set, env_overrides: overrides)
}

/// Define overrides vindos de cache local ou snapshot remoto (camada 3).
pub fn with_remote_overrides(
  set: FlagSet,
  overrides: Dict(String, FlagValue),
) -> FlagSet {
  FlagSet(..set, remote_overrides: overrides)
}

/// Define overrides locais de QA/preview (camada 4, maior precedencia).
pub fn with_local_overrides(
  set: FlagSet,
  overrides: Dict(String, FlagValue),
) -> FlagSet {
  FlagSet(..set, local_overrides: overrides)
}

/// Mescla um objeto JSON plano `{ "chave": true | false | "variante" }`
pub fn merge_json(set: FlagSet, raw_json: String) -> Result(FlagSet, String) {
  let dict_decoder =
    decode.dict(
      decode.string,
      decode.one_of(decode.map(decode.bool, BoolVal), [
        decode.map(decode.string, VariantVal),
      ]),
    )

  use parsed <- result.map(
    json.parse(from: raw_json, using: dict_decoder)
    |> result.map_error(error.json_to_string),
  )

  let remote_overrides = dict.merge(set.remote_overrides, parsed)

  FlagSet(..set, remote_overrides:)
}

/// Retorna todas as definicoes cadastradas (auditoria contra zombie flags).
pub fn definitions(set: FlagSet) -> List(FlagDefinition) {
  set.ordered_defs
}

/// Avalia uma flag booleana seguindo a precedencia das 4 camadas.
pub fn evaluate_bool(
  set: FlagSet,
  key: String,
  ctx: Context,
  fallback: Bool,
) -> Bool {
  case evaluate_value(set, key, ctx) {
    Some(BoolVal(flag)) -> flag
    Some(VariantVal(raw)) ->
      case string.lowercase(string.trim(raw)) {
        "true" | "1" | "on" | "yes" -> True
        "false" | "0" | "off" | "no" -> False
        _ -> fallback
      }
    None -> fallback
  }
}

/// Avalia uma flag de variante textual seguindo a precedencia das 4 camadas.
pub fn evaluate_variant(
  set: FlagSet,
  key: String,
  ctx: Context,
  fallback: String,
) -> String {
  case evaluate_value(set, key, ctx) {
    Some(VariantVal(v)) -> v
    Some(BoolVal(True)) -> "true"
    Some(BoolVal(False)) -> "false"
    None -> fallback
  }
}

/// Calcula bucket deterministico `0..99` usando hash FNV-1a 32-bit.
pub fn bucket_percent(salt: String, subject: String) -> Int {
  let input = salt <> ":" <> subject
  let bytes = bit_array.from_string(input)

  fnv1a_32(bytes, fnv_offset_basis) |> int.modulo(100) |> result_or(0)
}

// --- Internal

fn evaluate_value(
  set: FlagSet,
  key: String,
  ctx: Context,
) -> Option(FlagValue) {
  case dict.get(set.local_overrides, key) {
    Ok(v) -> Some(v)
    Error(Nil) ->
      case dict.get(set.remote_overrides, key) {
        Ok(v) -> Some(v)
        Error(Nil) ->
          case dict.get(set.env_overrides, key) {
            Ok(v) -> Some(v)
            Error(Nil) -> evaluate_definition(set, key, ctx)
          }
      }
  }
}

fn evaluate_definition(
  set: FlagSet,
  key: String,
  ctx: Context,
) -> Option(FlagValue) {
  case dict.get(set.definitions, key) {
    Error(Nil) -> None
    Ok(def) ->
      case eval_rules(def.rules, ctx) {
        Some(v) -> Some(v)
        None -> Some(def.default)
      }
  }
}

fn eval_rules(rules: List(Rule), ctx: Context) -> Option(FlagValue) {
  case rules {
    [] -> None
    [rule, ..rest] ->
      case eval_rule(rule, ctx) {
        Some(v) -> Some(v)
        None -> eval_rules(rest, ctx)
      }
  }
}

fn eval_rule(rule: Rule, ctx: Context) -> Option(FlagValue) {
  case rule {
    Always(value) -> Some(value)
    TenantAllow(tenants, value) -> match_tenant(ctx, tenants, value)
    TenantDeny(tenants, value) -> match_tenant(ctx, tenants, value)
    PercentageRollout(pct, salt, value) -> match_percent(ctx, pct, salt, value)
    Multivariate(salt, buckets) -> match_multivariate(ctx, salt, buckets)
  }
}

fn match_tenant(
  ctx: Context,
  tenants: List(String),
  value: FlagValue,
) -> Option(FlagValue) {
  case ctx.tenant_id {
    None -> None
    Some(tid) -> {
      let norm = string.lowercase(string.trim(tid))
      let matched =
        list.any(tenants, fn(item) {
          string.lowercase(string.trim(item)) == norm
        })
      case matched {
        True -> Some(value)
        False -> None
      }
    }
  }
}

fn match_percent(
  ctx: Context,
  percentage: Int,
  salt: String,
  value: FlagValue,
) -> Option(FlagValue) {
  case percentage <= 0 {
    True -> None
    False ->
      case percentage >= 100 {
        True -> Some(value)
        False ->
          case subject_key(ctx) {
            None -> None
            Some(subj) ->
              case bucket_percent(salt, subj) < percentage {
                True -> Some(value)
                False -> None
              }
          }
      }
  }
}

fn match_multivariate(
  ctx: Context,
  salt: String,
  buckets: List(#(String, Int)),
) -> Option(FlagValue) {
  case subject_key(ctx) {
    None -> None
    Some(subj) -> pick_bucket(bucket_percent(salt, subj), 0, buckets)
  }
}

fn pick_bucket(
  target: Int,
  cursor: Int,
  buckets: List(#(String, Int)),
) -> Option(FlagValue) {
  case buckets {
    [] -> None
    [#(variant, weight), ..rest] -> {
      let next = cursor + weight
      case weight > 0 && target < next {
        True -> Some(VariantVal(variant))
        False -> pick_bucket(target, next, rest)
      }
    }
  }
}

fn subject_key(ctx: Context) -> Option(String) {
  case ctx.subject_id {
    Some(id) ->
      case string.trim(id) {
        "" -> ctx.tenant_id
        trimmed -> Some(trimmed)
      }
    None -> ctx.tenant_id
  }
}

/// fnv1a_32 é uma função de hash não criptográfica de 32 bits
/// (variante Fowler–Noll–Vo 1a) que começa no valor base 0x811c9dc5
/// (2166136261) e, para cada byte da entrada, faz XOR com o hash atual e
/// multiplica pelo primo 0x01000193 (16777619) com truncamento/mascaramento
/// em 32 bits.
fn fnv1a_32(bytes: BitArray, acc: Int) -> Int {
  case bytes {
    <<byte:8, rest:bytes>> -> {
      let xored = int.bitwise_exclusive_or(acc, byte)
      let hi = int.bitwise_and(xored, 255) * fnv_prime_high
      let lo = xored * fnv_prime_low
      let next = int.bitwise_and(hi + lo, fnv_mask_32)
      fnv1a_32(rest, next)
    }
    _ -> int.bitwise_and(acc, fnv_mask_32)
  }
}

fn result_or(res: Result(a, b), fallback: a) -> a {
  case res {
    Ok(v) -> v
    Error(_) -> fallback
  }
}
