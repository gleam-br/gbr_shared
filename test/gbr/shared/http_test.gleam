//// Unit tests for gbr/shared/http (cross-target Erlang & JavaScript).

import gleam/dynamic/decode
import gleam/http as gleam_http
import gleam/http/request.{type Request}
import gleam/http/response.{type Response, Response}
import gleam/json
import gleam/list
import gleam/option.{Some}
import gleam/string
import gleam/uri
import gleeunit/should

import gbr/shared/http

fn mock_handler(
  on_req: fn(Request(String)) -> Result(Response(String), http.ApiError),
  on_bits: fn(Request(String)) -> Result(Response(BitArray), http.ApiError),
) -> http.Handler {
  http.Handler(
    handle: fn(req, cb) { cb(on_req(req)) },
    handle_bits: fn(req, cb) { cb(on_bits(req)) },
  )
}

pub fn builder_normalizes_paths_query_method_and_headers_test() {
  let assert Ok(base) = uri.parse("https://api.guarau.ti/v1/")
  let handler =
    mock_handler(
      fn(req) {
        req.method |> should.equal(gleam_http.Post)
        req.path |> should.equal("/v1/sales")
        req.query |> should.equal(Some("limit=10"))
        req.body |> should.equal("{\"ok\":true}")
        req.headers
        |> list.contains(#("authorization", "Bearer tok"))
        |> should.be_true()
        req.headers
        |> list.contains(#("content-type", "application/json"))
        |> should.be_true()
        Ok(Response(status: 201, headers: [], body: "{\"id\":7}"))
      },
      fn(_) { Error(http.Unknown("unused")) },
    )

  let id_decoder = decode.at(["id"], decode.int)

  http.new(base, handler)
  |> http.with_method(gleam_http.Post)
  |> http.with_path("sales")
  |> http.with_query_params([#("limit", "10")])
  |> http.with_headers([http.new_header_authorization("tok")])
  |> http.with_json(json.object([#("ok", json.bool(True))]))
  |> http.send(
    http.response_ok(id_decoder, fn(res) { res |> should.equal(Ok(7)) }),
  )
}

pub fn send_preserves_custom_content_type_header_test() {
  let assert Ok(base) = uri.parse("https://api.guarau.ti/v1")
  let handler =
    mock_handler(
      fn(req) {
        let ct_headers =
          list.filter(req.headers, fn(h) { h.0 == "content-type" })
        ct_headers
        |> should.equal([#("content-type", "application/vnd.api+json")])
        Ok(Response(status: 200, headers: [], body: "true"))
      },
      fn(_) { Error(http.Unknown("unused")) },
    )

  http.new(base, handler)
  |> http.with_path("/items")
  |> http.with_headers([#("Content-Type", "application/vnd.api+json")])
  |> http.with_json(json.int(1))
  |> http.send(
    http.response_ok(decode.bool, fn(res) { res |> should.equal(Ok(True)) }),
  )
}

pub fn send_returns_invalid_uri_when_uri_lacks_scheme_or_host_test() {
  let invalid = uri.empty
  let handler =
    mock_handler(
      fn(_) {
        should.fail()
        Error(http.Unknown("unreachable"))
      },
      fn(_) {
        should.fail()
        Error(http.Unknown("unreachable"))
      },
    )

  http.new(invalid, handler)
  |> http.send(fn(res) { res |> should.equal(Error(http.InvalidUri(Nil))) })

  http.new(invalid, handler)
  |> http.send_bytes(fn(res) {
    res |> should.equal(Error(http.InvalidUri(Nil)))
  })
}

pub fn response_ok_maps_status_and_json_decode_errors_test() {
  let cb_status =
    http.response_ok(decode.int, fn(res) {
      res |> should.equal(Error(http.InvalidStatus(404)))
    })
  cb_status(Ok(Response(status: 404, headers: [], body: "")))

  let cb_decode =
    http.response_ok(decode.int, fn(res) {
      case res {
        Error(http.InvalidJsonDecode(_)) -> Nil
        _ -> should.fail()
      }
    })
  cb_decode(Ok(Response(status: 200, headers: [], body: "\"not_int\"")))

  let cb_net =
    http.response_ok(decode.int, fn(res) {
      res |> should.equal(Error(http.NetworkError("offline")))
    })
  cb_net(Error(http.NetworkError("offline")))
}

pub fn response_ok_text_handles_204_json_string_plain_and_status_test() {
  http.response_ok_text(fn(res) { res |> should.equal(Ok("")) })(
    Ok(Response(status: 204, headers: [], body: "")),
  )

  http.response_ok_text(fn(res) { res |> should.equal(Ok("pong")) })(
    Ok(Response(status: 200, headers: [], body: "\"pong\"")),
  )

  http.response_ok_text(fn(res) { res |> should.equal(Ok("plain text")) })(
    Ok(Response(status: 201, headers: [], body: "  plain text  ")),
  )

  http.response_ok_text(fn(res) {
    res |> should.equal(Error(http.InvalidStatus(500)))
  })(Ok(Response(status: 500, headers: [], body: "err")))
}

pub fn send_bytes_and_response_ok_bits_handle_success_and_error_test() {
  let assert Ok(base) = uri.parse("https://api.guarau.ti")
  let handler =
    mock_handler(fn(_) { Error(http.Unknown("unused")) }, fn(req) {
      req.path |> should.equal("/bin")
      Ok(Response(status: 200, headers: [], body: <<1, 2, 3>>))
    })

  http.new(base, handler)
  |> http.with_path("/bin")
  |> http.send_bytes(
    http.response_ok_bits(fn(res) { res |> should.equal(Ok(<<1, 2, 3>>)) }),
  )

  http.response_ok_bits(fn(res) {
    res |> should.equal(Error(http.InvalidStatus(403)))
  })(Ok(Response(status: 403, headers: [], body: <<>>)))
}

pub fn header_helpers_and_error_to_string_test() {
  http.new_header_content_type_json()
  |> should.equal(#("Content-Type", "application/json"))

  http.new_header_authorization("abc")
  |> should.equal(#("Authorization", "Bearer abc"))

  http.new_header_authorization_custom("X-Auth", "xyz")
  |> should.equal(#("X-Auth", "Bearer xyz"))

  http.error_to_string(http.Unauthorized)
  |> string.contains("Unauthorized")
  |> should.be_true()
}
