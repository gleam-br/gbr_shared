//// 🔗 GBR: Shared Client Http.

import gleam/dynamic/decode
import gleam/http
import gleam/http/request.{type Request}
import gleam/http/response.{type Response}
import gleam/json
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string
import gleam/uri

// -- Alias -------------------------------------------------------------------

type Param =
  #(String, String)

type Params =
  List(Param)

type ApiResponse =
  Result(Response(String), ApiError)

type ApiResponseBits =
  Result(Response(BitArray), ApiError)

type HandleResponse =
  fn(ApiResponse) -> Nil

type HandleResponseBits =
  fn(ApiResponseBits) -> Nil

// -- Tipos principais

/// Tipo que representa uma requisição a api e como deve ser o retorno.
/// Este tipo abstrai a implementação de fato da requisição ao servidor.
/// - Podemos utilizar esta biblioteca no javascript usando o `fetch`.
/// - Podemos utilizar esta biblioteca no erlang usando o `httpc`.
pub type Handler {
  Handler(
    handle: fn(Request(String), HandleResponse) -> Nil,
    handle_bits: fn(Request(String), HandleResponseBits) -> Nil,
  )
}

/// Tipo que representa os possíveis erros
pub type ApiError {
  InvalidUri(Nil)
  InvalidStatus(Int)
  InvalidJsonDecode(json.DecodeError)
  InvalidJsonBody
  UnableToReadBody
  NetworkError(String)
  Unauthorized
  Forbideen
  Unknown(String)
}

/// Api http request type
/// > Somente p/ requisições Json
/// - uri: Uri request
/// - path: Uri path to request
/// - method: Http methods
/// - headers: Header http
/// - body: Option body (em json)
pub opaque type Api {
  Builder(
    uri: uri.Uri,
    path: String,
    query: Params,
    method: http.Method,
    headers: Params,
    body: Option(json.Json),
    handler: Handler,
  )
}

// --- Builder ----------------------------------------------------------------

/// New api client with empty uri
pub fn new(uri: uri.Uri, handler: Handler) -> Api {
  let path = uri.path
  let method = http.Get
  let query = []
  let headers = []

  Builder(uri:, path:, query:, method:, headers:, body: None, handler:)
}

/// Insere o método http na requisição
pub fn with_method(in: Api, method: http.Method) -> Api {
  Builder(..in, method:)
}

///
pub fn with_path(in: Api, path: String) -> Api {
  let base_path = case string.ends_with(in.uri.path, "/") {
    True -> string.drop_end(in.uri.path, 1)
    False -> in.uri.path
  }
  let extra_path = case string.starts_with(path, "/") {
    True -> path
    False -> "/" <> path
  }
  let path = base_path <> extra_path
  Builder(..in, path:)
}

/// Insere os parâmetros de query p/ a requisição
pub fn with_query_params(in: Api, query: Params) -> Api {
  Builder(..in, query:)
}

/// Insere o corpo json na requisição
pub fn with_json(in: Api, body: json.Json) -> Api {
  Builder(..in, body: Some(body))
}

/// Substitui os cabeçalhos HTTP na requisição
pub fn with_headers(in: Api, headers: Params) -> Api {
  Builder(..in, headers:)
}

// --- Helpers ----------------------------------------------------------------

/// Helper p/ incluir o header content-type: application/json
pub fn new_header_content_type_json() -> #(String, String) {
  #(const_header_content_type, const_header_content_type_json)
}

/// Helper p/ incluir o header authorization: bearer <jwt>
pub fn new_header_authorization(jwt: String) -> #(String, String) {
  #(const_header_auth, const_header_auth_prefix <> jwt)
}

/// Helper p/ incluir o header authorization: bearer <jwt>
pub fn new_header_authorization_custom(
  header_auth_key: String,
  jwt: String,
) -> #(String, String) {
  #(header_auth_key, const_header_auth_prefix <> jwt)
}

/// Helper que encapsula a resposta binária da api em uma função callback
pub fn response_ok_bits(on_response: fn(Result(BitArray, ApiError)) -> Nil) {
  fn(response: ApiResponseBits) {
    response_unwrap_bits(response)
    |> on_response()
  }
}

/// Helper que encapsula a resposta JSON da api em uma função callback
pub fn response_ok(
  decode: decode.Decoder(b),
  on_response: fn(Result(b, ApiError)) -> Nil,
) {
  fn(response: ApiResponse) {
    response_unwrap(response, decode)
    |> on_response()
  }
}

/// Helper que encapsula respostas texto puro ou 204 No Content em callback.
pub fn response_ok_text(on_response: fn(Result(String, ApiError)) -> Nil) {
  fn(response: ApiResponse) {
    response_unwrap_text(response)
    |> on_response()
  }
}

/// Converte um ApiError em texto descritivo.
pub fn error_to_string(error) {
  string.inspect(error)
}

// -- Api ---------------------------------------------------------------------

/// Send request p/ a Api.
pub fn send(in: Api, response: HandleResponse) -> Nil {
  let Builder(uri:, path:, query:, method:, headers:, body:, handler:) = in
  let effective_headers = ensure_json_content_type(body, headers)

  let send = fn(req) {
    body
    |> option.map(json.to_string)
    |> option.map(request.set_body(req, _))
    |> option.unwrap(req)
    |> request.set_path(path)
    |> request.set_query(query)
    |> request.set_method(method)
    |> set_headers(effective_headers)
    |> handler.handle(response)
  }

  let req =
    request.from_uri(uri)
    |> result.map_error(InvalidUri)

  case req {
    Ok(req) -> send(req)
    Error(err) -> response(Error(err))
  }
}

/// Send request api e retorno em BitArray
pub fn send_bytes(in: Api, response: HandleResponseBits) -> Nil {
  let Builder(uri:, path:, query:, method:, headers:, body:, handler:) = in
  let effective_headers = ensure_json_content_type(body, headers)

  let send = fn(req) {
    body
    |> option.map(json.to_string)
    |> option.map(request.set_body(req, _))
    |> option.unwrap(req)
    |> request.set_path(path)
    |> request.set_query(query)
    |> request.set_method(method)
    |> set_headers(effective_headers)
    |> handler.handle_bits(response)
  }

  let req =
    request.from_uri(uri)
    |> result.map_error(InvalidUri)

  case req {
    Ok(req) -> send(req)
    Error(err) -> response(Error(err))
  }
}

// --- Interno

const const_header_content_type: String = "Content-Type"

const const_header_content_type_json: String = "application/json"

const const_header_auth: String = "Authorization"

const const_header_auth_prefix: String = "Bearer "

fn ensure_json_content_type(
  body: Option(json.Json),
  headers: Params,
) -> Params {
  case body {
    None -> headers
    Some(_) -> {
      let has_ct =
        list.any(headers, fn(h) { string.lowercase(h.0) == "content-type" })
      case has_ct {
        True -> headers
        False -> [new_header_content_type_json(), ..headers]
      }
    }
  }
}

fn set_headers(req: Request(a), headers: Params) -> Request(a) {
  case headers {
    [] -> req
    [first, ..rest] ->
      request.set_header(req, first.0, first.1)
      |> set_headers(rest)
  }
}

fn response_unwrap(
  response: ApiResponse,
  decode: decode.Decoder(b),
) -> Result(b, ApiError) {
  use response <- result.try(response)

  case response {
    response if response.status == 200 || response.status == 201 -> {
      json.parse(response.body, decode)
      |> result.map_error(InvalidJsonDecode)
    }
    response -> Error(InvalidStatus(response.status))
  }
}

fn response_unwrap_text(response: ApiResponse) -> Result(String, ApiError) {
  use response <- result.try(response)

  case response {
    response if response.status == 204 -> Ok("")
    response if response.status == 200 || response.status == 201 -> {
      use _ <- result.try_recover(json.parse(response.body, decode.string))
      response.body |> string.trim |> Ok
    }
    response -> Error(InvalidStatus(response.status))
  }
}

fn response_unwrap_bits(response: ApiResponseBits) {
  use response <- result.try(response)

  case response {
    response if response.status == 200 || response.status == 201 -> {
      Ok(response.body)
    }
    response -> Error(InvalidStatus(response.status))
  }
}
