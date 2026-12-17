//// GBR: Shared Effect.

import gleam/list
import gleam/option

/// Type representing the absence of an early return value.
pub type Nothing

/// O tipo `Effect` representa computações que podem retornar antecipadamente
/// ou continuar no fluxo principal.
/// Cada efeito especifica:
///   1. O tipo do valor de continuação (`msg`)
///   2. O tipo do valor de retorno antecipado (`early`)
/// Você pode considerar `msg` como o fluxo principal (o "caminho feliz").
/// O tipo `early` realiza um salto (interrupção) no fluxo de execução.
pub opaque type Effect(msg, early) {
  Effect(run: List(fn(Action(msg, early)) -> Nil))
}

/// Uma ação represeta como tratar ambos, sucesso e falha, de um efeito.
type Action(msg, early) {
  Action(next: Next(msg), not: Not(early))
}

/// Uma função que trata o sucesso "caminho feliz" de um efeito.
type Next(msg) =
  fn(msg) -> Nil

/// Uma função que trata o salto "caminho de interrupção" de um efeito.
type Not(early) =
  fn(early) -> Nil

/// Cria um efeito vazio que não executa nenhuma ação.
pub fn none() -> Effect(msg, early) {
  Effect(run: [])
}

/// Agrupa uma lista de efeitos em um único efeito composto.
pub fn batch(effects: List(Effect(msg, early))) -> Effect(msg, early) {
  Effect(run: list.flat_map(effects, fn(fx) { fx.run }))
}

/// Cria um efeito com sucesso, dado o valor.
/// ```gleam
/// let effect: Effect(Int, early) = continue(42)
/// ```
pub fn continue(value: msg) -> Effect(msg, early) {
  Effect(run: [fn(act: Action(msg, early)) { act.next(value) }])
}

/// Cria um efeito que retorna falha, dado um valor.
/// ```gleam
/// let effect: Effect(any, String) = throw("Something went wrong")
/// ```
pub fn throw(value: early) -> Effect(msg, early) {
  Effect(run: [fn(act: Action(msg, early)) { act.not(value) }])
}

/// Criar um efeito que encapsula o tipo de resulado.
///   - `Ok` variant continues.
///   - `Error` variant returns early.
/// ```gleam
/// let effect: Effect(Int, early) = wrap_result(Ok(5))
/// let effect: Effect(msg, String) = wrap_result(Error("wrong!"))
/// ```
pub fn wrap_result(value: Result(msg, early)) -> Effect(msg, early) {
  case value {
    Ok(msg) -> continue(msg)
    Error(early) -> throw(early)
  }
}

/// Cria um efito que encapsula um tipo opcional.
///   - `Some` variant contina.
///   - `None` variant retorna falha.
/// ```gleam
/// let ok_fx = wrap_option(Some(69), "expected_some")
/// let err_fx = wrap_option(None, "This is None")
/// ```
pub fn wrap_option(
  value: option.Option(msg),
  early: early,
) -> Effect(msg, early) {
  case value {
    option.Some(msg) -> continue(msg)
    option.None -> throw(early)
  }
}

/// Cria um efeito a partir de um valor encaixotado.
/// - Usado para desencapsular `Promise` (use `promise.rescue` antes de
///   `promise.tap` no target JavaScript para não perder rejeições).
/// - Pode trabalhar com outros tipos encaixotados.
/// ```gleam
/// let safe = promise.rescue(p, fn(err) { Error(err) })
/// let fx: Effect(Result(v, e), early) = unbox(safe, promise.tap)
/// ```
pub fn unbox(
  box: box,
  unbox_fn: fn(box, fn(inner) -> Nil) -> any,
) -> Effect(inner, early) {
  Effect(run: [
    fn(action: Action(inner, early)) {
      {
        use inner <- unbox_fn(box)
        action.next(inner)
      }
      Nil
    },
  ])
}

/// Encadeia dois efeitos onde o segundo depende do resultado do primeiro.
/// ```gleam
/// let effect = {
///   use a <- then(get_user())
///   use b <- then(get_posts(a.id))
///   continue(b)
/// }
/// ```
pub fn then(
  effect: Effect(msg_1, early),
  handler: fn(msg_1) -> Effect(msg_2, early),
) -> Effect(msg_2, early) {
  Effect(run: [
    fn(act) {
      let act =
        Action(..act, next: fn(msg_1) {
          let Effect(run: runs) = handler(msg_1)
          list.each(runs, fn(run) { run(act) })
        })

      list.each(effect.run, fn(run) { run(act) })
    },
  ])
}

/// Executa uma lista de passos em serie, interrompendo no primeiro `throw`.
pub fn try_each(
  items: List(a),
  step: fn(a) -> Effect(b, early),
) -> Effect(Nil, early) {
  list.fold(items, continue(Nil), fn(acc, item) {
    use _ <- then(acc)
    use _ <- then(step(item))
    continue(Nil)
  })
}

/// Executa efeitos em serie e coleta os resultados na mesma ordem.
pub fn all(effects: List(Effect(msg, early))) -> Effect(List(msg), early) {
  list.fold(effects, continue([]), fn(acc, eff) {
    use rev <- then(acc)
    use val <- then(eff)
    continue([val, ..rev])
  })
  |> map(list.reverse)
}

/// Transforma os valores de sucesso de um efeito.
/// ```gleam
/// let effect = continue(5)
/// use num: Int <- map(effect)
/// num * 2
/// ```
pub fn map(
  effect: Effect(msg, early),
  handler: fn(msg) -> msg_2,
) -> Effect(msg_2, early) {
  Effect(run: {
    use run <- list.map(effect.run)

    fn(act: Action(msg_2, early)) -> Nil {
      let next = fn(msg: msg) -> Nil {
        let Action(next:, not: _) = act
        msg |> handler |> next
      }

      Action(..act, next:) |> run
    }
  })
}

/// Transforma o retorno de falhar de um efeito.
/// ```gleam
/// type Msg { Msg(String) }
/// let effect: Effect(msg, String) = throw("some context")
/// let effect: Effect(msg, Msg) = map_early(effect, Msg)
/// ```
pub fn map_early(
  effect: Effect(msg, early),
  handler: fn(early) -> early_2,
) -> Effect(msg, early_2) {
  Effect(run: {
    use run <- list.map(effect.run)

    fn(act: Action(msg, early_2)) -> Nil {
      let not = fn(early: early) -> Nil {
        let Action(next: _, not:) = act
        early |> handler |> not
      }
      Action(..act, not:) |> run
    }
  })
}

/// Cria um efeito a partir de um valor com um tratamento operando sobre ele.
/// ```gleam
/// use n: Int <- from(5)
/// ```
pub fn from(
  value: msg_1,
  handler: fn(msg_1) -> Effect(msg_2, early),
) -> Effect(msg_2, early) {
  then(continue(value), handler)
}

/// Cria um efeito a partir de um `Result`.
///   - `Ok` os valores são passados para a função.
///   - `Error` causa um retorno de falha.
/// ```gleam
/// let str: String = "123"
/// let result: Result(Int, Nil) = parse_int(str)
/// use num: Int <- from_result(result)
/// ```
pub fn from_result(
  value: Result(msg_1, early),
  handler: fn(msg_1) -> Effect(msg_2, early),
) -> Effect(msg_2, early) {
  case value {
    Ok(msg_1) -> handler(msg_1)
    Error(early) -> throw(early)
  }
}

/// Criar um efeito a partir de um `Result`,
///   - `Ok` são passados para a função.
///   - `Error` causa um retorno de falha.
///
/// Mapeia o error usando a função `map_error` ao final do efeito colateral.
/// *Dica:* Combine `from_result` e `result.map_error`
pub fn from_result_map_error(
  value: Result(msg_1, early),
  map_error: fn(early) -> early2,
  handler: fn(msg_1) -> Effect(msg_2, early2),
) -> Effect(msg_2, early2) {
  case value {
    Ok(msg_1) -> handler(msg_1)
    Error(early) -> throw(early |> map_error)
  }
}

/// Cria um efeito a partir de um `Option`,
///   - `Some` são passados para a função.
///   - `None` causa um retorno de falha.
pub fn from_option(
  value: option.Option(msg_1),
  early: early,
  handler: fn(msg_1) -> Effect(msg_2, early),
) -> Effect(msg_2, early) {
  case value {
    option.Some(msg_1) -> handler(msg_1)
    option.None -> throw(early)
  }
}

/// Cria um efeito a partir de um valor encaixotado.
/// ```gleam
/// let promise: Promise(Result(ok, err))
/// use result: Result(ok, err) <- from_box(promise, promise.map)
/// use ok: ok <- from_result(result)
/// ```
pub fn from_box(
  box: box,
  unbox_fn: fn(box, fn(inner) -> Nil) -> any,
  handler: fn(inner) -> Effect(msg, early),
) -> Effect(msg, early) {
  Effect(run: [
    fn(action: Action(msg, early)) {
      {
        use inner <- unbox_fn(box)
        let Effect(run:) = handler(inner)
        list.each(run, fn(run) { run(action) })
      }
      Nil
    },
  ])
}

/// Trata ambos os caminhos de um efeito, transformando-o em um novo efeito.
/// ```gleam
/// type ShowState {
///   ShowSuccess(valid)
///   ShowError(err)
/// }
///
/// use res: Result(valid, err) <- handle(validate_input(data))
/// case res {
///   Ok(valid) -> continue(ShowSuccess(valid))
///   Error(err) -> continue(ShowError(err))
/// }
/// ```
pub fn handle(
  effect: Effect(msg_1, early_1),
  handler: fn(Result(msg_1, early_1)) -> Effect(msg_2, early_2),
) -> Effect(msg_2, early_2) {
  Effect(run: [
    fn(act) {
      let act =
        Action(
          next: fn(msg_1) {
            let Effect(run: runs) = handler(Ok(msg_1))
            list.each(runs, fn(run) { run(act) })
          },
          not: fn(msg_2) {
            let Effect(run: runs) = handler(Error(msg_2))
            list.each(runs, fn(run) { run(act) })
          },
        )
      list.each(effect.run, fn(run) { run(act) })
    },
  ])
}

/// Executa um efeito colateral puro, que não gera falhas.
/// Somente precisa tratar o sucesso "caminho feliz".
/// ```gleam
/// let effect: Effect(Int, early) = continue(42)
/// use num: Int <- pure(effect)
/// num |> int.to_string |> io.println
/// ```
pub fn pure(effect: Effect(msg, Nothing), handler: fn(msg) -> any) -> Nil {
  let act =
    Action(
      next: fn(msg) {
        handler(msg)
        Nil
      },
      not: fn(_) { Nil },
    )

  list.each(effect.run, fn(run) { run(act) })
}

/// Executa um efeito colateral, tratando ambos os caminhos.
/// ```gleam
/// use res: Result(msg, early) <- perform(effect)
/// case res {
///   Ok(value) -> io.println("Success: " <> value)
///   Error(err) -> io.println("Error: " <> err)
/// }
/// ```
pub fn perform(
  effect: Effect(msg, early),
  handler: fn(Result(msg, early)) -> any,
) -> Nil {
  let act =
    Action(
      next: fn(msg) {
        handler(Ok(msg))
        Nil
      },
      not: fn(early) {
        handler(Error(early))
        Nil
      },
    )

  list.each(effect.run, fn(run) { run(act) })
}
