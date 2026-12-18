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

pub fn is_enabled_follows_rfc5424_severity_order_test() {
  let noop = fn(_, _) { Nil }
  let warn_logger = logger.new(logger.warning(), noop)

  logger.is_enabled(warn_logger, logger.emergency()) |> should.be_true()
  logger.is_enabled(warn_logger, logger.alert()) |> should.be_true()
  logger.is_enabled(warn_logger, logger.critical()) |> should.be_true()
  logger.is_enabled(warn_logger, logger.error()) |> should.be_true()
  logger.is_enabled(warn_logger, logger.warning()) |> should.be_true()
  logger.is_enabled(warn_logger, logger.notice()) |> should.be_false()
  logger.is_enabled(warn_logger, logger.info()) |> should.be_false()
  logger.is_enabled(warn_logger, logger.debug()) |> should.be_false()
}

pub fn log_respects_disabled_level_and_prefix_test() {
  let assert_called = fn(expected_msg, expected_lvl) {
    fn(msg, lvl) {
      msg |> should.equal(expected_msg)
      lvl |> should.equal(expected_lvl)
      Nil
    }
  }
  let never_called = fn(_, _) { should.fail() }

  let info_log =
    logger.new(logger.info(), assert_called("[pdv] boot ok", logger.info()))
    |> logger.with_prefix("[pdv]")
  logger.emit_info(info_log, "boot ok")

  let suppressed_level = logger.new(logger.error(), never_called)
  logger.emit_debug(suppressed_level, "ignored")
  logger.emit_info(suppressed_level, "ignored")
  logger.emit_notice(suppressed_level, "ignored")
  logger.emit_warning(suppressed_level, "ignored")

  let suppressed_disabled =
    logger.new(logger.debug(), never_called)
    |> logger.with_disabled(True)
  logger.emit_emergency(suppressed_disabled, "ignored")
  logger.emit_alert(suppressed_disabled, "ignored")
  logger.emit_critical(suppressed_disabled, "ignored")
  logger.emit_error(suppressed_disabled, "ignored")
}
