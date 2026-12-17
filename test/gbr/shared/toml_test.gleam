//// Unit tests for gbr/shared/toml (cross-target Erlang & JavaScript).

import gleam/string
import gleeunit/should

import gbr/shared/toml

pub fn parse_and_get_string_flat_and_nested_keys_test() {
  let doc =
    "name = \"gbr_shared\"\n\n[package]\nauthor = \"gleam-br\"\nversion = 1\n"
  let assert Ok(parsed) = toml.parse(doc)

  toml.get_string(parsed, ["name"]) |> should.equal(Ok("gbr_shared"))
  toml.get_string(parsed, ["package", "author"])
  |> should.equal(Ok("gleam-br"))
}

pub fn get_string_formats_not_found_and_wrong_type_errors_test() {
  let doc = "[package]\nversion = 42\n"
  let assert Ok(parsed) = toml.parse(doc)

  toml.get_string(parsed, ["package", "missing"])
  |> should.equal(Error("Error not found key 'package.missing'"))

  let assert Error(wrong_type) = toml.get_string(parsed, ["package", "version"])
  wrong_type
  |> string.starts_with("Error wrong type key 'package.version'")
  |> should.be_true()
}

pub fn parse_formats_duplicate_key_and_syntax_errors_test() {
  let dup = "name = \"a\"\nname = \"b\"\n"
  let assert Error(dup_err) = toml.parse(dup)
  dup_err
  |> string.contains("Error parser already in use key 'name'")
  |> should.be_true()

  let bad_syntax = "name = "
  let assert Error(syn_err) = toml.parse(bad_syntax)
  syn_err
  |> string.starts_with("Error parser unexpected char=")
  |> should.be_true()
}
