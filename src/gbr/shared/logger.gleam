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

import gleam/bool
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

/// Verifica se `level_at` deve ser emitido dado o nivel configurado.
/// Segue severidade RFC 5424 (Emergency = 0 .. Debug = 7).
pub fn is_enabled(logger: Logger, level_at: Level) -> Bool {
  let Logger(level:, ..) = logger
  level_severity(level_at) <= level_severity(level)
}

/// Emite uma mensagem no nivel informado se o logger estiver habilitado.
pub fn log(logger: Logger, level_at: Level, message: String) -> Nil {
  let Logger(prefix:, disabled:, println:, ..) = logger

  use <- bool.guard(disabled, Nil)
  use <- bool.guard(!is_enabled(logger, level_at), Nil)

  prefix
  |> option.map(fn(pfx) { [pfx, message] |> string.join(" ") })
  |> option.unwrap(message)
  |> println(level_at)
}

/// Emite log de nivel `Debug`.
pub fn emit_debug(logger: Logger, message: String) -> Nil {
  log(logger, LevelDebug, message)
}

/// Emite log de nivel `Info`.
pub fn emit_info(logger: Logger, message: String) -> Nil {
  log(logger, LevelInfo, message)
}

/// Emite log de nivel `Notice`.
pub fn emit_notice(logger: Logger, message: String) -> Nil {
  log(logger, LevelNotice, message)
}

/// Emite log de nivel `Warning`.
pub fn emit_warning(logger: Logger, message: String) -> Nil {
  log(logger, LevelWarning, message)
}

/// Emite log de nivel `Error`.
pub fn emit_error(logger: Logger, message: String) -> Nil {
  log(logger, LevelError, message)
}

/// Emite log de nivel `Critical`.
pub fn emit_critical(logger: Logger, message: String) -> Nil {
  log(logger, LevelCritical, message)
}

/// Emite log de nivel `Alert`.
pub fn emit_alert(logger: Logger, message: String) -> Nil {
  log(logger, LevelAlert, message)
}

/// Emite log de nivel `Emergency`.
pub fn emit_emergency(logger: Logger, message: String) -> Nil {
  log(logger, LevelEmergency, message)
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

fn level_severity(level: Level) -> Int {
  case level {
    LevelEmergency -> 0
    LevelAlert -> 1
    LevelCritical -> 2
    LevelError -> 3
    LevelWarning -> 4
    LevelNotice -> 5
    LevelInfo -> 6
    LevelDebug -> 7
  }
}
