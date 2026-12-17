//// 🗃️ RFC 5424: Logger types and helper functions
////
//// Este protocolo tem sido utilizado, há muitos anos, para a transmissão de
//// mensagens de notificação de eventos em redes. Embora tenha sido
//// desenvolvido originalmente com base nas implementações do sistema TCP/IP
//// da Berkeley Software Distribution (BSD) da Universidade da Califórnia,
//// sua utilidade para operações e gerenciamento levou à sua portabilidade
//// para muitos outros sistemas operacionais, bem como à sua incorporação em
//// diversos outros dispositivos conectados em rede.
////
//// https://datatracker.ietf.org/doc/html/rfc3164

import gleam/dynamic
import gleam/dynamic/decode
import gleam/io
import gleam/json
import gleam/list
import gleam/option.{type Option, None}
import gleam/string

import gbr/shared/utils

/// Logger data
pub opaque type Logger {
  Logger(
    level: Level,
    disabled: Bool,
    prefix: Option(String),
    println: fn(String, Level) -> Nil,
  )
}

/// Log level type
/// https://datatracker.ietf.org/doc/html/rfc3164#section-4.1.1
pub opaque type Level {
  LevelDebug
  LevelInfo
  LevelNotice
  LevelWarning
  LevelError
  LevelCritical
  LevelAlert
  LevelEmergency
}

/// Level debug.
pub fn debug() {
  LevelDebug
}

/// Level info.
pub fn info() {
  LevelInfo
}

/// Level notice.
pub fn notice() {
  LevelNotice
}

/// Level waring.
pub fn warning() {
  LevelWarning
}

/// Level error.
pub fn error() {
  LevelError
}

/// Level critical.
pub fn critical() {
  LevelCritical
}

/// Level alert.
pub fn alert() {
  LevelAlert
}

/// Level emergency.
pub fn emergency() {
  LevelEmergency
}

/// Cria logger default, usando `io.println` e `io.println_error`.
pub fn default(level) {
  use message, level <- new(level)
  case level {
    LevelError -> ["ERROR", message] |> string.join(" ") |> io.println_error
    level -> [string.inspect(level), message] |> string.join(" ") |> io.println
  }
}

/// Criar novo logger.
pub fn new(level, println) {
  Logger(level:, println:, disabled: False, prefix: None)
}

/// Alterar nível de logger.
pub fn with_level(logger, level) {
  Logger(..logger, level:)
}

/// Alterar o prefixo do logger.
pub fn with_prefix(logger, prefix) {
  Logger(..logger, prefix: prefix |> string.to_option)
}

/// Remover o prefixo do logger.
pub fn without_prefix(logger) {
  Logger(..logger, prefix: None)
}

/// Alterar se o logger está desabilitado ou não.
pub fn with_disabled(logger, disabled) {
  Logger(..logger, disabled:)
}

/// Alterar o adaptador que consome o logger.
pub fn with_println(logger, println) {
  Logger(..logger, println:)
}

pub fn decoder(println) {
  use level <- decode.field(encoder_key_level, level_decoder())
  use disabled <- decode.optional_field("disabled", False, decode.bool)
  use prefix <- utils.default_field("prefix", decode.string, "")

  new(level, println)
  |> with_prefix(prefix)
  |> with_disabled(disabled)
  |> decode.success
}

pub fn encoder(logger) {
  let Logger(level:, disabled:, prefix:, ..) = logger

  [
    #(dynamic.string(encoder_key_level), level_encoder(level)),
    #(dynamic.string(encoder_key_disabled), dynamic.bool(disabled)),
  ]
  // prefix optional
  |> list.append(
    prefix
    |> option.map(dynamic.string)
    |> option.map(fn(v) { [#(dynamic.string(encoder_key_prefix), v)] })
    |> option.unwrap([]),
  )
  |> dynamic.properties
}

pub fn json(logger) {
  let Logger(level:, disabled:, prefix:, ..) = logger
  let level = level |> level_to_string |> json.string
  let disabled = disabled |> json.bool
  let prefix = prefix |> json.nullable(json.string)

  [
    #(encoder_key_level, level),
    #(encoder_key_disabled, disabled),
    #(encoder_key_prefix, prefix),
  ]
  |> json.object
}

pub fn level_decoder() {
  use level <- decode.then(decode.string)
  case level_from_string(level) {
    Ok(level) -> level |> decode.success
    Error(Nil) -> decode.failure(LevelInfo, level)
  }
}

pub fn level_encoder(level) {
  level_to_string(level) |> dynamic.string
}

/// Log level from string representation.
/// - string: Level log string format.
/// https://datatracker.ietf.org/doc/html/rfc3164#section-4.1.1
pub fn level_from_string(level) {
  case level {
    "debug" -> Ok(LevelDebug)
    "info" -> Ok(LevelInfo)
    "notice" -> Ok(LevelNotice)
    "warning" -> Ok(LevelWarning)
    "error" -> Ok(LevelError)
    "critical" -> Ok(LevelCritical)
    "alert" -> Ok(LevelAlert)
    "emergency" -> Ok(LevelEmergency)
    _ -> Error(Nil)
  }
}

/// Log level to string representation.
/// - level: Level log type
/// https://datatracker.ietf.org/doc/html/rfc3164#section-4.1.1
pub fn level_to_string(level) {
  case level {
    LevelDebug -> "debug"
    LevelInfo -> "info"
    LevelNotice -> "notice"
    LevelWarning -> "warning"
    LevelError -> "error"
    LevelCritical -> "critical"
    LevelAlert -> "alert"
    LevelEmergency -> "emergency"
  }
}

// --- Interno

const encoder_key_level = "level"

const encoder_key_disabled = "disabled"

const encoder_key_prefix = "prefix"
