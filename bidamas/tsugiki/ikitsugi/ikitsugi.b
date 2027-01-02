@moduledoc """
ikitsugi (息継ぎ, taking a breath): a lowered program that can stop anywhere and go on later. The cut is made in the form itself, after a guest's own compiler is done with it: a function that may wait gets a twin, `name~`, which takes one more argument, what to do with its answer, and gives back what runs next or nil when it waits. A function that never waits stays as it is and loses no speed.

The other half is the turns: `now` runs a twin to its end from ordinary code, `start` makes one more thread, `park` is what a word that waits gives back.

    law = {stops: {"rt-ask" => "rt-ask-on"}, holds: {}, starts: [], ways: {}}
    form = [sym("let*"), [[sym("f"), 0]], [sym("set!"), sym("f"), fun_of([], call_rt("ask", []))]]
    length(cut(form, law)) #=> 3
"""

use("retsu", %i[find_first first rest])

use(
  "tsugiki/kumiki",
  %i[begin_of call_rt fun_of if_of let_in list_of sym thunk]
)

@doc """
cut: a program's form with a twin for each function that may wait. The law says which words of the runtime do: `stops` names the word that waits and its twin; `holds` a word that runs the function it is given, such as a cleanup, and its twin; `starts` the words that keep a function for later; `ways` a word that finds a method, whose twin gives both the function and its twin. A function value of the guest is `(list plain nil)`, and its twin goes in the second place.
"""
def cut(form, law)
  own = names_of(law)
  us = units(form, own, [])
  seen = coloured(us, {names: {}, counts: {}, methods: {}})
  if seen.names == {} and seen.counts == {}
    form
  else
    c = {law: own, seen:, count: cell(0)}
    [
      sym("let*"),
      map((n) -> [twin(n), 0], map(first, map_entries(seen.names))),
      cleaned(c, form)
    ]
  end
end

def names_of(law)
  {
    stops: named_by(law.stops),
    holds: named_by(law.holds),
    starts: law.starts,
    ways: named_by(law.ways)
  }
end

def named_by(rows)
  reduce((m, kv) -> assoc(m, to_s(kv[0]), sym(kv[1])), {}, map_entries(rows))
end

def twin(name)
  sym("#{name}~")
end

def lambda?(f)
  list?(f) and length(f) == 3 and f[0] == sym("lambda")
end

def head_name(f)
  if list?(f) and f != [] and symbol?(f[0])
    to_s(f[0])
  else
    ""
  end
end

@doc """
pair_of: the function a guest's function value is made from, `(list plain nil)`; nil when the form is no such value.
"""
def pair_of(f)
  if list?(f) and
      length(f) == 3 and
      f[0] == sym("list") and
      f[2].nil? and
      (symbol?(f[1]) or list?(f[1]))
    f[1]
  end
end

@doc """
way_called: the method a call asks an object for, `((way object "name") …)`; nil when it is another call.
"""
def way_called(f, law)
  h = first(f)
  if list?(h) and length(h) == 3 and get(law.ways, head_name(h)) != nil
    h[2]
  end
end

@doc """
value_called: the function value a call takes its function from, `((nth 0 value) …)`; nil when it is another call.
"""
def value_called(f)
  h = first(f)
  if list?(h) and length(h) == 3 and h[0] == sym("nth") and h[1] == 0
    h[2]
  end
end

@doc """
asks: what a body needs of others: whether it waits by itself, the functions it calls by name, the counts of arguments it calls function values with, and the methods it asks for. What stands in a function within is that function's own.
"""
def asks(f, law, acc)
  if not list?(f) or f == [] or lambda?(f)
    acc
  else
    n = head_name(f)
    here = if get(law.stops, n) != nil and not at_once?(f)
      {**acc, waits: true}
    elsif symbol?(f[0])
      {**acc, names: assoc(acc.names, n, true)}
    elsif list?(f[0]) and f[0] != []
      m = way_called(f, law)
      if m != nil
        {**acc, methods: assoc(acc.methods, m, true)}
      elsif value_called(f) != nil
        {**acc, counts: assoc(acc.counts, length(f) - 1, true)}
      else
        acc
      end
    else
      acc
    end
    inner = if get(law.holds, n) != nil or
        member?(n, law.starts) and f[1] != nil and length(f) == 3
      reduce(
        fn(a, x)
          if lambda?(x)
            asks(x[2], law, a)
          else
            a
          end
        end,
        here,
        f
      )
    else
      here
    end
    reduce((a, x) -> asks(x, law, a), inner, f)
  end
end

@doc """
at_once?: whether a word that may wait is asked not to: its last argument is `true`.
"""
def at_once?(f)
  f[length(f) - 1] == true
end

NOTHING_ASKED = {waits: false, names: {}, counts: {}, methods: {}}

@doc """
units: every function of a form: the name it is given, when it has one, the count of its parameters when it is a value, and what its body asks.
"""
def units(f, law, acc)
  if not list?(f) or f == []
    acc
  elsif f[0] == sym("set!") and lambda?(f[2])
    units(
      f[2][2],
      law,
      cons(
        {name: to_s(f[1]), count: nil, asks: asks(f[2][2], law, NOTHING_ASKED)},
        acc
      )
    )
  elsif pair_of(f) != nil
    x = pair_of(f)
    if symbol?(x)
      cons({name: nil, count: :named, asks: asks([x], law, NOTHING_ASKED)}, acc)
    elsif lambda?(x)
      units(
        x[2],
        law,
        cons(
          {
            name: nil,
            count: length(x[1]),
            asks: asks(x[2], law, NOTHING_ASKED)
          },
          acc
        )
      )
    elsif length(x) == 2 and lambda?(x[1])
      units(
        x[1][2],
        law,
        cons(
          {
            name: nil,
            count: length(x[1][1]),
            asks: asks(x[1][2], law, NOTHING_ASKED)
          },
          acc
        )
      )
    else
      units(x, law, acc)
    end
  else
    reduce((a, x) -> units(x, law, a), acc, f)
  end
end

@doc """
waits?: whether a body that asks this may wait, by what is known to.
"""
def waits?(a, seen)
  a.waits or
    any_in?(a.names, seen.names) or
    any_in?(a.counts, seen.counts) or
    any_in?(a.methods, seen.methods)
end

def any_in?(asked, known)
  known != {} and any?((kv) -> get(known, kv[0]) == true, map_entries(asked))
end

@doc """
coloured: the functions that may wait: those that do, and those that call one, until no more are found. A value named by a function has as many parameters as any call may give it, so it counts for each.
"""
def coloured(us, seen)
  more = reduce(
    fn(s, u)
      if waits?(u.asks, seen)
        a = if u.name != nil
          named_seen(s, u.name)
        else
          s
        end
        if integer?(u.count)
          {**a, counts: assoc(a.counts, u.count, true)}
        elsif u.count == :named
          {
            **a,
            counts: reduce((m, n) -> assoc(m, n, true), a.counts, range(12))
          }
        else
          a
        end
      else
        s
      end
    end,
    seen,
    us
  )
  if more == seen
    seen
  else
    coloured(us, more)
  end
end

@doc """
named_seen: a function by its name, and as the method it is when its name ends in `.method`.
"""
def named_seen(s, name)
  parts = split(name, ".")
  {
    **s,
    names: assoc(s.names, name, true),
    methods: if length(parts) > 1
      assoc(s.methods, parts[length(parts) - 1], true)
    else
      s.methods
    end
  }
end

@doc """
stops_here?: whether a form itself may wait, what stands in a function within left out: `asks` and `waits?` at once, over at the first thing that may.
"""
def stops_here?(c, f)
  if not list?(f) or f == [] or lambda?(f)
    false
  else
    n = head_name(f)
    waits_at?(c, f, n) or
      (
        get(c.law.holds, n) != nil or
        member?(n, c.law.starts) and f[1] != nil and length(f) == 3
      ) and any?((x) -> lambda?(x) and stops_here?(c, x[2]), f) or
      any?((x) -> list?(x) and stops_here?(c, x), f)
  end
end

def waits_at?(c, f, n)
  if get(c.law.stops, n) != nil and not at_once?(f)
    true
  elsif symbol?(f[0])
    get(c.seen.names, n) == true
  elsif list?(f[0]) and f[0] != []
    m = way_called(f, c.law)
    if m != nil
      get(c.seen.methods, m) == true
    else
      value_called(f) != nil and get(c.seen.counts, length(f) - 1) == true
    end
  else
    false
  end
end

def fresh(c, base)
  n = cell_get(c.count) + 1
  cell_put(c.count, n)
  sym("#{base}~#{to_s(n)}")
end

@doc """
cleaned: a form that never waits by itself, with a twin beside each function in it that may.
"""
def cleaned(c, f)
  if not list?(f) or f == []
    f
  elsif f[0] == sym("set!") and lambda?(f[2]) and stops_here?(c, f[2][2])
    begin_of(
      [
        [sym("set!"), twin(to_s(f[1])), stepping(c, f[2])],
        [sym("set!"), f[1], plain_of(c, f[2][1], twin(to_s(f[1])))]
      ]
    )
  elsif pair_of(f) != nil
    paired(c, f, pair_of(f))
  elsif member?(head_name(f), c.law.starts) and lambda?(f[length(f) - 1])
    append(
      map((x) -> cleaned(c, x), take(length(f) - 1, f)),
      [kept_later(c, f[length(f) - 1])]
    )
  elsif lambda?(f)
    if stops_here?(c, f[2])
      on = fresh(c, "on")
      let_in(on, stepping(c, f), plain_of(c, f[1], on))
    else
      fun_of(f[1], cleaned(c, f[2]))
    end
  else
    map((x) -> cleaned(c, x), f)
  end
end

@doc """
kept_later: a function some word keeps, as the pair of it and its twin: the twin alone when it may wait.
"""
def kept_later(c, x)
  if stops_here?(c, x[2])
    list_of([nil, stepping(c, x)])
  else
    list_of([cleaned(c, x), nil])
  end
end

def paired(c, f, x)
  if symbol?(x)
    if get(c.seen.names, to_s(x)) == true
      list_of([x, twin(to_s(x))])
    else
      f
    end
  elsif lambda?(x)
    if stops_here?(c, x[2])
      on = fresh(c, "on")
      let_in(on, stepping(c, x), list_of([plain_of(c, x[1], on), on]))
    else
      list_of([cleaned(c, x), nil])
    end
  elsif length(x) == 2 and
      lambda?(x[1]) and
      get(c.law.holds, head_name(x)) != nil and
      stops_here?(c, x[1][2])
    on = fresh(c, "on")
    let_in(
      on,
      stepping(c, x[1]),
      list_of(
        [[x[0], plain_of(c, x[1][1], on)], [get(c.law.holds, head_name(x)), on]]
      )
    )
  else
    list_of([cleaned(c, x), nil])
  end
end

@doc """
plain_of: a function that may wait, for a caller that cannot: its twin run to the end.
"""
def plain_of(_c, params, on)
  k = sym("k~")
  fun_of(params, call_rt("now", [fun_of([k], cons(on, append(params, [k])))]))
end

def stepping(c, f)
  k = fresh(c, "k")
  fun_of(append(f[1], [k]), steps(c, f[2], {s: k, back: true}))
end

@doc """
LAST: the name a step gives its value when only the next step hands it on: the value is worked out in the step it belongs to, so no other thread runs between an effect and what the same function did before it.
"""
LAST = sym("last~")

@doc """
given: a value handed to what comes next, `k`: a name to call, or a function that writes the rest of the form around the value.
"""
def given(k, v)
  if k[:s].nil?
    f = k.f
    f(v)
  elsif k.back and list?(v) and not lambda?(v)
    let_in(LAST, v, thunk([k.s, LAST]))
  elsif k.back
    thunk([k.s, v])
  else
    [k.s, v]
  end
end

@doc """
joined: write a form that hands its value on in more than one place, while what comes next is written once.
"""
def joined(c, k, body)
  if k[:s] != nil
    body(k)
  else
    j = fresh(c, "j")
    v = fresh(c, "v")
    let_in(j, fun_of([v], given(k, v)), body({s: j, back: false}))
  end
end

def atom?(f)
  not list?(f) or f == []
end

@doc """
steps: a form as steps that end in `k`.
"""
def steps(c, f, k)
  if atom?(f) or lambda?(f) or pair_of(f) != nil or not stops_here?(c, f)
    given(k, cleaned(c, f))
  else
    h = head_name(f)
    if h == "begin"
      in_turn(c, rest(f), k)
    elsif h == "let" or h == "let*"
      rows_first(c, f[1], f[2], k)
    elsif h == "if"
      joined(
        c,
        k,
        fn(j)
          steps(
            c,
            f[1],
            {f: (v) -> if_of(v, steps(c, f[2], j), steps(c, f[3], j))}
          )
        end
      )
    elsif h == "set!"
      steps(
        c,
        f[2],
        {f: (v) -> begin_of([[sym("set!"), f[1], v], given(k, nil)])}
      )
    elsif h == "while"
      loop = fresh(c, "loop")
      let_in(
        loop,
        0,
        begin_of(
          [
            [
              sym("set!"),
              loop,
              thunk(
                steps(
                  c,
                  f[1],
                  {
                    f: fn(v)
                      if_of(
                        v,
                        steps(c, f[2], {f: (w) -> after(w, loop)}),
                        given(k, nil)
                      )
                    end
                  }
                )
              )
            ],
            loop
          ]
        )
      )
    else
      called(c, f, h, k)
    end
  end
end

@doc """
after: a form's value dropped, and what follows it.
"""
def after(v, more)
  if atom?(v)
    more
  else
    begin_of([v, more])
  end
end

def in_turn(c, fs, k)
  if length(fs) == 1
    steps(c, fs[0], k)
  else
    n = find_first(
      (i) -> list?(fs[i]) and not lambda?(fs[i]) and stops_here?(c, fs[i]),
      range(length(fs))
    )
    if n.nil?
      begin_of(
        append(
          map((x) -> cleaned(c, x), take(length(fs) - 1, fs)),
          [given(k, cleaned(c, fs[length(fs) - 1]))]
        )
      )
    elsif n > 0
      begin_of(
        append(
          map((x) -> cleaned(c, x), take(n, fs)),
          [in_turn(c, drop(n, fs), k)]
        )
      )
    else
      steps(c, fs[0], {f: (v) -> after(v, in_turn(c, rest(fs), k))})
    end
  end
end

def rows_first(c, rows, body, k)
  n = find_first((i) -> stops_here?(c, rows[i][1]), range(length(rows)))
  if n.nil?
    [sym("let*"), map((r) -> [r[0], cleaned(c, r[1])], rows), steps(c, body, k)]
  else
    inner = steps(
      c,
      rows[n][1],
      {
        f: fn(v)
          more = drop(n + 1, rows)
          let_in(
            rows[n][0],
            v,
            if more == []
              steps(c, body, k)
            else
              rows_first(c, more, body, k)
            end
          )
        end
      }
    )
    if n == 0
      inner
    else
      [sym("let*"), map((r) -> [r[0], cleaned(c, r[1])], take(n, rows)), inner]
    end
  end
end

@doc """
ready: arguments worked out in their order, each as a value that may stand in the form more than once when `all` asks for that, and then the form of what is done with them.
"""
def ready(c, args, all, body)
  last_stop = reduce(
    fn(m, i)
      if list?(args[i]) and not lambda?(args[i]) and stops_here?(c, args[i])
        i
      else
        m
      end
    end,
    -1,
    range(length(args))
  )
  ready_from(c, args, 0, last_stop, all, [], body)
end

def ready_from(c, args, i, last_stop, all, acc, body)
  if i == length(args)
    body(reverse(acc))
  else
    a = args[i]
    go_on = fn(v)
      ready_from(c, args, i + 1, last_stop, all, cons(v, acc), body)
    end
    named = fn(v)
      if atom?(v) or not all and i >= last_stop
        go_on(v)
      else
        n = fresh(c, "a")
        let_in(n, v, go_on(n))
      end
    end
    if i <= last_stop and list?(a) and not lambda?(a) and stops_here?(c, a)
      steps(c, a, {f: named})
    else
      named(cleaned(c, a))
    end
  end
end

def called(c, f, h, k)
  on = get(c.law.stops, h)
  held = get(c.law.holds, h)
  if on != nil and not at_once?(f)
    ready(c, rest(f), false, (xs) -> cons(on, append(xs, [next_of(c, k)])))
  elsif held != nil and any?((x) -> lambda?(x) and stops_here?(c, x[2]), f)
    cons(
      held,
      append(
        map(
          fn(i)
            if i == 0 and lambda?(f[1])
              stepping(c, f[1])
            else
              cleaned(c, f[i + 1])
            end
          end,
          range(length(f) - 1)
        ),
        [next_of(c, k)]
      )
    )
  elsif symbol?(f[0]) and get(c.seen.names, h) == true
    ready(c, rest(f), false, (xs) -> cons(twin(h), append(xs, [next_of(c, k)])))
  elsif list?(f[0]) and
      way_called(f, c.law) != nil and
      get(c.seen.methods, way_called(f, c.law)) == true
    way = f[0]
    ready(
      c,
      cons(way[1], rest(f)),
      true,
      fn(xs)
        either(c, [get(c.law.ways, head_name(way)), xs[0], way[2]], rest(xs), k)
      end
    )
  elsif list?(f[0]) and
      value_called(f) != nil and
      get(c.seen.counts, length(f) - 1) == true
    ready(
      c,
      cons(value_called(f), rest(f)),
      true,
      (xs) -> either(c, xs[0], rest(xs), k)
    )
  elsif member?(h, c.law.starts) and lambda?(f[length(f) - 1])
    ready(
      c,
      take(length(f) - 2, rest(f)),
      false,
      fn(xs)
        given(k, cons(f[0], append(xs, [kept_later(c, f[length(f) - 1])])))
      end
    )
  elsif list?(f[0])
    ready(c, f, false, (xs) -> given(k, xs))
  else
    ready(c, rest(f), false, (xs) -> given(k, cons(f[0], xs)))
  end
end

@doc """
either: a call of a function value by its twin when it has one.
"""
def either(c, value, args, k)
  h = fresh(c, "h")
  let_in(
    h,
    value,
    joined(
      c,
      k,
      fn(j)
        if_of(
          [sym("nth"), 1, h],
          cons([sym("nth"), 1, h], append(args, [next_of(c, j)])),
          given(j, cons([sym("nth"), 0, h], args))
        )
      end
    )
  )
end

@doc """
next_of: what comes next as a function a twin calls with its answer.
"""
def next_of(c, k)
  if k[:s] != nil
    k.s
  else
    v = fresh(c, "v")
    fun_of([v], given(k, v))
  end
end

@doc """
thread: one thread of a program: what stands ready to take a fault, newest first, and what the guest keeps for it.
"""
def thread(own)
  {guards: cell([]), kept: cell(nil), own:}
end

NOW = cell(nil)

QUEUE = cell([[], []])

@doc """
current: the thread that runs now; nil outside of every one.
"""
def current()
  cell_get(NOW)
end

@doc """
later: let a step of a thread run when its turn comes.
"""
def later(t, f)
  q = cell_get(QUEUE)
  cell_put(QUEUE, [q[0], cons([t, f], q[1])])
  nil
end

def next_turn()
  q = cell_get(QUEUE)
  if q[0] != []
    cell_put(QUEUE, [rest(q[0]), q[1]])
    first(q[0])
  elsif q[1] != []
    xs = reverse(q[1])
    cell_put(QUEUE, [rest(xs), []])
    first(xs)
  end
end

@doc """
start: one more thread, whose first step is `f`.
"""
def start(f)
  later(thread(true), f)
end

@doc """
guarded: let `take_fault` answer the next step when the thread's own code raises, until `unguarded`.
"""
def guarded(take_fault)
  t = cell_get(NOW)
  cell_put(t.guards, cons(take_fault, cell_get(t.guards)))
  nil
end

def unguarded()
  t = cell_get(NOW)
  cell_put(t.guards, rest(cell_get(t.guards)))
  nil
end

STEP = eval(
  first(
    read_forms("(lambda (f n) (let ((i 0)) (begin (while (if (nil? f) false (< i n)) (begin (set! f (f)) (set! i (+ i 1)))) f)))")
  )
)

SPIN = eval(first(read_forms("(lambda (go) (while (go) 0))")))

@doc """
TURN: how many steps a thread runs before the next one has its turn.
"""
TURN = cell(200)

def stepped(t, f)
  STEP(f, cell_get(TURN))
rescue e
  faulted(t, e)
end

def faulted(t, e)
  held = cell_get(t.guards)
  if held == []
    if t.own
      raise(:thread_fault, e.message, {data: {fault: e}})
    end
    raise(e)
  end
  cell_put(t.guards, rest(held))
  take_fault = first(held)
  () -> take_fault(e)
end

@doc """
CHANGED: what a guest does when a thread's turn starts and when it ends: two functions of the thread.
"""
CHANGED = cell([(_t) -> nil, (_t) -> nil])

def turn(row)
  outer = cell_get(NOW)
  t = row[0]
  hands = cell_get(CHANGED)
  hands[0](t)
  cell_put(NOW, t)
  more = begin
    stepped(t, row[1])
  rescue e
    back_to(t, outer, e)
  end
  hands[1](t)
  cell_put(NOW, outer)
  if more != nil
    later(t, more)
  end
  true
end

def back_to(t, outer, e)
  hands = cell_get(CHANGED)
  hands[1](t)
  cell_put(NOW, outer)
  raise(e)
end

@doc """
now: run a function that takes what to do with its answer, and give that answer; the other threads run while it waits.

    now((k) -> k(7)) #=> 7
"""
def now(f)
  got = cell(nil)
  k = fn(v)
    cell_put(got, [v])
    nil
  end
  first_turn = [thread(false), () -> f(k)]
  turn(first_turn)
  if cell_get(got).nil?
    SPIN(
      fn()
        if cell_get(got) != nil
          false
        else
          row = next_turn
          if row.nil?
            idle
          else
            turn(row)
          end
        end
      end
    )
  end
  first(cell_get(got))
end

@doc """
IDLE: what is done when every thread waits: it answers true when something may have changed.
"""
IDLE = cell(() -> false)

def idle()
  f = cell_get(IDLE)
  if not f()
    raise(:all_wait, "every thread waits")
  end
  true
end

LAW = {
  stops: {"rt-ask" => "rt-ask-on"},
  holds: {},
  starts: ["rt-go"],
  ways: {"rt-way" => "rt-way-on"}
}

def written(text)
  empties(first(read_forms(text)))
end

def empties(f)
  if list?(f)
    map(empties, f)
  elsif f == sym("nil")
    nil
  else
    f
  end
end

@doc """
answered: run a form's function `main` with a word that waits a turn before it gives its number back, doubled.
"""
def answered(text, said)
  form = written(text)
  words = {
    "rt-ask-on" => fn(n, k)
      t = current
      later(t, () -> k(n * 2))
    end,
    "rt-ask" => fn(n)
      now(
        fn(k)
          t = current
          later(t, () -> k(n * 2))
        end
      )
    end,
    "rt-now" => now,
    "rt-go" => (p) -> start(() -> p[1]((_v) -> nil)),
    "rt-say" => fn(x)
      cell_put(said, append(cell_get(said), [x]))
      nil
    end
  }
  whole = cut(form, LAW)
  names = tsugiki::kumiki::symbols(whole, ["rt-"])
  f = tsugiki::kumiki::bound(whole, names, (n) -> get(words, n))
  f()
end

test "a function that waits goes on where it stopped"
  text = join(
    [
      "(let* ((f 0) (main 0)) (begin",
      "(set! f (lambda (n) (let ((t 0)) (begin (while (< t n) (set! t (+ t (rt-ask 1)))) t))))",
      "(set! main (lambda () (+ (f 5) (* 100 (f 3)))))",
      "main))"
    ],
    " "
  )
  assert answered(text, cell([])) == 406
end

test "a function that never waits is left alone"
  form = first(
    read_forms("(let* ((f 0)) (begin (set! f (lambda (n) (+ n 1))) f))")
  )
  assert cut(form, LAW) == form
end

test "threads run while another waits"
  said = cell([])
  text = join(
    [
      "(let* ((main 0)) (begin",
      "(set! main (lambda () (begin",
      "(rt-go (lambda () (begin (rt-say 1) (rt-ask 1) (rt-say 3))))",
      "(rt-ask 1)",
      "(rt-say 2)",
      "(rt-ask 1)",
      "(rt-ask 1)",
      "7)))",
      "main))"
    ],
    " "
  )
  assert answered(text, said) == 7
  assert cell_get(said) == [1, 2, 3]
end

test "a function value brings its twin"
  text = join(
    [
      "(let* ((twice 0) (main 0)) (begin",
      "(set! twice (lambda (g x) ((nth 0 g) ((nth 0 g) x))))",
      "(set! main (lambda () (+ (twice (list (lambda (x) (rt-ask x)) nil) 3) (twice (list (lambda (x) (+ x 1)) nil) 3))))",
      "main))"
    ],
    " "
  )
  assert answered(text, cell([])) == 17
end

test "both sides of a choice go on to the same place"
  text = join(
    [
      "(let* ((main 0)) (begin",
      "(set! main (lambda () (let* ((a (if (< (rt-ask 1) 3) (rt-ask 5) 1)) (b (if (< 5 (rt-ask 1)) (rt-ask 5) 1))) (list a b))))",
      "main))"
    ],
    " "
  )
  assert answered(text, cell([])) == [10, 1]
end

test "waiting for nothing is told"
  kind = begin
    now((_k) -> nil)
  rescue e
    e.kind
  end
  assert kind == :all_wait
end

test "a fault goes to the guard that stands ready"
  r = now(
    fn(k)
      guarded((e) -> k(e.kind))
      later(current, () -> raise(:mine, "why"))
    end
  )
  assert r == :mine
end

test "a guard taken down no longer answers, and the thread that ran before is the one that runs again"
  before = cell_get(NOW)
  kind = begin
    now(
      fn(k)
        guarded((e) -> k(e.kind))
        unguarded
        raise(:mine, "why")
      end
    )
  rescue e
    e.kind
  end
  assert kind == :mine
  assert cell_get(NOW) == before
end

test "the last effect of a function runs in the same turn as what comes before it"
  text = join(
    [
      "(let* ((hold 0) (main 0)) (begin",
      "(set! hold (lambda (n) (if (< n 0) (rt-ask 1) (rt-say n))))",
      "(set! main (lambda () (begin",
      "(rt-go (lambda () (begin (rt-say 3) (rt-ask 1) (rt-say 4) (rt-ask 1) (rt-say 5) (rt-ask 1) (rt-say 6))))",
      "(rt-ask 1)",
      "(rt-say 1)",
      "(hold 2)",
      "(rt-ask 1)",
      "(rt-ask 1)",
      "7)))",
      "main))"
    ],
    " "
  )
  said = cell([])
  many = cell_get(TURN)
  cell_put(TURN, 1)
  r = answered(text, said)
  cell_put(TURN, many)
  assert r == 7
  at_one = find_first((i) -> cell_get(said)[i] == 1, range(6))
  assert cell_get(said)[at_one + 1] == 2
end

test "asking at once says the same as asking and then judging"
  c = {
    law: names_of(
      {
        stops: {"rt-ask" => "rt-ask-on"},
        holds: {"rt-hold" => "rt-hold-on"},
        starts: ["rt-go"],
        ways: {"rt-way" => "rt-way-on"}
      }
    ),
    seen: {
      names: {"f" => true},
      counts: {"2" => true, 2 => true},
      methods: {"m" => true}
    }
  }
  forms = read_forms("1 (g 1) (f 1) (g (f 1)) (rt-ask 1) (rt-ask 1 #t) (lambda (x) (f x)) (let* ((a (f 1))) a) (rt-hold (lambda () (f 1))) (rt-hold (lambda () (g 1))) (g (lambda () (f 1))) (rt-go (lambda () (f 1))) (rt-go 1 (lambda () (f 1))) ((rt-way o \"m\") 1) ((rt-way o \"n\") 1) ((nth 0 v) 1 2) ((nth 0 v) 1)")
  said = map((f) -> stops_here?(c, f), forms)
  assert said ==
    map((f) -> waits?(asks(f, c.law, NOTHING_ASKED), c.seen), forms)
  assert length(filter((x) -> x, said)) == 8
end
