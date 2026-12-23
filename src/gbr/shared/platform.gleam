//// GBR: Shared Platform and Runtime helpers

import gleam/list
import gleam/result
import gleam/string

import envoy
import filepath
import simplifile

// --- Types ------------------------------------------------------------------

/// Whats runtime is running.
pub type Runtime {
  Runtime(String)
  Erlang
  Node
  Bun
  Deno
  Browser
}

/// Whats operational system is running.
pub type Os {
  Os(String)
  Aix
  Darwin
  FreeBsd
  Linux
  OpenBsd
  SunOs
  Win32
}

/// Whats architecture system is running.
pub type Arch {
  Arch(String)
  Arm
  Arm64
  X86
  X64
  Loong64
  Mips
  MipsLittleEndian
  PPC
  PPC64
  RiscV64
  S390
  S390X
}

// --- API Platform, OS and Arch ----------------------------------------------

/// Returns the runtime this application is running on
/// On the erlang target, it'll always return `Erlang`
/// On the js target, it'll try to detect the js runtime
pub fn runtime() -> Runtime {
  case ffi_runtime() {
    "erlang" -> Erlang
    "node" -> Node
    "bun" -> Bun
    "deno" -> Deno
    "browser" -> Browser
    runtime -> Runtime(runtime)
  }
}

/// Returns the host operating system this appication is running on.
/// In web browsers, this will always return Os("unknown").
pub fn os() -> Os {
  case ffi_os() {
    "aix" -> Aix
    "darwin" -> Darwin
    "freebsd" -> FreeBsd
    "linux" -> Linux
    "openbsd" -> OpenBsd
    "sunos" -> SunOs
    "win32" | "win" <> _ -> Win32
    os -> Os(os)
  }
}

/// Returns the CPU architecture of the host system
/// In web browsers, this will always return OtherArch("unknown").
/// On erlang for windows, it'll always return either X86 or X64, even under a
/// beam vm compiled for arm.
/// This is because there is no simple way to get the cpu archictecture on
/// windows, and it currently uses the bitness of the cpu to guess it instead.
/// As of 22nd August 2024, there are no prebuilt binaries for windows for arm,
/// so this shouldn't matter.
pub fn arch() -> Arch {
  case ffi_arch() {
    "arm" -> Arm
    "arm64" | "aarch64" -> Arm64
    "x86" | "ia32" -> X86
    "x64" | "x86_64" | "amd64" -> X64
    "loong64" -> Loong64
    "mips" -> Mips
    "mipsel" -> MipsLittleEndian
    "ppc" -> PPC
    "ppc64" -> PPC64
    "riscv64" -> RiscV64
    "s390" -> S390
    "s390x" -> S390X
    arch -> Arch(arch)
  }
}

// --- API Directories --------------------------------------------------------

/// Returns the path to the user's home directory
/// - It'll check `%UserProfile%` and `%Profile%` on windows, returning first
/// one that is a valid directory.
/// - On MacOS, Linux, and FreeBSD, it'll return the value of `$HOME` if it
/// exists.
pub fn home_dir() -> Result(String, String) {
  let error_not_found_home = fn(res, more) {
    error_not_found(res, "Home", more)
  }

  case os() {
    Win32 ->
      first_dir_from_envs(const_env_win32_user_profile_list)
      |> error_not_found_home(const_env_win32_user_profile_list)
    Darwin | Linux | FreeBsd | OpenBsd | SunOs | Aix ->
      first_dir_from_envs([const_env_directory_home])
      |> error_not_found_home([const_env_directory_home])
    Os(os) -> error_warn_another_os(os)
  }
}

/// Returns the path to a temporary directory
/// - It'll first check `%TMPDIR%`, `%TEMP%`, `%TMP%`, and return the first one
/// that is a valid directory.
/// - If that fails, It'll check `C:\TEMP`, `C:\TMP`, `\TEMP`, `\TMP`, windows.
/// - On MacOS, Linux, and FreeBSD, it'll check `/tmp`, `/var/tmp`, `/usr/tmp`.
pub fn tmp_dir() -> Result(String, String) {
  // This behavior is mostly copied from how python's tempfile module works
  // with small changes It'll first check the set of env vars, then the known
  // paths, and if none of them exist, the current working directory

  // TODO: check if this even works on windows
  use Nil <- result.try_recover(first_dir_from_envs(["TMPDIR", "TEMP", "TMP"]))
  let error_not_found_temp = fn(res, more) {
    error_not_found(res, "Temp", more)
  }

  case os() {
    Win32 ->
      first_dir_from_paths(const_dir_win32_temp_list)
      |> error_not_found_temp(const_dir_win32_temp_list)
    Darwin | Linux | FreeBsd | OpenBsd | SunOs | Aix ->
      first_dir_from_paths(const_dir_unix_temp_list)
      |> error_not_found_temp(const_dir_unix_temp_list)
    Os(os) -> error_warn_another_os(os)
  }
}

/// Returns the path to the user-specific cache directory
/// - On Windows, it'll return the value of `%APPDATA%` if it exists.
/// - On MacOS, it'll return value of `$HOME/Library/Caches` if it exists.
/// - On Linux and FreeBSD, it'll check `$XDG_CACHE_HOME` and `$HOME/.cache`,
/// returning the first one that is a valid directory.
pub fn cache_dir() -> Result(String, String) {
  let error_not_found_cache = fn(res, more) {
    error_not_found(res, "Cache", more)
  }

  case os() {
    Win32 ->
      first_dir_from_envs([const_env_win32_appdata])
      |> error_not_found_cache([const_env_win32_appdata])
    Darwin ->
      first_dir_from_paths([darwin_directory_cache()])
      |> error_not_found_cache([darwin_directory_cache()])
    Linux | FreeBsd | OpenBsd | SunOs | Aix ->
      first_dir_from_paths(unix_directory_caches())
      |> error_not_found_cache(unix_directory_caches())
    Os(os) -> error_warn_another_os(os)
  }
}

/// Returns the path to the user-specific config directory. This directory
/// may be synced across computers.
/// - On Windows, it'll return the value of `%APPDATA%` if it exists.
/// - On MacOS, it'll return the value of `$HOME/Library/Application Support`
/// if it exists.
/// - On Linux and FreeBSD, it'll check `$XDG_CONFIG_HOME` and `$HOME/.config`,
/// returning the first one that is a valid directory.
pub fn config_dir() -> Result(String, String) {
  let error_not_found_config = fn(res, more) {
    error_not_found(res, "Config", more)
  }
  case os() {
    Win32 ->
      first_dir_from_envs([const_env_win32_appdata])
      |> error_not_found_config([const_env_win32_appdata])
    Darwin ->
      first_dir_from_paths([darwin_directory_config()])
      |> error_not_found_config([darwin_directory_cache()])
    Linux | FreeBsd | OpenBsd | SunOs | Aix ->
      first_dir_from_paths(unix_directory_config())
      |> error_not_found_config(unix_directory_config())
    Os(os) -> error_warn_another_os(os)
  }
}

/// Returns the path to the user-specific local config directory.
/// Similar to `config_dir`, except Windows won't sync it when connected to a
/// domain with a roaming profile
/// - On Windows, it'll return the value of `%LOCALAPPDATA%` if it exists.
/// - On MacOS, it'll return the value of `$HOME/Library/Application Support`
/// if it exists.
/// - On Linux and FreeBSD, it'll check `$XDG_CONFIG_HOME` and `$HOME/.config`
/// returning the first one that is a valid directory.
pub fn config_local_dir() -> Result(String, String) {
  case os() {
    Win32 ->
      first_dir_from_envs([const_env_win32_localapp])
      |> error_not_found("Config", [const_env_win32_localapp])
    _ -> config_dir()
  }
}

/// Returns the path to the user-specific data directory. This directory may
/// be synced across computers.
/// - On Windows, it'll return the value of `%APPDATA%` if it exists.
/// - On MacOS, it'll return the value of `$HOME/Library/Application Support`
/// if it exists.
/// - On Linux and FreeBSD, it'll check `$XDG_DATA_HOME``and $HOME/.local/share
/// returning the first one that is a valid directory.
pub fn data_dir() -> Result(String, String) {
  case os() {
    Linux | FreeBsd -> {
      let directory = [
        env_xdg_home_data(),
        unix_directory_local_share(),
      ]

      directory |> first_dir_from_paths |> error_not_found("Data", directory)
    }
    _ -> config_dir()
  }
}

/// Returns the path to the user-specific data directory. Similar to
/// `data_dir`, except Windows won't sync it when connected to a domain with a
/// roaming profile.
/// - On Windows, it'll return the value of `%LOCALAPPDATA%` if it exists.
/// - Others same to `data_dir()`.
pub fn data_local_dir() -> Result(String, String) {
  case os() {
    Win32 ->
      first_dir_from_envs([const_env_win32_localapp])
      |> error_not_found("Data", [const_env_win32_localapp])
    _ -> data_dir()
  }
}

/// Returns the path to which user-specific executable files may be written.
/// - On Linux and FreeBSD, it'll check `$XDG_BIN_HOME`, `$HOME/.local/bin`,
/// `$XDG_DATA_HOME/../bin` and return the first one that is a valid directory.
/// - On all other platforms, it'll always return `Error(Nil)`.
pub fn executable_dir() -> Result(String, String) {
  case os() {
    Win32 | Darwin -> error_not_found(Error(Nil), "Executable", [])
    Linux | FreeBsd | OpenBsd | SunOs | Aix -> {
      let directory = [
        env_xdg_home_bin(),
        unix_directory_local_bin(),
      ]

      use Nil <- result.try_recover(first_dir_from_paths(directory))
      use Nil <- result.try_recover(
        xdg_home_data_bin()
        |> result.map(fn(fx) { [fx] })
        |> result.try(first_dir_from_paths),
      )

      let data_home_bin =
        const_env_xdg_data_home
        |> filepath.join(const_dir_xdg_data_home_bin)

      directory
      |> list.append([data_home_bin])
      |> error_not_found(Error(Nil), "Executable", _)
    }
    Os(os) -> error_warn_another_os(os)
  }
}

/// Returns the path to the user-specific preferences directory.
/// This directory may be synced across computers.
/// - On Windows, it'll return the value of `%APPDATA%` if it exists.
/// - On MacOS, it'll return the value of `$HOME/Library/Preferences`
/// if it exists.
/// - On Linux and FreeBSD, it'll check $XDG_CONFIG_HOME and $HOME/.config,
/// returning the first one that is a valid directory.
pub fn preference_dir() {
  case os() {
    Darwin ->
      first_dir_from_paths([darwin_directory_preferences()])
      |> error_not_found("Preferences", [darwin_directory_preferences()])
    _ -> config_dir()
  }
}

/// Returns the path to which user-specific runtime files and other file objects may be placed.
///
/// On Linux and FreeBSD, it'll check $XDG_RUNTIME_DIR if it is a valid directory
///
/// On all other platforms, it'll always return `Error(Nil)`
pub fn runtime_dir() -> Result(String, String) {
  case os() {
    Win32 | Darwin -> error_not_found(Error(Nil), "Runtime", [])
    Linux | FreeBsd | OpenBsd | SunOs | Aix ->
      first_dir_from_paths([env_xdg_runtime_dir()])
      |> error_not_found("Runtime", [env_xdg_runtime_dir()])
    Os(os) -> error_warn_another_os(os)
  }
}

/// Returns the path to which user-specific state may be stored.
///
/// The state directory contains data that should be retained between sessions (unlike the runtime directory),
/// but may not be important/portable enough to be synchronized across machines (unlike the config/preferences/data directories).
///
/// On Linux and FreeBSD, it'll check $XDG_STATE_HOME and $HOME/.local/state, returning the first one that is a valid directory
///
/// On all other platforms, it'll always return `Error(Nil)`
pub fn state_dir() -> Result(String, String) {
  case os() {
    Win32 | Darwin -> error_not_found(Error(Nil), "State", [])
    Linux | FreeBsd | OpenBsd | SunOs | Aix ->
      first_dir_from_paths([env_xdg_home_state(), unix_directory_local_state()])
      |> error_not_found("State", [
        env_xdg_home_state(),
        unix_directory_local_state(),
      ])
    Os(os) -> error_warn_another_os(os)
  }
}

// --- Internal (Helpers)

const const_env_win32_user_profile_list = ["UserProfile", "Profile"]

const const_env_win32_appdata = "APPDATA"

const const_env_win32_localapp = "LOCALAPPDATA"

const const_dir_win32_temp_list = [
  "C:\\TEMP",
  "C:\\TMP",
  "\\TEMP",
  "\\TMP",
]

const const_env_directory_home = "HOME"

const const_dir_unix_cache = ".cache"

const const_dir_unix_config = ".config"

const const_dir_unix_local_bin = ".local/bin"

const const_dir_unix_local_share = ".local/share"

const const_dir_unix_local_state = ".local/state"

const const_dir_unix_temp_list = ["/tmp", "/var/tmp", "/usr/tmp"]

const const_env_xdg_bin_home = "XDG_BIN_HOME"

const const_env_xdg_cache_home = "XDG_CACHE_HOME"

const const_env_xdg_data_home = "XDG_DATA_HOME"

const const_env_xdg_runtime_dir = "XDG_RUNTIME_DIR"

const const_env_xdg_state_home = "XDG_STATE_HOME"

const const_dir_xdg_data_home_bin = "../bin"

fn env_home() {
  get_env(const_env_directory_home)
}

fn env_xdg_home_bin() {
  get_env(const_env_xdg_bin_home)
}

fn env_xdg_home_cache() {
  get_env(const_env_xdg_cache_home)
}

fn env_xdg_home_data() {
  get_env(const_env_xdg_data_home)
}

fn env_xdg_home_state() {
  get_env(const_env_xdg_state_home)
}

fn env_xdg_runtime_dir() {
  get_env(const_env_xdg_runtime_dir)
}

fn xdg_home_data_bin() {
  env_xdg_home_data()
  |> filepath.join(const_dir_xdg_data_home_bin)
  |> filepath.expand
}

fn unix_directory_caches() {
  [env_xdg_home_cache(), env_home_path(const_dir_unix_cache)]
}

fn unix_directory_config() {
  [env_xdg_home_cache(), env_home_path(const_dir_unix_config)]
}

fn unix_directory_local_bin() {
  env_home() |> filepath.join(const_dir_unix_local_bin)
}

fn unix_directory_local_share() {
  env_home() |> filepath.join(const_dir_unix_local_share)
}

fn unix_directory_local_state() {
  env_home() |> filepath.join(const_dir_unix_local_state)
}

fn darwin_directory_config() {
  env_home() |> filepath.join("/Library/Application Support")
}

fn darwin_directory_cache() {
  env_home() |> filepath.join("/Library/Caches")
}

fn darwin_directory_preferences() {
  env_home() |> filepath.join("/Library/Preferences")
}

/// Return the first environment variable from the list
/// that is set and is a valid directory
fn first_dir_from_envs(vars: List(String)) -> Result(String, Nil) {
  vars |> list.filter_map(envoy.get) |> first_dir_from_paths
}

fn first_dir_from_paths(paths: List(String)) {
  paths |> filter_only_directories |> list.first
}

/// Return the directory from the list that exists.
fn filter_only_directories(paths) {
  use path <- list.filter(paths)

  path |> string.trim |> simplifile.is_directory |> result.unwrap(False)
}

fn env_home_path(path: String) -> String {
  env_home() |> filepath.join(path)
}

/// Get default env var, default `""`
fn get_env(var) {
  var |> envoy.get |> result.unwrap("")
}

fn error_not_found(res, prefix, more) {
  result.replace_error(
    res,
    prefix <> " directory not found: " <> string.join(more, ","),
  )
}

fn error_warn_another_os(other_os: String) -> Result(String, String) {
  let err =
    "[WARN][directories] Operating system '"
    <> other_os
    <> "' is not supported by this library"

  Error(err)
}

// --- Internal (FFI)

@external(erlang, "platform_ffi", "runtime")
@external(javascript, "./internal/platform_ffi.mjs", "runtime")
fn ffi_runtime() -> String

@external(erlang, "platform_ffi", "os")
@external(javascript, "./internal/platform_ffi.mjs", "os")
fn ffi_os() -> String

@external(erlang, "platform_ffi", "arch")
@external(javascript, "./internal/platform_ffi.mjs", "arch")
fn ffi_arch() -> String
