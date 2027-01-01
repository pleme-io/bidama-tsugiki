@moduledoc """
yomikae (読み替え, reading one thing as another): text to bytes and back in the encodings every guest language has, UTF-8, ASCII, Latin-1, UTF-16 and UTF-32. What does not fit goes to a function the guest gives, so each language keeps its own rule for a bad byte and its own name for the fault.

A blue string is always whole characters, and a guest's text may hold half of a UTF-16 pair. A half is carried as one reserved character, U+10D800 to U+10DFFF, and `unit_of` gives back its real number. Text that really uses those reserved characters is taken for halves.

    decoded(encoded("é", "utf-16-be", fault), "utf-16-be", fault) #=> "é"
"""

use("kazu", [:max])
use("moji", [:repeated])
use("retsu", %i[find_first flat_map])
use("tsugiki/keta", [:text_of])
use("tsugiki/namamoji", %i[broken_at code_text length_at])

HALVES = 1_048_576

@doc """
half?: whether a number names half of a UTF-16 pair.

    [half?(55296), half?(57344)] #=> [true, false]
"""
def half?(n)
  n >= 55296 and n < 57344
end

@doc """
unit_text: the text of one number, a half of a pair included.

    unit_of(unit_text(55296)) #=> 55296
"""
def unit_text(n)
  code_text(
    if half?(n)
      n + HALVES
    else
      n
    end
  )
end

@doc """
unit_of: the number of one character, a half of a pair included.

    map(unit_of, ["a", "é", "蛇", "😀"]) #=> [97, 233, 34503, 128512]
"""
def unit_of(ch)
  bs = text_bytes(ch)
  n = length(bs)
  if n == 1
    bs[0]
  elsif n == 2
    (bs[0] - 192) * 64 + bs[1] - 128
  elsif n == 3
    (bs[0] - 224) * 4096 + (bs[1] - 128) * 64 + bs[2] - 128
  else
    whole = (bs[0] - 240) * 262_144 +
      (bs[1] - 128) * 4096 +
      (bs[2] - 128) * 64 +
      bs[3] -
      128
    if half?(whole - HALVES)
      whole - HALVES
    else
      whole
    end
  end
end

def unit_bytes(n, width, big)
  bs = map((i) -> bit_and(shift_right(n, 8 * i), 255), range(width))
  if big
    reverse(bs)
  else
    bs
  end
end

def three_bytes(n)
  [
    224 + shift_right(n, 12),
    128 + bit_and(shift_right(n, 6), 63),
    128 + bit_and(n, 63)
  ]
end

def wide_bytes(n, width, big)
  if width == 2 and n >= 65536
    append(
      unit_bytes(55296 + shift_right(n - 65536, 10), 2, big),
      unit_bytes(56320 + bit_and(n - 65536, 1023), 2, big)
    )
  else
    unit_bytes(n, width, big)
  end
end

@doc """
way_of: how an encoding writes one number: which fit, its bytes, those of a half, and why a number does not fit.
"""
def way_of(coding)
  limit = get({"ascii" => 128, "latin-1" => 256}, coding)
  if not limit.nil?
    {
      coding:,
      width: 1,
      run: true,
      half: nil,
      fits: (n) -> n < limit,
      bytes: (n) -> [n],
      why: "ordinal not in range(#{to_s(limit)})"
    }
  elsif coding == "utf-8"
    {
      coding:,
      width: 1,
      run: true,
      half: three_bytes,
      fits: (n) -> not half?(n),
      bytes: (n) -> text_bytes(code_text(n)),
      why: "surrogates not allowed"
    }
  else
    width = if starts_with?(coding, "utf-32")
      4
    else
      2
    end
    big = ends_with?(coding, "-be")
    {
      coding:,
      width:,
      run: false,
      half: (n) -> unit_bytes(n, width, big),
      fits: (n) -> not half?(n),
      bytes: (n) -> wide_bytes(n, width, big),
      why: "surrogates not allowed"
    }
  end
end

@doc """
encoded: a text as bytes in `utf-8`, `ascii`, `latin-1`, `utf-16` or `utf-32`; the last two start with a mark unless their name ends in `-le` or `-be`. `misfit` is asked about what does not fit, `{coding, points, from, to, why, way}`, and answers bytes and the place to go on from.

    encoded("é", "utf-8", fault) #=> [195, 169]
"""
def encoded(text, coding, misfit)
  plain = coding == "utf-8" and text_bytes(text)
  if plain and not member?(244, plain)
    plain
  else
    w = way_of(coding)
    ps = map(unit_of, chars(text))
    start = if coding == "utf-16" or coding == "utf-32"
      unit_bytes(65279, w.width, false)
    else
      []
    end
    encoded_from(ps, 0, w, misfit, [start])
  end
end

def encoded_from(ps, i, w, misfit, acc)
  n = length(ps)
  fits = w.fits
  bad = find_first((k) -> not fits(ps[k]), range(i, n)) or n
  good = cons(flat_map(range(i, bad), (k) -> written(w, ps[k])), acc)
  if bad >= n
    flat_map(reverse(good), (x) -> x)
  else
    over = if w.run
      find_first((k) -> fits(ps[k]), range(bad, n)) or n
    else
      bad + 1
    end
    [
      bytes,
      next
    ] = misfit(
      {
        coding: w.coding,
        points: map((k) -> ps[k], range(bad, over)),
        from: bad,
        to: over,
        why: w.why,
        way: w
      }
    )
    encoded_from(ps, next, w, misfit, cons(bytes, good))
  end
end

def written(w, n)
  bytes = w.bytes
  bytes(n)
end

@doc """
spelled: a text as an encoding writes it, for what stands in place of a misfit.
"""
def spelled(w, text)
  flat_map(chars(text), (c) -> written(w, unit_of(c)))
end

@doc """
decoded: bytes as text, in the encodings of `encoded`; a mark at the start of `utf-16` and `utf-32` says which end comes first. `misread` is asked about what is no text, `{coding, bytes, all, from, to, why}`, and answers a text and the place to go on from.

    decoded([195, 169], "utf-8", fault) #=> "é"
"""
def decoded(bs, coding, misread)
  if coding == "utf-8"
    bytes_text(bs) or read_from(bs, 0, coding, broken_utf8, misread, [])
  elsif coding == "ascii"
    read_from(bs, 0, coding, broken_ascii, misread, [])
  elsif coding == "latin-1"
    join(map(code_text, bs), "")
  else
    width = if starts_with?(coding, "utf-32")
      4
    else
      2
    end
    mark = (big) -> length(bs) >= width and unit_at(bs, 0, width, big) == 65279
    marked = coding == "utf-16" or coding == "utf-32"
    big = ends_with?(coding, "-be") or marked and mark(true)
    start = if marked and (big or mark(false))
      width
    else
      0
    end
    name = if not marked
      coding
    elsif big
      "#{coding}-be"
    else
      "#{coding}-le"
    end
    wide_from(bs, start, {coding: name, width:, big:}, misread, [])
  end
end

@doc """
read_from: the text of bytes that are read a run at a time: `broken` answers the next bad piece from a place, `[from, size, why]`, or nil when the rest is good.
"""
def read_from(bs, i, coding, broken, misread, acc)
  bad = broken(bs, i)
  if bad.nil?
    join(reverse(cons(run_text(bs, i, length(bs)), acc)), "")
  else
    [from, size, why] = bad
    [text, next] = misread(misread_row(bs, coding, from, from + size, why))
    read_from(
      bs,
      next,
      coding,
      broken,
      misread,
      cons(text, cons(run_text(bs, i, from), acc))
    )
  end
end

def misread_row(bs, coding, from, to, why)
  {
    coding:,
    bytes: map((k) -> bs[k], range(from, to)),
    all: bs,
    from:,
    to:,
    why:
  }
end

def run_text(bs, from, to)
  bytes_text(map((k) -> bs[k], range(from, to)))
end

def broken_ascii(bs, i)
  bad = find_first((k) -> bs[k] > 127, range(i, length(bs)))
  if not bad.nil?
    [bad, 1, "ordinal not in range(128)"]
  end
end

@doc """
broken_utf8: the first bad piece of UTF-8 from a place: its start, how many bytes it is, and why.

    broken_utf8([97, 226, 130], 0) #=> [1, 2, "unexpected end of data"]
"""
def broken_utf8(bs, i)
  at = broken_at(bs, i)
  if not at.nil?
    lead = bs[at]
    if lead < 194 or lead > 244
      [at, 1, "invalid start byte"]
    else
      size = held_run(bs, at, 1, length_at(lead), lead)
      [
        at,
        size,
        if at + size >= length(bs)
          "unexpected end of data"
        else
          "invalid continuation byte"
        end
      ]
    end
  end
end

FIRST = {
  224 => [160, 191],
  237 => [128, 159],
  240 => [144, 191],
  244 => [128, 143]
}

def held_run(bs, at, k, need, lead)
  if k == need or at + k >= length(bs)
    k
  else
    [low, high] = if k == 1
      get(FIRST, lead) or [128, 191]
    else
      [128, 191]
    end
    if bs[at + k] >= low and bs[at + k] <= high
      held_run(bs, at, k + 1, need, lead)
    else
      k
    end
  end
end

@doc """
unit_at: the number `width` bytes hold at a place.

    [unit_at([1, 2], 0, 2, true), unit_at([1, 2], 0, 2, false)] #=> [258, 513]
"""
def unit_at(bs, at, width, big)
  reduce(
    fn(acc, k)
      acc * 256 +
        nth(
          at +
            if big
              k
            else
              width - 1 - k
            end,
          bs
        )
    end,
    0,
    range(width)
  )
end

def wide_from(bs, i, w, misread, acc)
  n = length(bs)
  if i >= n
    join(reverse(acc), "")
  else
    [size, said] = wide_one(bs, i, n, w)
    if integer?(said)
      wide_from(bs, i + size, w, misread, cons(unit_text(said), acc))
    else
      [text, next] = misread(misread_row(bs, w.coding, i, i + size, said))
      wide_from(bs, next, w, misread, cons(text, acc))
    end
  end
end

@doc """
wide_one: how many bytes the next piece of UTF-16 or UTF-32 takes, and its number, or why it has none.
"""
def wide_one(bs, i, n, w)
  if i + w.width > n
    return [n - i, "truncated data"]
  end
  u = unit_at(bs, i, w.width, w.big)
  if w.width == 4
    if half?(u)
      [4, "code point in surrogate code point range(0xd800, 0xe000)"]
    elsif u > 1_114_111
      [4, "code point not in range(0x110000)"]
    else
      [4, u]
    end
  elsif not half?(u)
    [2, u]
  elsif u >= 56320
    [2, "illegal encoding"]
  elsif i + 4 > n
    [n - i, "unexpected end of data"]
  else
    low = unit_at(bs, i + 2, 2, w.big)
    if low >= 56320 and low < 57344
      [4, 65536 + (u - 55296) * 1024 + low - 56320]
    else
      [2, "illegal UTF-16 surrogate"]
    end
  end
end

def hexed(n, width)
  d = text_of(n, 16)
  "#{repeated("0", max(width - length(d), 0))}#{d}"
end

@doc """
unit_escape: a number as the escape that names it.

    map(unit_escape, [233, 55296, 128512]) #=> ["\\xe9", "\\ud800", "\\U0001f600"]
"""
def unit_escape(n)
  if n < 256
    "\\x#{hexed(n, 2)}"
  elsif n < 65536
    "\\u#{hexed(n, 4)}"
  else
    "\\U#{hexed(n, 8)}"
  end
end

@doc """
misfit_by: what `encoded` does with what does not fit: `:skip` it, put a question `:mark`, its `:escape` or its `:reference` (`&#233;`) in its place, give a `:stray` byte back that `misread_by` kept, or write a `:half` as it is. Anything else, and what a rule does not cover, goes to `refuse`.

    encoded("aé", "ascii", misfit_by(:mark, fault)) #=> [97, 63]
"""
def misfit_by(rule, refuse)
  fn(row)
    w = row.way
    half = w.half
    kept = if rule == :stray and w.width == 1
      retsu::take_while(stray?, row.points)
    else
      []
    end
    said = if rule == :skip
      []
    elsif rule == :mark
      flat_map(row.points, (_n) -> written(w, 63))
    elsif rule == :escape
      flat_map(row.points, (n) -> spelled(w, unit_escape(n)))
    elsif rule == :reference
      flat_map(row.points, (n) -> spelled(w, "&##{to_s(n)};"))
    elsif rule == :half and not half.nil? and every?(half?, row.points)
      flat_map(row.points, half)
    end
    if kept != []
      [map((n) -> n - 56320, kept), row.from + length(kept)]
    elsif said.nil?
      refuse(row)
    else
      [said, row.to]
    end
  end
end

def stray?(n)
  n >= 56448 and n < 56576
end

@doc """
misread_by: what `decoded` does with bytes that are no text: `:skip` them, put a `:mark` (U+FFFD) or their `:escape` in their place, keep each as a `:stray` half that `misfit_by` gives back, or read a `:half` as it is. Anything else, and what a rule does not cover, goes to `refuse`.

    decoded([97, 255], "utf-8", misread_by(:escape, fault)) #=> "a\\xff"
"""
def misread_by(rule, refuse)
  fn(row)
    wide = starts_with?(row.coding, "utf-16") or
      starts_with?(row.coding, "utf-32")
    if rule == :skip
      ["", row.to]
    elsif rule == :mark
      [code_text(65533), row.to]
    elsif rule == :escape
      [join(map((b) -> "\\x#{hexed(b, 2)}", row.bytes), ""), row.to]
    elsif rule == :stray and not wide
      [join(map((b) -> unit_text(56320 + b), row.bytes), ""), row.to]
    elsif rule == :half
      half_read(row) or refuse(row)
    else
      refuse(row)
    end
  end
end

@doc """
half_read: the half of a pair that stands where text is refused, and the place after it, or nil when there is none.
"""
def half_read(row)
  bs = row.all
  at = row.from
  narrow = row.coding == "utf-8"
  size = if narrow
    3
  elsif starts_with?(row.coding, "utf-32")
    4
  else
    2
  end
  n = if at + size > length(bs)
    0
  elsif not narrow
    unit_at(bs, at, size, ends_with?(row.coding, "-be"))
  elsif bs[at] == 237 and bs[at + 1] >= 160 and stands_after?(bs[at + 2])
    53248 + (bs[at + 1] - 128) * 64 + bs[at + 2] - 128
  else
    0
  end
  if half?(n)
    [unit_text(n), at + size]
  end
end

def stands_after?(b)
  bit_and(b, 192) == 128
end

@doc """
fault: the rule for a guest that has none of its own: what does not fit is raised as `:misfit`, with its reason.

    encoded("é", "ascii", fault) rescue :misfit #=> :misfit
"""
def fault(row)
  raise(:misfit, "#{row.coding}: #{row.why} at #{to_s(row.from)}")
end

WIDE = %w[utf-16 utf-16-le utf-16-be utf-32 utf-32-le utf-32-be]

test "every text comes back from every encoding that holds it"
  text = "aé蛇😀"
  map(
    fn(c)
      assert decoded(encoded(text, c, fault), c, fault) == text
      assert decoded(encoded("", c, fault), c, fault) == ""
    end,
    cons("utf-8", WIDE)
  )
  assert encoded("aé", "latin-1", fault) == [97, 233]
  assert decoded([97, 233], "latin-1", fault) == "aé"
  assert decoded([97], "ascii", fault) == "a"
end

test "a half goes through every wide encoding when it is let, and is refused when it is not"
  text = "a#{unit_text(55296)}b#{unit_text(56575)}"
  map(
    fn(c)
      bs = encoded(text, c, misfit_by(:half, fault))
      assert decoded(bs, c, misread_by(:half, fault)) == text
      assert (encoded(text, c, fault) rescue :misfit) == :misfit
      assert (decoded(bs, c, fault) rescue :misfit) == :misfit
    end,
    cons("utf-8", WIDE)
  )
  assert (encoded(text, "ascii", misfit_by(:half, fault)) rescue :misfit) ==
    :misfit
end

test "each rule puts its own thing in place of what does not fit"
  by = fn(rule, coding)
    bytes_text(encoded("é😀a", coding, misfit_by(rule, fault)))
  end
  assert map((r) -> by(r, "ascii"), %i[skip mark escape reference]) ==
    ["a", "??a", "\\xe9\\U0001f600a", "&#233;&#128512;a"]
  assert encoded(unit_text(55296), "utf-16-be", misfit_by(:mark, fault)) ==
    [0, 63]
end

test "a stray byte is kept as a half, and given back"
  bs = [97, 255, 195, 169, 226, 130]
  text = decoded(bs, "utf-8", misread_by(:stray, fault))
  assert map(unit_of, chars(text)) == [97, 56575, 233, 56546, 56450]
  assert encoded(text, "utf-8", misfit_by(:stray, fault)) == bs
  assert (encoded(
    "#{unit_text(56575)}#{unit_text(55296)}",
    "utf-8",
    misfit_by(:stray, fault)
  ) rescue
    :misfit) == :misfit
  assert (decoded([0], "utf-16-le", misread_by(:stray, fault)) rescue
    :misfit) == :misfit
end

test "bytes that are no text are skipped, marked or named"
  by = (rule, bs) -> decoded(bs, "utf-8", misread_by(rule, fault))
  assert map((r) -> by(r, [240, 159, 152, 120]), %i[skip mark escape]) ==
    ["x", "�x", "\\xf0\\x9f\\x98x"]
  assert by(:mark, [237, 160, 128]) == "���"
  assert decoded([97, 200], "ascii", misread_by(:skip, fault)) == "a"
end

test "why a piece is no text, and how long it is"
  assert broken_utf8([97], 0).nil?
  assert broken_utf8([255], 0) == [0, 1, "invalid start byte"]
  assert broken_utf8([237, 160, 128], 0) == [0, 1, "invalid continuation byte"]
  one = (bs, width) -> wide_one(bs, 0, length(bs), {width:, big: true})
  assert one([0], 2) == [1, "truncated data"]
  assert one([216, 0], 2) == [2, "unexpected end of data"]
  assert one([216, 0, 0, 97], 2) == [2, "illegal UTF-16 surrogate"]
  assert one([220, 0, 0, 97], 2) == [2, "illegal encoding"]
  assert one([0, 17, 0, 0], 4)[1] == "code point not in range(0x110000)"
  assert one([0, 0, 216, 0], 4)[0] == 4
end

test "the mark at the start names the order of the bytes, and is no character"
  text = "aé😀"
  by = (c) -> encoded(text, c, fault)
  assert decoded(append([254, 255], by("utf-16-be")), "utf-16", fault) == text
  assert decoded(append([255, 254], by("utf-16-le")), "utf-16", fault) == text
  assert decoded(by("utf-16-le"), "utf-16", fault) == text
  assert decoded(append([0, 0, 254, 255], by("utf-32-be")), "utf-32", fault) ==
    text
  assert decoded([97], "utf-16", misread_by(:skip, fault)) == ""
end

test "a half is given back only where a half stands"
  assert half_read({all: [237, 160], from: 0, coding: "utf-8"}).nil?
  assert half_read({all: [97, 98, 99], from: 0, coding: "utf-8"}).nil?
  assert half_read({all: [237, 160, 128], from: 0, coding: "utf-8"})[1] == 3
  assert half_read({all: [0, 97], from: 0, coding: "utf-16-be"}).nil?
  assert half_read({all: [0, 0, 216, 0], from: 0, coding: "utf-32-be"})[1] == 4
end

test "a run of held bytes ends at the first that does not belong"
  assert held_run([225, 128, 128], 0, 1, 3, 225) == 3
  assert held_run([225, 128], 0, 1, 3, 225) == 2
  assert held_run([224, 128, 128], 0, 1, 3, 224) == 1
  assert held_run([225, 128, 97], 0, 1, 3, 225) == 2
end
