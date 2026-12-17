//// Unit tests for gbr/shared/logger (cross-target Erlang & JavaScript).

import gleam/dynamic
import gleam/dynamic/decode
import gleam/json
import gleam/list
import gleeunit/should

import gbr/shared/logger

pub fn level_string_roundtrip_for_all_rfc5424_levels_test() {
  let pairs = [
    #(logger.debug(), "debug"),
    #(logger.info(), "info"),
    #(logger.notice(), "notice"),
    #(logger.warning(), "warning"),
    #(logger.error(), "error"),
    #(logger.critical(), "critical"),
    #(logger.alert(), "alert"),
    #(logger.emergency(), "emergency"),
  ]

  list.each(pairs, fn(pair) {
    let #(lvl, name) = pair
    logger.level_to_string(lvl) |> should.equal(name)
    logger.level_from_string(name) |> should.equal(Ok(lvl))
  })

  logger.level_from_string("unknown") |> should.equal(Error(Nil))
}

pub fn level_dynamic_encoder_and_decoder_roundtrip_test() {
  let encoded = logger.level_encoder(logger.warning())
  decode.run(encoded, logger.level_decoder())
  |> should.equal(Ok(logger.warning()))

  decode.run(dynamic.string("nope"), logger.level_decoder())
  |> should.be_error()
}

pub fn logger_dynamic_encoder_and_decoder_roundtrip_test() {
  let noop = fn(_, _) { Nil }
  let original =
    logger.new(logger.notice(), noop)
    |> logger.with_prefix("pdv")
    |> logger.with_disabled(True)

  let assert Ok(decoded) =
    original
    |> logger.encoder()
    |> decode.run(logger.decoder(noop))

  logger.json(decoded)
  |> json.to_string()
  |> should.equal(logger.json(original) |> json.to_string())
}

pub fn logger_json_roundtrip_with_and_without_prefix_test() {
  let noop = fn(_, _) { Nil }
  let without_pfx =
    logger.new(logger.error(), noop)
    |> logger.with_prefix("temp")
    |> logger.without_prefix()

  let assert Ok(decoded) =
    without_pfx
    |> logger.json()
    |> json.to_string()
    |> json.parse(logger.decoder(noop))

  logger.json(decoded)
  |> json.to_string()
  |> should.equal(logger.json(without_pfx) |> json.to_string())
}

pub fn logger_builders_update_level_prefix_and_println_test() {
  let noop = fn(_, _) { Nil }
  let updated =
    logger.new(logger.debug(), noop)
    |> logger.with_level(logger.critical())
    |> logger.with_prefix("")
    |> logger.with_disabled(False)
    |> logger.with_println(noop)

  let assert Ok(decoded) =
    updated
    |> logger.json()
    |> json.to_string()
    |> json.parse(logger.decoder(noop))

  logger.json(decoded)
  |> json.to_string()
  |> should.equal(logger.json(updated) |> json.to_string())
}
