//// Unit tests for gbr/shared/error (cross-target Erlang & JavaScript).

import gleam/dict
import gleam/dynamic/decode
import gleam/json
import gleam/string
import gleeunit/should

import gbr/shared/error
import gbr/shared/utils

pub fn any_error_json_roundtrip_with_and_without_data_test() {
  let raw_with_data =
    "{\"code\":422,\"message\":\"invalid\",\"data\":{\"field\":\"sku\"}}"
  let assert Ok(err_with_data) = json.parse(raw_with_data, error.decoder())

  let reparsed =
    err_with_data
    |> error.to_json()
    |> json.to_string()
    |> json.parse(error.decoder())
  reparsed |> should.equal(Ok(err_with_data))

  let raw_without_data = "{\"code\":500,\"message\":\"boom\"}"
  let assert Ok(err_no_data) = json.parse(raw_without_data, error.decoder())
  let as_str = error.to_string(err_no_data)
  as_str |> string.contains("\"code\":500") |> should.be_true()
  as_str |> string.contains("\"message\":\"boom\"") |> should.be_true()
  as_str |> string.contains("\"data\":null") |> should.be_true()
}

pub fn any_error_to_string_preserves_nested_data_test() {
  let raw = "{\"code\":409,\"message\":\"conflict\",\"data\":[1,true]}"
  let assert Ok(err) = json.parse(raw, error.decoder())
  let assert Ok(decoded) =
    err
    |> error.to_string()
    |> json.parse(utils.fields_decoder())

  dict.get(decoded, "code") |> should.equal(Ok(utils.Integer(409)))
  dict.get(decoded, "message") |> should.equal(Ok(utils.String("conflict")))
  dict.get(decoded, "data")
  |> should.equal(Ok(utils.Array([utils.Integer(1), utils.Boolean(True)])))
}

pub fn decode_to_string_formats_expected_found_and_path_test() {
  let err =
    decode.DecodeError(expected: "Int", found: "String", path: ["user", "age"])
  error.decode_to_string(err)
  |> should.equal("Error decode expected: Int; found=String; path=user.age")
}

pub fn json_to_string_formats_all_decode_error_variants_test() {
  error.json_to_string(json.UnexpectedEndOfInput)
  |> should.equal("Json unexpected end of input")

  error.json_to_string(json.UnexpectedByte("x"))
  |> should.equal("Json unexpected byte x")

  error.json_to_string(json.UnexpectedSequence("NaN"))
  |> should.equal("Json unexpected sequence NaN")

  let unable =
    json.UnableToDecode([
      decode.DecodeError(expected: "String", found: "Int", path: ["a", "b"]),
    ])
  let formatted = error.json_to_string(unable)
  formatted
  |> string.contains("Expected: String Found: Int: a,b")
  |> should.be_true()
}
