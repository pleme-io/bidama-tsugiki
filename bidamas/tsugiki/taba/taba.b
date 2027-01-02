@moduledoc """
tsugiki/taba (束, a bundle): many numbers worked on in one instruction. A bundle is a list of 2 to 64 numbers of one kind (`u8` to `i64`, `f16` to `f64`, or `bool` for marks), and every word works on each of them by the scalar rules of `tsugiki/haba`. Interpreted it is that list; compiled it is one register.

    lanes("+", "u8", false, [1, 2], [3, 4]) #=> [4, 6]
"""

use("retsu", [:flat_map])

use(
  "tsugiki/haba",
  %i[
    INTS
    below
    bit_count
    bits_of
    converted
    exact
    flip_bits
    float_div
    fused
    of_bits
    of_small_bits
    saturating
    shl
    shr
    small_bits
    wrapping
  ]
)

use("tsugiki/nagare", %i[missing trap])

NAMES = {"+" => "add", "-" => "sub", "*" => "mul", "/" => "div", "%" => "rem"}
FLOATS = %w[f16 f32 f64]
WIDTHS = {"f16" => 16, "f32" => 32, "f64" => 64, "bool" => 8}

@doc """
width: how many bits a number of a kind takes.

    width("u16") #=> 16
    width("f32") #=> 32
"""
def width(t)
  spec = get(INTS, t)
  if spec != nil
    spec[0]
  elsif get(WIDTHS, t) != nil
    get(WIDTHS, t)
  else
    missing("the size of `#{t}`")
  end
end

def signed?(t)
  starts_with?(t, "i")
end

def held_to(xs, at, n)
  if at < 0 or n < 0 or at > length(xs) - n
    trap("the range #{at}..#{at + n} is outside a list of #{length(xs)}")
  end
  at
end

@doc """
splat: one number in every lane.

    splat("u8", 4, 7) #=> [7, 7, 7, 7]
"""
def splat(t, n, x)
  lanes_of(t, map((_) -> x, range(n)), n)
end

def lanes_of(t, xs, n)
  if length(xs) != n
    trap("#{length(xs)} numbers for #{n} lanes of #{t}")
  end
  xs
end

@doc """
made: the numbers of a list as lanes, one each.

    made("u8", 2, [1, 2]) #=> [1, 2]
"""
def made(t, n, xs)
  lanes_of(t, xs, n)
end

@doc """
listed: the lanes as an ordinary list.

    listed("u8", [1, 2]) #=> [1, 2]
"""
def listed(_t, v)
  v
end

@doc """
lane_at: the number in one lane.

    lane_at("u8", [1, 2], 1) #=> 2
"""
def lane_at(_t, v, i)
  v[held_to(v, i, 1)]
end

@doc """
part: lanes read from a list of numbers of their kind, from `at` on.

    part("u8", 2, [1, 2, 3], 1) #=> [2, 3]
"""
def part(_t, n, xs, at)
  take(n, drop(held_to(xs, at, n), xs))
end

@doc """
put_part: a list with lanes written over it from `at` on.

    put_part("u8", [1, 2, 3], 1, [8, 9]) #=> [1, 8, 9]
"""
def put_part(_t, xs, at, v)
  n = length(v)
  append(take(held_to(xs, at, n), xs), append(v, drop(at + n, xs)))
end

@doc """
loaded: lanes read from bytes, the low byte of each first.

    loaded("u16", 2, [1, 0, 0, 1], 0) #=> [1, 256]
"""
def loaded(t, n, bytes, at)
  size = floor(width(t) / 8)
  held = part("u8", n * size, bytes, at)
  if t == "u8"
    held
  else
    map(
      fn(i)
        of_word(
          t,
          reduce(
            (acc, j) -> bit_or(acc, shift_left(held[i * size + j], 8 * j)),
            0,
            range(size)
          )
        )
      end,
      range(n)
    )
  end
end

@doc """
stored: bytes with lanes, or one number, written over them from `at` on, the low byte of each first. Of a number too wide for its kind the low bytes are written.

    stored("u16", [9, 9, 9, 9], 1, [256]) #=> [9, 0, 1, 9]
    stored("u16", [9, 9, 9, 9], 1, 256) #=> [9, 0, 1, 9]
"""
def stored(t, bytes, at, v)
  lanes = if list?(v)
    v
  else
    [v]
  end
  put_part(
    "u8",
    bytes,
    at,
    if t == "u8" and list?(v)
      v
    else
      flat_map(
        lanes,
        fn(x)
          word = word_of(t, x)
          map(
            (j) -> bit_and(shift_right_logical(word, 8 * j), 255),
            range(floor(width(t) / 8))
          )
        end
      )
    end
  )
end

def word_of(t, x)
  if t == "f64"
    bits_of(x)
  elsif member?(t, FLOATS)
    small_bits(t, x)
  else
    x
  end
end

def of_word(t, n)
  if t == "f64"
    of_bits(n)
  elsif member?(t, FLOATS)
    of_small_bits(t, n)
  else
    wrapping(t, "add", n, 0)
  end
end

@doc """
lanes: an operator over two bundles, or over a bundle and one number for every lane. A comparison answers marks. A sum that does not fit is a fault, or wraps where `wraps` says so.

    lanes(">>", "u8", false, [240], 4) #=> [15]
    lanes("==", "u8", false, [1, 2], [1, 3]) #=> [true, false]
"""
def lanes(op, t, wraps, a, b)
  step = lane_step(op, t, wraps)
  if list?(b)
    map((i) -> step(a[i], b[i]), range(length(lanes_of(t, a, length(b)))))
  else
    map((x) -> step(x, b), a)
  end
end

@doc """
lane_step: an operator on lanes of one kind, chosen once for the whole bundle.
"""
def lane_step(op, t, wraps)
  whole = starts_with?(t, "u")
  if whole and op == "^"
    bit_xor
  elsif whole and op == "&"
    bit_and
  elsif whole and op == "|"
    bit_or
  elsif whole and wraps and op == "+" and t != "u64"
    mask = shift_left(1, width(t)) - 1
    (x, y) -> bit_and(x + y, mask)
  elsif wraps and op == "+" and t == "u64"
    wrapping_add
  else
    (x, y) -> lane(op, t, wraps, x, y)
  end
end

@doc """
lane: one lane of an operator on lanes of kind `t`.

    lane("sat_add", "u8", false, 250, 10) #=> 255
    lane("min", "i8", false, -3, 4) #=> -3
"""
def lane(op, t, wraps, a, b)
  if op == "=="
    a == b
  elsif op == "!="
    a != b
  elsif op == "<"
    less?(t, a, b)
  elsif op == ">"
    less?(t, b, a)
  elsif op == "<="
    ordered?(a, b) and not less?(t, b, a)
  elsif op == ">="
    ordered?(a, b) and not less?(t, a, b)
  elsif op == "min"
    if less?(t, a, b)
      a
    else
      b
    end
  elsif op == "max"
    if less?(t, b, a)
      a
    else
      b
    end
  elsif t == "bool"
    marked(op, a, b)
  elsif op == "&"
    bit_and(a, b)
  elsif op == "|"
    bit_or(a, b)
  elsif op == "^"
    bit_xor(a, b)
  elsif op == "<<"
    shl(width(t), signed?(t), a, b)
  elsif op == ">>"
    shr(width(t), signed?(t), a, b)
  elsif op == "sat_add"
    saturating(t, "add", a, b)
  elsif op == "sat_sub"
    saturating(t, "sub", a, b)
  elsif member?(t, FLOATS)
    float_lane(op, t, a, b)
  elsif wraps and op != "/" and op != "%"
    wrapping(t, get(NAMES, op), a, b)
  else
    exact(t, get(NAMES, op), a, b)
  end
end

def marked(op, a, b)
  if op == "&"
    a and b
  elsif op == "|"
    a or b
  else
    a != b
  end
end

def less?(t, a, b)
  if t == "u64"
    below(a, b)
  else
    a < b
  end
end

def ordered?(a, b)
  a == a and b == b
end

def float_lane(op, t, a, b)
  r = if op == "+"
    a + b
  elsif op == "-"
    a - b
  elsif op == "*"
    a * b
  else
    float_div(a, b)
  end
  converted("f64", t, r)
end

@doc """
flipped: every bit of every lane turned over, or every mark.

    flipped("u8", [0, 255]) #=> [255, 0]
    flipped("bool", [true, false]) #=> [false, true]
"""
def flipped(t, v)
  map(
    fn(x)
      if t == "bool"
        not x
      else
        flip_bits(width(t), signed?(t), x)
      end
    end,
    v
  )
end

@doc """
turned_by: every lane's bits turned about to the left, the ones that fall off coming back in.

    turned_by("u8", [129], 1) #=> [3]
"""
def turned_by(t, v, by)
  n = width(t)
  k = bit_and(by, n - 1)
  if signed?(t) or member?(t, FLOATS)
    missing("a turn of #{t}")
  elsif k == 0
    v
  else
    map((x) -> bit_or(shl(n, false, x, k), shift_right_logical(x, n - k)), v)
  end
end

@doc """
chosen: a lane of the first where its mark is set, of the second where it is not.

    chosen("u8", [true, false], [1, 2], [3, 4]) #=> [1, 4]
"""
def chosen(_t, marks, a, b)
  map(
    fn(i)
      if marks[i]
        a[i]
      else
        b[i]
      end
    end,
    range(length(marks))
  )
end

@doc """
marks_bits: the marks as the bits of one number, the first lane lowest.

    marks_bits([true, false, true]) #=> 5
"""
def marks_bits(marks)
  reduce(
    fn(acc, i)
      if marks[i]
        bit_or(acc, shift_left(1, i))
      else
        acc
      end
    end,
    0,
    range(length(marks))
  )
end

@doc """
total: the sum of every lane, which wraps.

    total("u8", [200, 100]) #=> 44
"""
def total(t, v)
  if member?(t, FLOATS)
    reduce((acc, x) -> float_lane("+", t, acc, x), 0.0, v)
  else
    reduce((acc, x) -> wrapping(t, "add", acc, x), 0, v)
  end
end

@doc """
bits_set: how many bits of each lane are set.

    bits_set("u8", [7, 0]) #=> [3, 0]
"""
def bits_set(t, v)
  mask = if width(t) == 64
    -1
  else
    shift_left(1, width(t)) - 1
  end
  map((x) -> bit_count(bit_and(x, mask), 0, 0), v)
end

@doc """
slid: the lanes from the `k`th on, filled up from the front of the next bundle.

    slid("u8", [1, 2], [3, 4], 1) #=> [2, 3]
"""
def slid(t, v, next, k)
  part(t, length(v), append(v, next), k)
end

@doc """
looked_up: each lane's answer from a table of sixteen, its own sixteen where there are more; a place past the table is 0.

    take(3, looked_up(range(16), [3, 16, 15, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])) #=> [3, 0, 15]
"""
def looked_up(table, places)
  map(
    fn(i)
      if places[i] < 16
        table[16 * floor(i / 16) + places[i]]
      else
        0
      end
    end,
    range(length(places))
  )
end

@doc """
widened: the same numbers in lanes of a wider kind.

    widened("u8", "i16", [255]) #=> [255]
"""
def widened(from, to, v)
  if width(from) >= width(to)
    missing("#{from} widened to #{to}")
  end
  v
end

@doc """
paired: the products of two bundles, each two neighbours summed into one lane twice as wide.

    paired("i32", [1, 2], [3, 4]) #=> [11]
"""
def paired(to, a, b)
  gathered(to, 2, a, b)
end

def gathered(to, by, a, b)
  map(
    fn(i)
      wrapping(
        to,
        "add",
        reduce((s, j) -> s + a[by * i + j] * b[by * i + j], 0, range(by)),
        0
      )
    end,
    range(floor(length(a) / by))
  )
end

@doc """
dotted: four products and a sum so far in each lane four times as wide.

    dotted("u32", [10], [1, 2, 3, 4], [1, 1, 1, 1]) #=> [20]
"""
def dotted(to, acc, a, b)
  lanes("+", to, true, acc, gathered(to, 4, a, b))
end

@doc """
packed: the lanes whose mark is set, moved to the front, and 0 behind them.

    packed("u8", [1, 2, 3], [false, true, true]) #=> [2, 3, 0]
"""
def packed(_t, v, marks)
  kept = map((i) -> v[i], filter((i) -> marks[i], range(length(v))))
  append(kept, map((_) -> 0, range(length(v) - length(kept))))
end

@doc """
summed_product: `a * b + c` in each lane with one rounding.

    summed_product("f64", [2.0], [3.0], [1.0]) #=> [7.0]
"""
def summed_product(t, a, b, c)
  map((i) -> fused(t, a[i], b[i], c[i]), range(length(a)))
end

@doc """
roots: the square root of each lane.

    roots("f64", [9.0]) #=> [3.0]
"""
def roots(t, v)
  map((x) -> converted("f64", t, sqrt(x)), v)
end

test "a sum that does not fit is a fault, wraps or stops at the end, as it is asked"
  assert lanes("+", "u8", true, [255, 1], [1, 1]) == [0, 2]
  assert (lanes("+", "u8", false, [255, 1], [1, 1]) rescue :fault) == :fault
  assert lanes("sat_add", "u8", false, [255, 1], [1, 1]) == [255, 2]
  assert lanes("sat_sub", "u8", false, [0, 5], [1, 1]) == [0, 4]
  assert lanes("+", "i8", true, [127], [1]) == [-128]
  assert lanes("+", "u64", true, [-1], [1]) == [0]
  assert lanes("*", "u32", true, [65536], [65537]) == [65536]
  assert lanes("-", "u8", false, [5], [3]) == [2]
  assert (lanes("/", "u8", true, [5], [0]) rescue :fault) == :fault
  assert lanes("%", "u8", true, [7], [4]) == [3]
end

test "lanes are compared by their size, and one that is no number with nothing"
  nan = float_div(0.0, 0.0)
  each = fn(t, a, b)
    map((op) -> lanes(op, t, false, [a], [b])[0], %w[== != < > <= >=])
  end
  assert each("u64", 1, -1) == [false, true, true, false, true, false]
  assert each("i8", 3, 3) == [true, false, false, false, true, true]
  assert each("f64", nan, 1.0) == [false, true, false, false, false, false]
  assert each("f64", 1.0, nan) == [false, true, false, false, false, false]
  assert lanes("min", "u64", false, [1, -1], [-1, 2]) == [1, 2]
  assert lanes("max", "u8", false, [1, 9], [3, 2]) == [3, 9]
end

test "bits are joined, shifted and turned within a lane"
  assert lanes("&", "u8", false, [12], [10]) == [8]
  assert lanes("|", "u8", false, [12], [10]) == [14]
  assert lanes("^", "u8", false, [12], [10]) == [6]
  assert lanes("&", "i8", false, [-1], [10]) == [10]
  assert lanes("|", "i8", false, [-8], [1]) == [-7]
  assert lanes("^", "i8", false, [-1], [1]) == [-2]
  assert lanes("<<", "u8", false, [129], 1) == [2]
  assert lanes(">>", "i8", false, [-8], 1) == [-4]
  assert turned_by("u32", [2_147_483_649], 1) == [3]
  assert turned_by("u32", [5], 32) == [5]
  assert turned_by("u64", [-1, 1], 63) == [-1, shift_left(1, 63)]
  assert (turned_by("i8", [1], 1) rescue :none) == :none
  assert (turned_by("f32", [1.0], 1) rescue :none) == :none
end

test "marks are joined, turned over and read as a number"
  a = [true, true, false, false]
  b = [true, false, true, false]
  assert marks_bits(lanes("&", "bool", false, a, b)) == 1
  assert marks_bits(lanes("|", "bool", false, a, b)) == 7
  assert marks_bits(lanes("^", "bool", false, a, b)) == 6
  assert marks_bits(splat("bool", 64, true)) == -1
  assert marks_bits([]) == 0
end

test "lanes are read from bytes and written back the same, whatever their kind"
  there_and_back = fn(t, xs)
    loaded(t, length(xs), stored(t, splat("u8", 32, 9), 3, xs), 3)
  end
  assert there_and_back("u8", [0, 255]) == [0, 255]
  assert there_and_back("i16", [-2, 7]) == [-2, 7]
  assert there_and_back("u64", [-1, 7]) == [-1, 7]
  assert there_and_back("f32", [1.5, -0.25]) == [1.5, -0.25]
  assert there_and_back("f64", [1.1, 2.0]) == [1.1, 2.0]
end

test "a read or a write past either end is a fault"
  assert (part("u8", 2, [1, 2, 3], 2) rescue :fault) == :fault
  assert (part("u8", 2, [1, 2, 3], -1) rescue :fault) == :fault
  assert (loaded("u32", 1, [1, 2, 3], 0) rescue :fault) == :fault
  assert (stored("u8", [1], 1, [2]) rescue :fault) == :fault
  assert stored("u8", [1, 2], 1, 259) == [1, 3]
  assert stored("u64", splat("u8", 9, 7), 1, -2) ==
    [7, 254, 255, 255, 255, 255, 255, 255, 255]
  assert (stored("u32", [1, 2, 3, 4], 1, 5) rescue :fault) == :fault
  assert (lane_at("u8", [1, 2], 2) rescue :fault) == :fault
  assert (made("u8", 3, [1, 2]) rescue :fault) == :fault
  assert (slid("u8", [1, 2], [3, 4], 3) rescue :fault) == :fault
  assert slid("u8", [1, 2], [3, 4], 2) == [3, 4]
end

test "products of neighbours are summed in lanes wide enough for them"
  assert paired("i32", [-32768, -32768], [-32768, -32768]) == [-2_147_483_648]
  assert dotted("i32", [1], [255, 255, 255, 255], [-128, -128, -128, -128]) ==
    [-130_559]
  assert (widened("u16", "u16", [1]) rescue :none) == :none
  assert (width("u7") rescue :none) == :none
end

test "floats keep to the size of their lane"
  assert lanes("+", "f32", false, [0.1], [0.2]) ==
    [converted("f64", "f32", 0.1 + 0.2)]
  assert lanes("-", "f64", false, [1.5], [1.0]) == [0.5]
  assert lanes("*", "f64", false, [1.5], [2.0]) == [3.0]
  assert lanes("/", "f64", false, [1.0], [4.0]) == [0.25]
  assert total("f32", [1.5, 2.5]) == 4.0
  assert bits_set("u64", [-1]) == [64]
  assert bits_set("i8", [-1]) == [8]
end
