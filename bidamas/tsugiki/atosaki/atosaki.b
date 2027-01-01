@moduledoc """
atosaki (後先, what came before and what comes after): where a guest's calls stand, so a fault can say the way it came. Each call is a frame that knows the one before it and the line it is on. A call that a fault leaves does no work: whoever catches the fault reads the frames still above it and puts the stack back.

    row(entered(stack, "main", 3)).line #=> 3

A guest that asks for its frames only now and then pays for them only where it asks: its lowering marks calls and bodies (`at_line`, `in_body`), and `traced` leaves frames in the functions that may lead to one that reads them.
"""

use("retsu", %i[first rest])
use("tsugiki/kumiki", %i[begin_of call_rt sym])

@doc """
stack: a place for the frames of a running program, with none yet.
"""
def stack()
  {now: cell(nil), count: cell(0)}
end

@doc """
entered: a new frame on top: `of` is what the guest says of the call, `line` where it starts.
"""
def entered(s, of, line)
  f = standing(s, of, cell(line))
  again_in(s, f)
end

@doc """
standing: a frame that is on no stack yet, for a body that starts later; its line is what `at` holds.
"""
def standing(s, of, at)
  id = cell_get(s.count) + 1
  cell_put(s.count, id)
  {id:, of:, at:, back: cell(nil), deep: cell(0)}
end

@doc """
again_in: a frame that was left goes on, called from where the program is now.
"""
def again_in(s, f)
  b = cell_get(s.now)
  cell_put(f.back, b)
  cell_put(
    f.deep,
    if b.nil?
      1
    else
      cell_get(b.deep) + 1
    end
  )
  cell_put(s.now, f)
  f
end

@doc """
left: the frame on top is done.
"""
def left(s)
  f = cell_get(s.now)
  if not f.nil?
    cell_put(s.now, cell_get(f.back))
  end
  nil
end

@doc """
now: the frame on top, nil when the program is in none.
"""
def now(s)
  cell_get(s.now)
end

@doc """
back_to: the stack as it was when `f` was on top, for a fault that is caught and forgotten.
"""
def back_to(s, f)
  cell_put(s.now, f)
  nil
end

@doc """
deep: how many calls a frame has under it, itself counted.
"""
def deep(f)
  cell_get(f.deep)
end

@doc """
row: a frame as it stands: what the guest says of it and its line.
"""
def row(f)
  {of: f.of, line: cell_get(f.at), frame: f}
end

@doc """
came_by: the frames from `base` up to the top, `base` first, and the stack put back to `base`. With no base, every frame.
"""
def came_by(s, base)
  rows = down_to(cell_get(s.now), base, [])
  cell_put(s.now, base)
  rows
end

def down_to(f, base, acc)
  if f.nil?
    acc
  elsif not base.nil? and f.id == base.id
    cons(row(f), acc)
  else
    down_to(cell_get(f.back), base, cons(row(f), acc))
  end
end

@doc """
over: the frame `n` calls before the top, or nil.
"""
def over(s, n)
  steps_back(cell_get(s.now), n)
end

def steps_back(f, n)
  if n == 0 or f.nil?
    f
  else
    steps_back(cell_get(f.back), n - 1)
  end
end

AT = sym("at·line")

ENDS = sym("ends·line")

IN = sym("in·body")

@doc """
at_line: a call as it is lowered, with the line it stands on.
"""
def at_line(line, call)
  [AT, line, call]
end

@doc """
ends_at: a call that raises a fault, with its line, which is noted wherever a frame is: who reads the frames later sees where the fault began.
"""
def ends_at(line, call)
  [ENDS, line, call]
end

@doc """
in_body: a function's body as it is lowered, with what the guest says of the function: a list of plain values.
"""
def in_body(of, body)
  [IN, of, body]
end

@doc """
unmarked: a call without the line it stands on, if it has one.

    unmarked(at_line(3, 1)) #=> 1
"""
def unmarked(f)
  if list?(f) and f != [] and (f[0] == AT or f[0] == ENDS)
    f[2]
  else
    f
  end
end

@doc """
traced: a program's rows, each a name and its form, without marks, and with frames in the bodies that may lead to one of `roots`. `asks` gives the name a form asks for only while the program runs, or nil, and `ways` the rows that name may mean. The form calls `rt-enter` with what is said of a function, `rt-leave` with its frame, and `rt-line` with its frame and a line.
"""
def traced(rows, roots, ways, asks)
  names = reduce((m, r) -> assoc(m, to_s(r[0]), true), {}, rows)
  there = filter((n) -> get(names, n) == true, roots)
  if there == []
    map((r) -> [r[0], plain(r[1])], rows)
  else
    asked_by = reduce(
      (m, r) -> turned(m, to_s(r[0]), map_entries(said_in({}, r[1], asks))),
      reduce((m, kv) -> led(m, kv[0], kv[1]), {}, map_entries(ways)),
      rows
    )
    known = reached({}, there, asked_by)
    count = cell(0)
    t = {known:, asks:, count:}
    map((r) -> [r[0], framed(t, r[1], nil)], rows)
  end
end

def turned(m, by, said)
  reduce((m2, kv) -> noted(m2, kv[0], by), m, said)
end

def led(m, asked, names)
  reduce((m2, n) -> noted(m2, n, asked), m, names)
end

def noted(m, name, by)
  assoc(m, name, cons(by, get(m, name) or []))
end

def reached(known, todo, asked_by)
  if todo == []
    known
  elsif get(known, first(todo)) == true
    reached(known, rest(todo), asked_by)
  else
    n = first(todo)
    reached(
      assoc(known, n, true),
      append(get(asked_by, n) or [], rest(todo)),
      asked_by
    )
  end
end

@doc """
said_in: the names a form has in it, and those it asks for while it runs.
"""
def said_in(acc, f, asks)
  if symbol?(f)
    assoc(acc, to_s(f), true)
  elsif list?(f) and f != []
    asked = asks(f)
    reduce(
      (m, x) -> said_in(m, x, asks),
      if asked.nil?
        acc
      else
        assoc(acc, asked, true)
      end,
      f
    )
  else
    acc
  end
end

def leads?(t, f)
  asks = t.asks
  if symbol?(f)
    get(t.known, to_s(f)) == true
  elsif list?(f) and f != []
    asked = asks(f)
    asked != nil and get(t.known, asked) == true or any?((x) -> leads?(t, x), f)
  else
    false
  end
end

@doc """
plain: a form without marks.

    plain(at_line(3, [in_body(["f"], 1), 2])) #=> [1, 2]
"""
def plain(f)
  if not list?(f) or f == []
    f
  elsif member?(f[0], [AT, ENDS, IN])
    plain(f[2])
  else
    map(plain, f)
  end
end

def framed(t, f, frame)
  if not list?(f) or f == []
    f
  elsif f[0] == IN
    if leads?(t, f[2])
      own = named(t, "fr")
      r = named(t, "fv")
      [
        sym("let*"),
        [[own, call_rt("enter", f[1])], [r, framed(t, f[2], own)]],
        begin_of([call_rt("leave", [own]), r])
      ]
    else
      plain(f[2])
    end
  elsif f[0] == AT or f[0] == ENDS
    if frame.nil? or f[0] == AT and not goes_on?(t, f[2][0])
      framed(t, f[2], frame)
    else
      lined(t, f[1], map((x) -> framed(t, x, frame), f[2]), frame)
    end
  else
    map((x) -> framed(t, x, frame), f)
  end
end

def named(t, mark)
  n = cell_get(t.count) + 1
  cell_put(t.count, n)
  sym("#{mark}·#{to_s(n)}")
end

@doc """
goes_on?: whether what a call names may lead to a reader of frames; a function that only the running program knows may.
"""
def goes_on?(t, head)
  asks = t.asks
  if symbol?(head)
    get(t.known, to_s(head)) == true
  elsif list?(head) and head != []
    asked = asks(head)
    asked.nil? or get(t.known, asked) == true
  else
    true
  end
end

@doc """
lined: a call after its line is noted: an argument that notes a line of its own is worked out before.
"""
def lined(t, line, call, frame)
  note = call_rt("line", [frame, line])
  if any?((x) -> notes?(x, frame), rest(call))
    held = map(
      fn(x)
        if list?(x) and x != []
          [named(t, "fa"), x]
        else
          [nil, x]
        end
      end,
      call
    )
    [
      sym("let*"),
      filter((h) -> h[0] != nil, held),
      begin_of([note, map((h) -> h[0] or h[1], held)])
    ]
  else
    begin_of([note, call])
  end
end

def notes?(f, frame)
  list?(f) and
    f != [] and
    (
      f[0] == sym("rt-line") and f[1] == frame or
      any?((x) -> notes?(x, frame), f)
    )
end

def inspected(f)
  if list?(f)
    "(#{join(map(inspected, f), " ")})"
  else
    to_s(f)
  end
end

test "only what may lead to a reader of frames gets one"
  f = sym("f")
  g = sym("g")
  h = sym("h")
  rows = [
    [sym("read"), 1],
    [
      f,
      [
        sym("lambda"),
        [],
        in_body(["f"], [ends_at(5, [1]), at_line(4, [sym("read")])])
      ]
    ],
    [g, [sym("lambda"), [], in_body(["g"], at_line(7, [f, at_line(8, [f])]))]],
    [h, [sym("lambda"), [], in_body(["h"], ends_at(9, [sym("list"), 2]))]]
  ]
  out = traced(rows, ["read"], {}, (_f) -> nil)
  assert out[3][1] == [sym("lambda"), [], [sym("list"), 2]]
  assert contains?(
    inspected(out[1][1]),
    "(begin (rt-line fr·1 5) (1)) (begin (rt-line fr·1 4)"
  )
  assert contains?(inspected(out[2][1]), "(rt-line fr·3 7) (f fa·")
  assert traced(rows, ["none"], {}, (_f) -> nil)[1][1] ==
    [sym("lambda"), [], [[1], [sym("read")]]]
end

test "a name that is asked for while the program runs leads on too"
  rows = [
    [sym("read"), 1],
    [sym("m"), in_body(["m"], at_line(2, [sym("read")]))],
    [
      sym("u"),
      in_body(["u"], at_line(3, [[sym("rt-way"), sym("o"), "Say"], 1]))
    ],
    [
      sym("v"),
      in_body(["v"], at_line(3, [[sym("rt-way"), sym("o"), "Not"], 1]))
    ]
  ]
  asks = fn(f)
    if f[0] == sym("rt-way")
      f[2]
    end
  end
  out = traced(rows, ["read"], {"Say" => ["m"]}, asks)
  assert contains?(inspected(out[2][1]), "rt-line")
  assert out[3][1] == [[sym("rt-way"), sym("o"), "Not"], 1]
  assert plain([]) == []
end

test "a frame that is left gives back the one before"
  s = stack
  a = entered(s, "a", 1)
  entered(s, "b", 5)
  assert over(s, 1).of == "a"
  assert deep(now(s)) == 2
  assert over(s, 2).nil?
  left(s)
  assert now(s).of == a.of
  left(s)
  left(s)
  assert now(s).nil?
end

test "the way a fault came is read once, and the stack is whole again"
  s = stack
  a = entered(s, "a", 1)
  b = entered(s, "b", 5)
  cell_put(a.at, 2)
  cell_put(b.at, 6)
  assert map((r) -> [r.of, r.line], came_by(s, a)) == [["a", 2], ["b", 6]]
  assert now(s).of == "a"
  assert map((r) -> r.of, came_by(s, nil)) == ["a"]
  assert came_by(s, nil) == []
  back_to(s, a)
  assert deep(now(s)) == 1
end

test "a frame that goes on again is called from where the program is"
  s = stack
  g = entered(s, "g", 1)
  left(s)
  entered(s, "h", 9)
  again_in(s, g)
  assert over(s, 1).of == "h"
end
