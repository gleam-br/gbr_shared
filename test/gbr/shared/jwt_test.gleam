//// Unit tests for gbr/shared/jwt (cross-target Erlang & JavaScript).

import gleam/bit_array
import gleam/dynamic/decode
import gleam/json
import gleam/string
import gleeunit/should

import gbr/shared/jwt

fn encode_segment(raw_json: String) -> String {
  raw_json
  |> bit_array.from_string()
  |> bit_array.base64_url_encode(False)
}

fn build_sample_jwt() -> String {
  let header = encode_segment("{\"alg\":\"HS256\",\"typ\":\"JWT\"}")
  let payload =
    json.object([
      #("iss", json.string("guarau.ti")),
      #("sub", json.string("user-1")),
      #("aud", json.string("pdv")),
      #("jti", json.string("jwt-99")),
      #("iat", json.int(1_700_000_000)),
      #("nbf", json.int(1_700_000_010)),
      #("exp", json.int(1_700_003_600)),
      #("role", json.string("cashier")),
    ])
    |> json.to_string()
    |> encode_segment()

  header <> "." <> payload <> ".signature"
}

pub fn from_string_and_standard_claims_roundtrip_test() {
  let raw = build_sample_jwt()
  let assert Ok(token) = jwt.from_string(raw)

  jwt.to_string(token) |> should.equal(raw)
  jwt.get_issuer(token) |> should.equal(Ok("guarau.ti"))
  jwt.get_subject(token) |> should.equal(Ok("user-1"))
  jwt.get_audience(token) |> should.equal(Ok("pdv"))
  jwt.get_jwt_id(token) |> should.equal(Ok("jwt-99"))
  jwt.get_issued_at(token) |> should.equal(Ok(1_700_000_000))
  jwt.get_not_before(token) |> should.equal(Ok(1_700_000_010))
  jwt.get_expiration(token) |> should.equal(Ok(1_700_003_600))
  jwt.get_payload_claim(token, "role", decode.string)
  |> should.equal(Ok("cashier"))
}

pub fn from_string_rejects_empty_and_malformed_tokens_test() {
  jwt.from_string("") |> should.equal(Error(jwt.TokenEmpty))

  jwt.from_string("!!!invalid_b64!!!")
  |> should.equal(Error(jwt.HeaderInvalid))

  let bad_header = encode_segment("not-json")
  jwt.from_string(bad_header <> ".payload.sig")
  |> should.equal(Error(jwt.HeaderInvalid))

  let ok_header = encode_segment("{\"alg\":\"none\"}")
  jwt.from_string(ok_header)
  |> should.equal(Error(jwt.PayloadEmpty))

  jwt.from_string(ok_header <> ".!!!bad!!!")
  |> should.equal(Error(jwt.PayloadInvalid))

  let bad_payload = encode_segment("[1,2,3]")
  jwt.from_string(ok_header <> "." <> bad_payload <> ".sig")
  |> should.equal(Error(jwt.PayloadInvalid))
}

pub fn get_payload_claim_returns_claim_empty_and_invalid_test() {
  let assert Ok(token) = jwt.from_string(build_sample_jwt())

  jwt.get_payload_claim(token, "missing", decode.string)
  |> should.equal(Error(jwt.ClaimEmpty))

  case jwt.get_payload_claim(token, "exp", decode.string) {
    Error(jwt.ClaimInvalid(errs)) -> {
      let msg = jwt.error(jwt.ClaimInvalid(errs))
      msg |> string.contains("Claim is invalid:") |> should.be_true()
    }
    _ -> should.fail()
  }
}

pub fn error_formats_all_jwt_decode_error_variants_test() {
  jwt.error(jwt.TokenEmpty) |> should.equal("Token string is empty or null")
  jwt.error(jwt.HeaderEmpty) |> should.equal("Header is empty or null")
  jwt.error(jwt.HeaderInvalid) |> should.equal("Header is invalid")
  jwt.error(jwt.PayloadEmpty) |> should.equal("Payload is empty or null")
  jwt.error(jwt.PayloadInvalid) |> should.equal("Payload is invalid")
  jwt.error(jwt.ClaimEmpty) |> should.equal("Claim is empty or null")
}
