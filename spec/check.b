@moduledoc """
The spec held against the code, both ways: `blue run spec/check.b` says where they part, one sentence each, and ends with status 1 when they do. A law of this project alone is one more list appended in `found`.

    found #=> []
"""

use("genba", %i[checkout drift status tests_under])
use("junjo", [:sort])
use("moji", [:before_first])
use("retsu", %i[first flat_map last])
use("shiyou", %i[owed promises])
use("tsukiawase", [:verdict])

@doc """
found: Every place the spec and the code part, as sentences.

    found #=> []
"""
def found()
  append(
    drift(promises, owed, tests_under(checkout)),
    tied(shared),
    unmapped(parts, read_file("#{checkout}/docs/ABSORB.md"))
  )
end

@doc """
GUEST_WORDS: The words that belong to a guest language and not to this package.
"""
GUEST_WORDS = [
  "\"yuketsu/",
  "\"yuketsu\"",
  ":blood_",
  "\"hebi/",
  "\"hebi\"",
  ":python_",
  "\"goban/",
  "\"goban\"",
  ":go_"
]

@doc """
parts: The name of every shared part, one folder each.
"""
def parts()
  map(
    first,
    filter(
      (n) -> n[0] != "tsugiki" and ends_with?(n[1], "/#{n[0]}/#{n[0]}.b"),
      map((f) -> [before_first(last(split(f[0], "/")), "."), f[0]], shared)
    )
  )
end

@doc """
unmapped: The shared parts the map for the next guest leaves out, as sentences: a part nobody can find is written a second time.

    unmapped(%w[a b], "| x | `a` |") #=> ["`b` is shared, and docs/ABSORB.md does not say what it is for"]
"""
def unmapped(names, map_text)
  map(
    (n) -> "`#{n}` is shared, and docs/ABSORB.md does not say what it is for",
    filter((n) -> text_index(map_text, "`#{n}`", 0) < 0, names)
  )
end

@doc """
shared: Every file of the parts all guest languages use, as path and text.
"""
def shared()
  map(
    (f) -> [f, read_file(f)],
    filter(
      (f) -> ends_with?(f, ".b"),
      sort(walk_dir("#{checkout}/bidamas/tsugiki"))
    )
  )
end

@doc """
tied: The shared files that load a guest or raise a fault under its name, as sentences: a part every language uses knows none of them.

    tied([["a.b", "raise(:blood_syntax)"]]) #=> ["a.b is shared, and it holds `:blood_`"]
"""
def tied(files)
  flat_map(
    files,
    fn(f)
      map(
        (w) -> "#{f[0]} is shared, and it holds `#{w}`",
        filter((w) -> text_index(f[1], w, 0) >= 0, GUEST_WORDS)
      )
    end
  )
end

test "the shared parts are read, and none of them knows a guest"
  assert length(shared) >= 18
  assert tied(shared) == []
  assert length(tied([["a.b", "use(\"yuketsu/yomu\")"]])) == 1
end

test "every shared part is on the map the next guest reads"
  assert length(parts) >= 27
  assert unmapped(parts, read_file("#{checkout}/docs/ABSORB.md")) == []
  assert length(unmapped(["nobody"], "`somebody`")) == 1
end

test "the spec and the code agree"
  assert found == []
end

@doc """
main: Compares the code with the spec, prints every difference, and exits by what it found.
"""
def main()
  parted = found
  write_stdout(unlines(verdict(parted, owed)))
  exit_with(status(parted))
end
