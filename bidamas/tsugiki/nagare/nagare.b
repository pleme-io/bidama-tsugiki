@moduledoc """
nagare: how a guest language's control flow runs on blue: a trap, a refusal by name, a failure with a value, return, break and continue as raises of their own kinds, loops, and the cleanups that run when a body ends.

    returning(() -> leave(3)) #=> 3
"""

use("moji", %i[after_first before_first includes])

@doc """
trap: stop the program on a fault; no handler of the guest language sees it.
"""
def trap(why)
  raise(:guest_trap, why)
end

@doc """
fault_number: the system error number a refused word of the machine names, or nil when it names none.

    fault_number("Broken pipe (os error 32)") #=> 32
"""
def fault_number(said)
  if includes(said, "(os error ")
    to_int(before_first(after_first(said, "(os error "), ")"))
  end
end

def missing(what)
  raise(:guest_missing, what)
end

@doc """
exit_with: the guest ends here with a status; no cleanup of the guest language runs.
"""
def exit_with(status)
  raise(:guest_exit, "exit #{status}", {data: status})
end

def fail_with(v)
  raise(:guest_fail, "a failure nothing caught", {data: v})
end

def leave(v)
  raise(:guest_return, "return", {data: v})
end

def stop(v)
  raise(:guest_break, "break", {data: v})
end

def again()
  raise(:guest_continue, "continue")
end

def returning(body)
  body()
rescue :guest_return as e
  e.data
end

def guarded(body, handler)
  body()
rescue :guest_fail as e
  handler(e.data)
end

@doc """
turn: one turn of a loop: `[true, value]` when it left by `break` or by its end, `[false, nil]` when it goes on.
"""
def turn(body, ends)
  v = body()
  [ends, v]
rescue :guest_break as e
  [true, e.data]
rescue :guest_continue
  [false, nil]
end

def looped(body, stateful)
  t = turn(body, stateful)
  if t[0]
    t[1]
  else
    looped(body, stateful)
  end
end

def while_loop(holds, body)
  if holds()
    t = turn(body, false)
    if t[0]
      t[1]
    else
      while_loop(holds, body)
    end
  end
end

def for_loop(xs, body, other)
  walked(xs, 0, length(xs), body, other)
end

@doc """
count_loop: a loop over whole numbers that holds no list of them; `to` may be the largest a `u64` holds.
"""
def count_loop(from, to, closed, body, other)
  counted(from, stop_of(from, to, closed), body, other)
end

@doc """
stop_of: the first number past a range.

    [stop_of(0, 3, false), stop_of(0, 3, true)] #=> [3, 4]
"""
def stop_of(from, to, closed)
  if to < 0 and from >= 0
    9_223_372_036_854_775_807
  elsif closed
    to + 1
  else
    to
  end
end

def counted(i, n, body, other)
  if i >= n
    other()
  else
    t = turn(() -> body(i), false)
    if t[0]
      t[1]
    else
      counted(i + 1, n, body, other)
    end
  end
end

def walked(xs, i, n, body, other)
  if i >= n
    other()
  else
    x = xs[i]
    t = turn(() -> body(x), false)
    if t[0]
      t[1]
    else
      walked(xs, i + 1, n, body, other)
    end
  end
end

@doc """
each_of: `body` for each element in order. It is a call of its own and no built-in's callback, so a body that waits inside a coroutine can stop here.

    each_of([1, 2], (x) -> x) #=> nil
"""
def each_of(xs, body)
  each_from(xs, 0, length(xs), body)
end

def each_from(xs, i, n, body)
  if i < n
    body(xs[i])
    each_from(xs, i + 1, n, body)
  end
end

@doc """
gathered: what `body` answers for each element that `keep` accepts, in order; `keep` may be nil. Like `each_of`, either one may wait inside a coroutine.

    gathered([1, 2, 3], (x) -> x > 1, (x) -> x * 10) #=> [20, 30]
"""
def gathered(xs, keep, body)
  done = cell([])
  each_of(
    xs,
    fn(x)
      if keep.nil? or keep(x)
        v = body(x)
        cell_put(done, cons(v, cell_get(done)))
      end
    end
  )
  reverse(cell_get(done))
end

@doc """
edited: a loop whose `body` edits each element through a cell; `put` stores the list after it. Its value is what a `break` gives, or what `other` answers once every element had its turn.
"""
def edited(xs, body, put, other)
  done = cell([])
  now = cell(nil)
  left = cell([false, nil])
  after(
    fn()
      each_of(
        xs,
        fn(x)
          if not cell_get(left)[0]
            cell_put(now, cell(x))
            cell_put(left, turn(() -> body(cell_get(now)), false))
            cell_put(done, cons(cell_get(cell_get(now)), cell_get(done)))
            cell_put(now, nil)
          end
        end
      )
    end,
    fn()
      held = if cell_get(now).nil?
        cell_get(done)
      else
        cons(cell_get(cell_get(now)), cell_get(done))
      end
      put(append(reverse(held), drop(length(held), xs)))
    end
  )
  if cell_get(left)[0]
    cell_get(left)[1]
  else
    other()
  end
end

@doc """
after: run `body`, then `last_step` whether the body returned or raised.
"""
def after(body, last_step)
  r = tried(body)
  last_step()
  if r[0]
    raise(r[1])
  else
    r[1]
  end
end

def tried(body)
  [false, body()]
rescue e
  [true, e]
end

@doc """
deferred: run `body` with a cell that collects cleanups, then the cleanups, newest first: all of them when it ends or fails, and none on a trap.
"""
def deferred(body)
  steps = cell([])
  begin
    v = body(steps)
    unwind(steps, false)
    v
  rescue :guest_fail as e
    unwind(steps, true)
    raise(e)
  rescue :guest_return, :guest_break, :guest_continue as e
    unwind(steps, false)
    raise(e)
  end
end

def unwind(steps, failed)
  each_of(
    cell_get(steps),
    fn(s)
      if s[0] or failed
        f = s[1]
        f()
      end
    end
  )
end

def defer_step(steps, always, f)
  cell_put(steps, cons([always, f], cell_get(steps)))
end

test "a refused word of the machine names its number, or none"
  assert fault_number("Broken pipe (os error 32)") == 32
  assert fault_number("no number").nil?
end

test "a return, a break and a failure each stop at their own word"
  assert returning(() -> leave(3)) == 3
  assert guarded(() -> fail_with(:no), (v) -> v) == :no
  assert looped(() -> stop(7), false) == 7
end

test "cleanups run newest first, and a trap runs none"
  said = cell([])
  say = (x) -> cell_put(said, append(cell_get(said), [x]))
  deferred(
    fn(steps)
      defer_step(steps, true, () -> say(1))
      defer_step(steps, true, () -> say(2))
    end
  )
  assert cell_get(said) == [2, 1]
end

test "a loop over a list or over numbers ends by a break, by its end, or goes on"
  seen = cell([])
  see = (x) -> cell_put(seen, append(cell_get(seen), [x]))
  odd_only = fn(x)
    if x == 2
      again
    end
    see(x)
  end
  assert for_loop([1, 2, 3], odd_only, () -> :ended) == :ended
  assert cell_get(seen) == [1, 3]
  assert for_loop([1, 2, 3], (x) -> stop(x * 10), () -> :ended) == 10
  assert for_loop([], stop, () -> :ended) == :ended
  at_two = fn(i)
    if i == 2
      stop(i)
    end
  end
  assert count_loop(0, 3, true, at_two, () -> :ended) == 2
  assert count_loop(3, 3, false, stop, () -> :ended) == :ended
  assert stop_of(0, -1, true) == 9_223_372_036_854_775_807
end

test "a list is gathered from the elements that are kept, and from all when nothing chooses"
  assert gathered([1, 2, 3], (x) -> x != 2, (x) -> x * 10) == [10, 30]
  assert gathered([1, 2], nil, (x) -> x) == [1, 2]
  assert gathered([], nil, stop) == []
  assert guarded(() -> gathered([1], nil, (_) -> fail_with(:no)), (v) -> v) ==
    :no
end

test "a loop with a condition runs while it holds"
  n = cell(0)
  step = () -> cell_put(n, cell_get(n) + 1)
  assert while_loop(() -> cell_get(n) < 3, step).nil?
  assert cell_get(n) == 3
  assert while_loop(() -> true, () -> stop(:out)) == :out
  assert looped(
    fn()
      step()
      if cell_get(n) < 6
        again
      end
      stop(cell_get(n))
    end,
    false
  ) == 6
end

test "each element has its turn, and a loop that edits stores what it made"
  seen = cell(0)
  assert each_of([1, 2], (x) -> cell_put(seen, cell_get(seen) + x)).nil?
  assert cell_get(seen) == 3
  kept = cell([])
  keep = (xs) -> cell_put(kept, xs)
  double = (c) -> cell_put(c, cell_get(c) * 2)
  assert edited([1, 2, 3], double, keep, () -> :ended) == :ended
  assert cell_get(kept) == [2, 4, 6]
  once = fn(c)
    double(c)
    stop(:out)
  end
  assert edited([1, 2, 3], once, keep, () -> :ended) == :out
  assert cell_get(kept) == [2, 2, 3]
  broken = fn(c)
    double(c)
    fail_with(:no)
  end
  assert guarded(() -> edited([1, 2], broken, keep, () -> nil), (v) -> v) == :no
  assert cell_get(kept) == [2, 2]
end

test "the last step runs whether the body returned or raised"
  steps = cell(0)
  count = () -> cell_put(steps, cell_get(steps) + 1)
  assert after(() -> 5, count) == 5
  assert guarded(() -> after(() -> fail_with(:no), count), (v) -> v) == :no
  assert cell_get(steps) == 2
  assert tried(() -> 1) == [false, 1]
  assert tried(() -> fail_with(1))[0]
end

test "a cleanup kept for a failure runs on a failure only, and none runs on a trap"
  said = cell([])
  say = (x) -> cell_put(said, append(cell_get(said), [x]))
  body = fn(last)
    fn(steps)
      defer_step(steps, true, () -> say(:always))
      defer_step(steps, false, () -> say(:failed))
      last()
    end
  end
  assert guarded(() -> deferred(body(() -> fail_with(1))), (v) -> v) == 1
  assert cell_get(said) == %i[failed always]
  cell_put(said, [])
  assert returning(() -> deferred(body(() -> leave(2)))) == 2
  assert cell_get(said) == [:always]
  cell_put(said, [])
  assert (deferred(body(() -> trap("no"))) rescue :guest_trap) == :guest_trap
  assert cell_get(said) == []
end

test "a refusal by name and an end with a status keep what they say"
  assert (missing("a word") rescue :guest_missing) == :guest_missing
  assert tried(() -> exit_with(3))[1].data == 3
end
