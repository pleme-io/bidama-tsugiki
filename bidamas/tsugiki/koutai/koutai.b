@moduledoc """
koutai (交代, taking turns): the threads of a guest program, one at a time. The main program keeps blue's own stack; every other thread is a body that stops where it waits, such as one `tsugiki/tomarigi` walks. A thread goes on until it waits, and whoever waits lets the ready ones go on meanwhile, so nothing is ever read while another thread changes it.

    t = turns(() -> 0, (_n) -> nil)
    started(t, 2, (_signal) -> [:ended, nil])
    held_up(t, waiting(() -> alone?(t), nil, false)) #=> true
"""

use("kazu", %i[max min])
use("kyohi", [:raised])
use("retsu", %i[find_first first last])
use("tsugiki/nagare", %i[defer_step deferred each_of edited gathered])

@doc """
turns: a place for the threads of one program. `clock` tells milliseconds and `rest_for` lets the machine rest for some of them. A guest that counts in a finer unit sets `tick` to how many of them make a millisecond.
"""
def turns(clock, rest_for)
  {
    bodies: cell([]),
    now: cell(nil),
    around: cell((_b, f) -> f()),
    asking: cell(false),
    beneath: cell([]),
    patience: cell(nil),
    rounds: cell(0),
    stops: cell((_w) -> false),
    clock:,
    rest_for:,
    tick: 1
  }
end

@doc """
cells_of: the cells that hold where the threads of a program are, for a guest that keeps them and puts them back.
"""
def cells_of(t)
  [t.bodies, t.now, t.beneath, t.rounds, t.asking]
end

@doc """
emptied: no thread is left but the one that runs, as when a program starts.
"""
def emptied(t)
  cell_put(t.bodies, [])
  cell_put(t.now, nil)
  cell_put(t.beneath, [])
  cell_put(t.rounds, 0)
  cell_put(t.asking, false)
end

@doc """
patient_for: the nanoseconds after which a wait for the outside, or under a thread that only spins, is taken to have no end; nil waits as long as it takes.
"""
def patient_for(t, ns)
  cell_put(t.patience, ns)
end

@doc """
changing_hands: what a guest does around a thread's turn: `f(body, go)` calls `go` once, and may change what the guest keeps for each thread before and after.
"""
def changing_hands(t, f)
  cell_put(t.around, f)
  nil
end

@doc """
stopping: how a thread whose body is a plain function stops where it waits: `f(wait)` comes back true once the thread has its next turn, and answers false when it cannot stop there. Until a guest sets it, such a wait holds the stack.
"""
def stopping(t, f)
  cell_put(t.stops, f)
end

@doc """
stops_anywhere: every thread that `carried` starts stops where it waits, at any depth of calls. Inside a function that one of blue's own words called, where none can stop, the wait holds the stack.
"""
def stops_anywhere(t)
  stopping(t, gone_aside)
end

def gone_aside(w)
  coroutine_yield([:gave, w])
  true
rescue e
  false
end

def set_aside(t, w)
  stops = cell_get(t.stops)
  not cell_get(t.now).nil? and stops(w)
end

@doc """
waiting: what a thread waits for: `holds` says it is over; `until` is the time by the clock when it ends anyway, or nil; `outer` says that something outside the program may end it, so it is asked again after a rest.
"""
def waiting(holds, until, outer)
  {holds:, until:, outer:, rest: nil, since: now_ns, spins: false}
end

@doc """
resting: a wait for the outside that knows how to rest: `rest(ms)` comes back after that time, or sooner when something came.
"""
def resting(holds, until, rest)
  {**waiting(holds, until, true), rest:}
end

@doc """
spinning: the wait of a thread that reads a value over and over: it can always go on, after the others.
"""
def spinning()
  {**waiting(() -> true, nil, false), spins: true}
end

@doc """
started: a thread that is ready. `go` takes a signal and answers `[:gave, waiting(…)]` or `[:ended, value]`; `kept` is the guest's, for what it holds for each thread.
"""
def started(t, id, go)
  b = {id:, go:, wait: cell(nil), kept: cell(nil)}
  cell_put(t.bodies, append(cell_get(t.bodies), [b]))
  b
end

@doc """
carried: a thread whose body is a plain function, kept on a stack of its own, so that it can stop in the middle when `stops_anywhere` holds.
"""
def carried(t, id, f)
  c = coroutine(() -> [:ended, f()])
  started(t, id, (_signal) -> coroutine_resume(c, nil))
end

@doc """
own_id: the id of the thread whose turn it is, or nil in the main program.
"""
def own_id(t)
  b = cell_get(t.now)
  if not b.nil?
    b.id
  end
end

@doc """
alone?: whether no other thread waits for a turn.
"""
def alone?(t)
  cell_get(t.bodies) == []
end

@doc """
late?: whether a wait has reached its time.
"""
def late?(t, w)
  clock = t.clock
  not w.until.nil? and clock() >= w.until
end

@doc """
come?: whether what a wait is for has come. `asked?` is true meanwhile, so that what is asked lets nobody else run.
"""
def come?(t, w)
  holds = w.holds
  held = cell_get(t.asking)
  cell_put(t.asking, true)
  out = begin
    holds()
  rescue e
    cell_put(t.asking, held)
    raise(e)
  end
  cell_put(t.asking, held)
  out
end

def asked?(t)
  cell_get(t.asking)
end

@doc """
over?: whether what a wait is for has come, or its time has.
"""
def over?(t, w)
  come?(t, w) or late?(t, w)
end

@doc """
MANY_ROUNDS: the turns that threads which only spin may take while somebody waits for a time, before the clock goes on.
"""
MANY_ROUNDS = 100

def next_up(t, w)
  bodies = cell_get(t.bodies)
  b = find_first(
    fn(x)
      at = cell_get(x.wait)
      at.nil? or not at.spins and over?(t, at)
    end,
    bodies
  )
  if not b.nil?
    cell_put(t.rounds, 0)
    b
  else
    s = find_first((x) -> cell_get(x.wait).spins, bodies)
    if not s.nil? and (cell_get(t.rounds) < MANY_ROUNDS or not timed?(t, w))
      cell_put(t.rounds, cell_get(t.rounds) + 1)
      s
    end
  end
end

def waits(t, w)
  filter(
    (x) -> not x.nil?,
    cons(w, map((b) -> cell_get(b.wait), cell_get(t.bodies)))
  )
end

def timed?(t, w)
  any?((x) -> x.outer or not x.until.nil?, waits(t, w))
end

@doc """
turn: one ready thread goes on until it waits or ends; false when none is ready. The thread that went goes behind the others.
"""
def turn(t)
  turn_under(t, nil)
end

def turn_under(t, w)
  b = next_up(t, w)
  if b.nil?
    false
  else
    given(t, b)
    true
  end
end

@doc """
given: a thread gets its turn now: it goes on until it waits or ends, and then goes behind the others.
"""
def given(t, b)
  cell_put(t.bodies, without(t, b))
  before = cell_get(t.now)
  around = cell_get(t.around)
  go = b.go
  cell_put(t.now, b)
  r = begin
    around(b, () -> go([:go, nil]))
  rescue e
    cell_put(t.now, before)
    raise(e)
  end
  cell_put(t.now, before)
  if r[0] == :gave
    cell_put(b.wait, r[1])
    cell_put(t.bodies, append(without(t, b), [b]))
  end
end

def without(t, b)
  filter((x) -> x.id != b.id, cell_get(t.bodies))
end

@doc """
held_up: wait here while the other threads take their turns, set aside when the thread can stop, and else on blue's own stack: true when what the wait is for has come, false when its time came first. Every wait gives the others one turn at least. A wait that nothing can end is refused by name, and so is one that holds the stack another wait, which is over, needs to go on.
"""
def held_up(t, w)
  if come?(t, w)
    true
  else
    went = set_aside(t, w) or over(t, w, () -> turn_under(t, w))
    if come?(t, w)
      true
    elsif late?(t, w)
      false
    else
      if not went
        if (w.until.nil? or w.outer) and
            any?((x) -> over?(t, x), cell_get(t.beneath))
          raise(:guest_tangled, TANGLED)
        end
        rested(t, w)
      end
      held_up(t, w)
    end
  end
end

TANGLED = "two threads that wait for each other in turn on one stack"

@doc """
over: run something while a wait stays under it on the stack.
"""
def over(t, w, f)
  held = cell_get(t.beneath)
  cell_put(t.beneath, append(held, [w]))
  out = begin
    f()
  rescue e
    cell_put(t.beneath, held)
    raise(e)
  end
  cell_put(t.beneath, held)
  out
end

@doc """
give_way: somebody else gets a turn, and whether there was anybody. When all the others wait for a time, the time passes.
"""
def give_way(t)
  if set_aside(t, spinning) or turn(t)
    true
  elsif timed?(t, nil)
    rested(t, nil)
    true
  else
    false
  end
end

def worn?(t, since)
  patience = cell_get(t.patience)
  not patience.nil? and now_ns - since > patience
end

@doc """
tangled?: whether a thread has run on top of another one's wait for longer than the program is patient. One that spins on a value only the thread under it can write never ends.
"""
def tangled?(t)
  under = cell_get(t.beneath)
  under != [] and worn?(t, last(under).since)
end

SHORT_MS = 2

LONG_MS = 20

@doc """
rested: nothing is ready: the machine rests until the next time a wait names, or a short while when the world outside may end one.
"""
def rested(t, w)
  all = waits(t, w)
  times = map((x) -> x.until, filter((x) -> not x.until.nil?, all))
  outer = filter((x) -> x.outer, all)
  fresh = find_first((x) -> not worn?(t, x.since), outer)
  cell_put(t.rounds, 0)
  if not fresh.nil?
    rest_outside(t, fresh, times, length(outer))
  elsif times != []
    clock = t.clock
    pause(t, soonest(times) - clock())
  elsif outer != []
    raise(:guest_stuck, "nothing came from outside")
  else
    raise(:guest_stuck, "every thread of the program waits for another")
  end
end

def rest_outside(t, w, times, many)
  rest = w.rest
  if rest.nil?
    pause(t, t.tick)
  else
    step = if many == 1
      LONG_MS
    else
      SHORT_MS
    end
    clock = t.clock
    rest(
      if times == []
        step
      else
        min(step, floor(max(0, soonest(times) - clock()) / t.tick) + 1)
      end
    )
  end
end

def soonest(times)
  reduce(min, first(times), times)
end

def pause(t, ms)
  rest_for = t.rest_for
  if ms > 0
    rest_for(ms)
  end
end

@doc """
waited: a wait as a body gives it: `inner(signal)` answers `[:gave, w]` until the wait is over, then `[:ended, whether what it is for has come]`.
"""
def waited(t, w)
  gave = cell(false)
  fn(signal)
    if signal[0] == :raise
      raise(signal[1])
    elsif come?(t, w)
      [:ended, true]
    elsif cell_get(gave) and late?(t, w)
      [:ended, false]
    else
      cell_put(gave, true)
      [:gave, w]
    end
  end
end

def ticking()
  at = cell(0)
  {at:, t: turns(() -> cell_get(at), (ms) -> cell_put(at, cell_get(at) + ms))}
end

def lasting(t, said, rows)
  left = cell(rows)
  inner = cell(nil)
  fn(signal)
    go = cell_get(inner)
    r = if go.nil?
      [:ended, nil]
    else
      go(signal)
    end
    if r[0] == :gave
      r
    elsif cell_get(left) == []
      [:ended, nil]
    else
      row = cell_get(left)[0]
      cell_put(left, drop(1, cell_get(left)))
      cell_put(said, append(cell_get(said), [row[0]]))
      cell_put(inner, waited(t, row[1]))
      [:gave, waiting(() -> true, nil, false)]
    end
  end
end

test "threads go on in turn until what the main program waits for has come"
  k = ticking
  said = cell([])
  open = cell(false)
  after = (ms) -> waiting(() -> false, ms, false)
  started(k.t, 2, lasting(k.t, said, [[:a, after(5)], [:b, after(20)]]))
  started(k.t, 3, lasting(k.t, said, [[:x, after(9)], [:y, after(9)]]))
  assert held_up(k.t, waiting(() -> length(cell_get(said)) == 4, nil, false))
  assert cell_get(said) == %i[a x b y]
  assert cell_get(k.at) == 9
  assert held_up(k.t, waiting(() -> cell_get(open), 12, false)) == false
  assert cell_get(k.at) == 12
  assert held_up(k.t, waiting(() -> alone?(k.t), nil, false))
end

test "a wait that nothing can end is refused"
  k = ticking
  never = waiting(() -> false, nil, false)
  assert raised(() -> held_up(k.t, never)) == :guest_stuck
  started(k.t, 2, waited(k.t, never))
  assert raised(() -> held_up(k.t, never)) == :guest_stuck
end

test "a turn knows whose it is, and what it raises leaves the place whole"
  k = ticking
  seen = cell([])
  changing_hands(
    k.t,
    fn(b, go)
      cell_put(seen, append(cell_get(seen), [b.id]))
      go()
    end
  )
  started(k.t, 7, (_s) -> raise(:oops, "x"))
  assert raised(() -> turn(k.t)) == :oops
  assert own_id(k.t).nil?
  started(
    k.t,
    8,
    fn(_s)
      cell_put(seen, append(cell_get(seen), [own_id(k.t)]))
      [:ended, nil]
    end
  )
  assert turn(k.t)
  assert turn(k.t) == false
  assert cell_get(seen) == [7, 8, 8]
end

test "a wait gives the others one turn even when its time is now"
  k = ticking
  open = cell(false)
  started(
    k.t,
    2,
    fn(_s)
      cell_put(open, true)
      [:ended, nil]
    end
  )
  assert held_up(k.t, waiting(() -> cell_get(open), 0, false))
end

test "a thread that only spins goes after the others, and does not hold the clock"
  k = ticking
  spun = cell(0)
  done = cell(false)
  started(
    k.t,
    2,
    fn(_s)
      cell_put(spun, cell_get(spun) + 1)
      if cell_get(done)
        [:ended, nil]
      else
        [:gave, spinning]
      end
    end
  )
  asleep = waited(k.t, waiting(() -> false, 50, false))
  started(
    k.t,
    3,
    fn(signal)
      r = asleep(signal)
      cell_put(done, r[0] == :ended)
      r
    end
  )
  assert held_up(k.t, waiting(() -> alone?(k.t), nil, false))
  assert cell_get(k.at) == 50
  assert cell_get(spun) <= MANY_ROUNDS + 3
end

test "a wait on the stack of one that is over is refused by name"
  k = ticking
  open = cell(false)
  started(
    k.t,
    2,
    fn(_s)
      cell_put(open, true)
      held_up(k.t, waiting(() -> false, nil, false))
      [:ended, nil]
    end
  )
  assert raised(
    () -> held_up(k.t, waiting(() -> cell_get(open), nil, false))
  ) == :guest_tangled
  emptied(k.t)
  assert alone?(k.t) and not tangled?(k.t)
end

test "a wait for the outside rests by its own way, and not for ever"
  k = ticking
  rests = cell([])
  rest = (ms) -> cell_put(rests, append(cell_get(rests), [ms]))
  came = () -> length(cell_get(rests)) == 2
  assert held_up(k.t, resting(came, nil, rest))
  assert cell_get(rests) == [LONG_MS, LONG_MS]
  cell_put(rests, [])
  assert held_up(k.t, resting(came, 5, rest))
  assert cell_get(rests) == [6, 6]
  patient_for(k.t, 0)
  never = resting(() -> false, nil, (_ms) -> sleep(0.001))
  assert raised(() -> held_up(k.t, never)) == :guest_stuck
end

test "giving way lets one go, lets time pass, and says when nobody is there"
  k = ticking
  assert not give_way(k.t)
  started(k.t, 2, waited(k.t, waiting(() -> false, 9, false)))
  assert give_way(k.t)
  assert give_way(k.t)
  assert cell_get(k.at) == 9
  assert give_way(k.t)
  assert not give_way(k.t)
  assert length(cells_of(k.t)) == 5
end

test "what a wait asks runs while nobody else may"
  k = ticking
  seen = cell(nil)
  ask = waiting(
    fn()
      cell_put(seen, asked?(k.t))
      true
    end,
    nil,
    false
  )
  assert come?(k.t, ask)
  assert cell_get(seen)
  assert not asked?(k.t)
  assert raised(
    () -> come?(k.t, waiting(() -> raise(:oops, "x"), nil, false))
  ) == :oops
  assert not asked?(k.t)
end

test "two threads on stacks of their own wait for each other in turn, at any depth"
  k = ticking
  stops_anywhere(k.t)
  said = cell([])
  ball = cell(0)
  say = (x) -> cell_put(said, append(cell_get(said), [x]))
  play = fn(name, mine, left)
    carried(k.t, mine, () -> played(k.t, ball, say, {name:, mine:, left:}))
  end
  play(:ping, 2, 3)
  play(:pong, 3, 3)
  assert held_up(k.t, waiting(() -> alone?(k.t), nil, false))
  assert cell_get(said) == %i[ping pong ping pong ping pong]
  assert cell_get(k.at) == 6
end

def played(t, ball, say, who)
  if who.left > 0
    held_up(t, waiting(() -> cell_get(ball) % 2 == who.mine % 2, nil, false))
    say(who.name)
    cell_put(ball, cell_get(ball) + 1)
    held_up(t, waiting(() -> false, cell_get(ball), false))
    1 + played(t, ball, say, {**who, left: who.left - 1})
  else
    0
  end
end

test "where no thread has a stack of its own nothing stops, and a game with no turn left is over"
  k = ticking
  assert gone_aside(waiting(() -> true, nil, false)) == false
  assert played(k.t, cell(0), (x) -> x, {name: :ping, mine: 2, left: 0}) == 0
end

test "a thread waits in the body of a loop, in a cleanup and while it gathers a list"
  k = ticking
  stops_anywhere(k.t)
  said = cell([])
  say = (x) -> cell_put(said, append(cell_get(said), [x]))
  slow = fn(x)
    give_way(k.t)
    say(x)
    x
  end
  carried(
    k.t,
    2,
    fn()
      each_of([1, 2], slow)
      edited([3], (x) -> slow(cell_get(x)), (_) -> nil, () -> nil)
      deferred((steps) -> defer_step(steps, true, () -> slow(4)))
      say(gathered([5, 6], (x) -> slow(x) == 6, slow))
    end
  )
  carried(k.t, 3, () -> each_of(%i[a b], slow))
  assert held_up(k.t, waiting(() -> alone?(k.t), nil, false))
  assert cell_get(said) == [1, :a, 2, :b, 3, 4, 5, 6, 6, [6]]
end

test "what a thread on a stack of its own raises comes out of its turn"
  k = ticking
  stops_anywhere(k.t)
  carried(
    k.t,
    2,
    fn()
      give_way(k.t)
      raise(:oops, "x")
    end
  )
  assert turn(k.t)
  assert raised(() -> turn(k.t)) == :oops
  assert alone?(k.t)
end

test "a thread that can stop where it waits gives the stack back"
  k = ticking
  said = cell([])
  say = (x) -> cell_put(said, append(cell_get(said), [x]))
  stopping(
    k.t,
    fn(w)
      say([own_id(k.t), w.spins])
      true
    end
  )
  assert held_up(k.t, waiting(() -> true, nil, false))
  assert cell_get(said) == []
  open = cell(0)
  started(
    k.t,
    4,
    fn(_s)
      assert give_way(k.t)
      came = waiting(() -> cell_get(open) == 1, nil, false)
      cell_put(open, 1)
      assert held_up(k.t, came)
      [:ended, nil]
    end
  )
  assert turn(k.t)
  assert cell_get(said) == [[4, true]]
end
