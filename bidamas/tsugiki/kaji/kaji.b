@moduledoc """
kaji (鍛冶, the smith): which functions of a guest run as machine code, and when that pays. The guest tells one thing, `piece`: a function by its name as `tsugiki/tanzou` reads one, or nil when a value of it is no number and no truth. A function qualifies when it loops or calls itself and everything it reaches has a piece; any other function, and any call that traps, runs where it always ran.

    loops?(first(read_forms("(begin (while true ()))"))) #=> true
"""

use("retsu", %i[first flat_map rest])
use("tsugiki/tanzou", %i[answered forged placed])

@doc """
called_in: the functions a form calls, by the names `named` takes.

    called_in(read_forms("(f (g 1))"), (n) -> n == "g") #=> ["g"]
"""
def called_in(form, named)
  if list?(form)
    flat_map(form, (x) -> called_in(x, named))
  elsif symbol?(form) and named(to_s(form))
    [to_s(form)]
  else
    []
  end
end

@doc """
loops?: whether a form holds a loop.
"""
def loops?(form)
  if list?(form)
    any?(loops?, form)
  else
    symbol?(form) and to_s(form) == "while"
  end
end

@doc """
pieces: a function and every function it reaches, or nil when one of them has no piece.
"""
def pieces(name, piece, named)
  reached([name], piece, named, [])
end

def reached(todo, piece, named, done)
  if todo == []
    done
  elsif any?((d) -> d.name == first(todo), done)
    reached(rest(todo), piece, named, done)
  else
    own = piece(first(todo))
    if own != nil
      reached(
        append(rest(todo), called_in(own.body, named)),
        piece,
        named,
        append(done, [own])
      )
    end
  end
end

@doc """
worth?: whether a piece can take long: it loops, or calls itself.
"""
def worth?(own)
  loops?(own.body) or called_in(own.body, (n) -> n == own.name) != []
end

@doc """
smithed: the placed program of some pieces, the first of them the one to call, or nil when one holds what no machine word is; `told` hears why.
"""
def smithed(folder, defs, told)
  placed(path_join(temp_dir(folder), "forged"), forged(defs))
rescue :unforged as e
  told("#{first(defs).name} stays where it was: #{e.message}")
  nil
end

@doc """
racing: a function that runs where it is quicker. It starts native; a call of fewer than `cycles` cycles moves it to the slow way, and a call there of more than `slow_ns` nanoseconds brings it back for good.
"""
def racing(cycles, slow_ns, native, slow)
  at = cell(:native)
  fn(*xs)
    if cell_get(at) == :slow
      began = now_ns
      r = slow(*xs)
      if elapsed_since(began) > slow_ns
        cell_put(at, :proven)
      end
      r
    else
      r = native(xs)
      if r.nil?
        slow(*xs)
      else
        if cell_get(at) == :native and r[1] < cycles
          cell_put(at, :slow)
        end
        first(r)
      end
    end
  end
end

@doc """
quickened: a function that is forged at its first call and then races, or the slow one when it cannot be forged. `limits` holds `small_cycles` and `start_ms`, what starting a program costs here.
"""
def quickened(folder, defs, limits, told, slow)
  own = cell(nil)
  fn(*xs)
    if cell_get(own).nil?
      p = smithed(folder, defs, told)
      cell_put(
        own,
        if p.nil?
          slow
        else
          racing(
            limits.small_cycles,
            limits.start_ms * 1_000_000,
            (ys) -> answered(p, ys),
            slow
          )
        end
      )
    end
    f = cell_get(own)
    f(*xs)
  end
end

test "a function moves to the slow way when its call is small, and back when it is not"
  told = cell([])
  say = (x) -> cell_put(told, append(cell_get(told), [x]))
  native = fn(xs)
    say(:native)
    [xs[0], 5]
  end
  slow = fn(x)
    say(:slow)
    x
  end
  f = racing(6, 1_000_000_000_000, native, slow)
  assert [f(1), f(2), f(3)] == [1, 2, 3]
  assert cell_get(told) == %i[native slow slow]
  cell_put(told, [])
  g = racing(5, 0, native, slow)
  assert [g(1), g(2)] == [1, 2]
  assert cell_get(told) == %i[native native]
end

test "a trap in the native program is answered by the slow way"
  f = racing(0, 0, (_xs) -> nil, (x) -> x + 1)
  assert f(1) == 2
end

def sample(name, body)
  {name:, params: [["n", :int]], ret: :int, body: first(read_forms(body))}
end

test "a piece brings every function it reaches, and none when one has no piece"
  known = {
    "a" => sample("a", "(b (a n))"),
    "b" => sample("b", "(+ n 1)"),
    "c" => sample("c", "(d n)")
  }
  piece = (n) -> get(known, n)
  named = (n) -> member?(n, %w[a b c d])
  assert map((d) -> d.name, pieces("a", piece, named)) == %w[a b]
  assert pieces("c", piece, named).nil?
  assert worth?(known["a"])
  assert not worth?(known["b"])
end

LOOP = "(let ((s 0) (i 0)) (begin (while (< i n) (begin (set! s (wrapping_add s i)) (set! i (wrapping_add i 1)))) s))"

test "a loop is forged once and answers as the slow way; what cannot be forged stays", {
  kind: :integration,
  allow: %i[entropy filesystem process]
}
  limits = {small_cycles: 0, start_ms: 0}
  why = cell([])
  told = (t) -> cell_put(why, cons(t, cell_get(why)))
  slow = (n) -> n * (n - 1) / 2
  f = quickened("kaji", [sample("f", LOOP)], limits, told, slow)
  if tsugiki::tanzou::runs_here?
    assert [f(10), f(100)] == [45, 4950]
  else
    assert smithed("kaji", [sample("f", LOOP)], told).params == [:int]
  end
  g = quickened("kaji", [sample("g", "(said n)")], limits, told, slow)
  assert g(10) == 45
  assert length(cell_get(why)) == 1
end
