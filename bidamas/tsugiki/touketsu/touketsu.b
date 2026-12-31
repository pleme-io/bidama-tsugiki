@moduledoc """
touketsu (凍結), freezing: a lowered guest program as one text of forms, which a blue macro expands. A frozen program starts at once, and every engine of blue can compile it.

    written(first(read_forms("(f :a)"))) #=> "(f :a)"
"""

use("retsu", %i[first rest])

@doc """
written: a form as the text that reads back as it.

    written([1, nil, true]) #=> "(1 () #t)"
"""
def written(form)
  if list?(form)
    "(#{join(map(written, form), " ")})"
  elsif string?(form)
    "\"#{replace(replace(form, "\\", "\\\\"), "\"", "\\\"")}\""
  elsif form.nil?
    "()"
  elsif form == true
    "#t"
  elsif form == false
    "#f"
  elsif map?(form)
    raise(:unabsorbed, "a value inside a form")
  elsif keyword?(form)
    ":#{form}"
  elsif symbol?(form) or number?(form)
    to_s(form)
  else
    raise(:unabsorbed, "a value inside a form")
  end
end

@doc """
valued: a value as the text of the form that builds it.

    valued([1, nil]) #=> "(list 1 ())"
"""
def valued(x)
  if list?(x)
    "(list #{join(map(valued, x), " ")})"
  elsif map?(x)
    "(hash-map #{join(map((kv) -> "#{valued(kv[0])} #{valued(kv[1])}", map_entries(x)), " ")})"
  else
    written(x)
  end
end

@doc """
reached: every definition the roots reach, each once, with its text. `made` answers a definition by its name; one that cannot be made stands as a raise, so it costs only the test that calls it.
"""
def reached(roots, named, made)
  grown({}, roots, named, made)
end

def grown(done, todo, named, made)
  if todo == []
    done
  else
    n = first(todo)
    if get(done, n) != nil
      grown(done, rest(todo), named, made)
    else
      d = tried(made, n)
      grown(
        assoc(done, n, written(d)),
        append(filter((x) -> get(done, x).nil?, named(d)), rest(todo)),
        named,
        made
      )
    end
  end
end

def tried(made, n)
  d = made(n)
  written(d)
  d
rescue e
  [
    word_named("lambda"),
    [word_named("&rest"), word_named("_xs")],
    [word_named("thaw-lost"), to_s(e.kind), e.message]
  ]
end

def word_named(name)
  first(read_forms(name))
end

test "a text comes back from its form, control characters too"
  text = bytes_text(append(range(0, 128), [195, 169]))
  assert first(read_forms(written(text))) == text
end

test "a form that names no value is refused, and every plain one is written"
  assert map(written, [false, :a, 1.5, "a\"b"]) ==
    ["#f", ":a", "1.5", "\"a\\\"b\""]
  assert valued([1, [nil]]) == "(list 1 (list ()))"
  assert valued({"a" => 1}) == "(hash-map \"a\" 1)"
  assert (written({}) rescue :unabsorbed) == :unabsorbed
  assert (written(() -> 1) rescue :unabsorbed) == :unabsorbed
end

test "each definition a root reaches is frozen once, and a lost one stands as a raise"
  forms = {"a" => %w[b c], "b" => ["a"]}
  made = fn(n)
    if n == "c"
      raise(:gone, "no body")
    end
    map(word_named, get(forms, n))
  end
  named = (d) -> filter((n) -> contains?(written(d), n), %w[a b c])
  got = reached(["a"], named, made)
  assert [got["a"], got["b"]] == ["(b c)", "(a)"]
  assert got["c"] == "(lambda (&rest _xs) (thaw-lost \"gone\" \"no body\"))"
  assert grown(got, ["a"], named, made) == got
  assert tried(made, "b") == [word_named("a")]
end
