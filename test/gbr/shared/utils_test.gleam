//// Unit tests for gbr/shared/utils (cross-target Erlang & JavaScript).

import gleam/dict
import gleam/dynamic/decode
import gleam/json
import gleam/option.{None, Some}
import gleam/string
import gleeunit/should

import gbr/shared/utils

pub fn any_json_and_dynamic_roundtrip_all_variants_test() {
  let sample =
    dict.from_list([
      #("bool", utils.Boolean(True)),
      #("int", utils.Integer(7)),
      #("num", utils.Number(3.14)),
      #("str", utils.String("ok")),
      #("nil", utils.Null),
      #("arr", utils.Array([utils.Integer(1), utils.String("two")])),
    ])

  let assert Ok(from_json) =
    utils.Object(sample)
    |> utils.any_to_json()
    |> json.to_string()
    |> json.parse(utils.any_decoder())
  from_json |> should.equal(utils.Object(sample))

  let assert Ok(from_dyn) =
    utils.Object(sample)
    |> utils.any_to_dynamic()
    |> decode.run(utils.any_decoder())
  from_dyn |> should.equal(utils.Object(sample))

  utils.BitArray(<<15, 255>>)
  |> utils.any_to_json()
  |> json.to_string()
  |> should.equal("\"0FFF\"")
}

pub fn object_omits_null_values_and_dict_serializes_entries_test() {
  let obj =
    utils.object([
      #("keep", json.int(1)),
      #("drop", json.null()),
    ])
  json.to_string(obj) |> should.equal("{\"keep\":1}")

  let d = dict.from_list([#("a", 10)])
  utils.dict(d, json.int)
  |> json.to_string()
  |> should.equal("{\"a\":10}")
}

pub fn json_to_bits_encodes_utf8_bytes_test() {
  json.string("hi")
  |> utils.json_to_bits()
  |> should.equal(<<"\"hi\"":utf8>>)
}

pub fn default_and_optional_field_handle_present_missing_and_null_test() {
  let decoder = {
    use title <- utils.default_field("title", decode.string, "untitled")
    use note <- utils.optional_field("note", decode.string)
    decode.success(#(title, note))
  }

  json.parse("{\"title\":\"sale\",\"note\":\"vip\"}", decoder)
  |> should.equal(Ok(#("sale", Some("vip"))))

  json.parse("{}", decoder)
  |> should.equal(Ok(#("untitled", None)))

  json.parse("{\"title\":null,\"note\":null}", decoder)
  |> should.equal(Ok(#("untitled", None)))
}

pub fn discriminate_routes_variants_and_reports_errors_test() {
  let decoder =
    utils.discriminate("kind", decode.string, "", fn(kind) {
      case kind {
        "a" -> Ok(decode.at(["val"], decode.string))
        other -> Error("unknown:" <> other)
      }
    })

  json.parse("{\"kind\":\"a\",\"val\":\"ok\"}", decoder)
  |> should.equal(Ok("ok"))

  json.parse("{\"kind\":\"b\",\"val\":\"no\"}", decoder)
  |> should.be_error()

  json.parse("{\"val\":\"missing_kind\"}", decoder)
  |> should.be_error()
}

pub fn any_primitive_decoder_and_header_code_generated_test() {
  let assert Ok(_) = json.parse("{\"x\":1}", utils.any())

  let generated =
    utils.header_code_generated("2026-12-16T00:00:00Z", "pub fn ok() { Nil }")
  generated |> string.contains("2026-12-16T00:00:00Z") |> should.be_true()
  generated |> string.contains("pub fn ok() { Nil }") |> should.be_true()
}
