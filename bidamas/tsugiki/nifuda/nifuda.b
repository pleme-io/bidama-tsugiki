@moduledoc """
nifuda (荷札, the tag a parcel carries): what the machine keeps about a path beside its bytes, read and changed: its mode, its times, and where a link points. A refusal reads as one of blue's own file words, so a guest tells all of them one way.

    octal(420) #=> "644"
"""

use("hizuke", [:rfc3339_of_ms])
use("junjo", [:sort])
use("moji", %i[before_first pad_left])

@doc """
octal: a mode as `chmod` reads it.

    map(octal, [0, 493, 2541]) #=> ["0", "755", "4755"]
"""
def octal(n)
  if n < 8
    to_s(n)
  else
    "#{octal(floor(n / 8))}#{n % 8}"
  end
end

@doc """
tag: what the machine keeps about a path, as `file_status` gives it, or nil when nothing is there. `follow` false tells of a link itself.

    tag("/nowhere/at/all", true) #=> nil
"""
def tag(path, follow)
  file_status(path, follow)
rescue e
  if not contains?(e.message, "No such file")
    raise(e)
  end
end

@doc """
mode_put: give a path its permission bits.
"""
def mode_put(path, mode)
  told("chmod", octal(mode), "--", path)
end

@doc """
link_put: make `path` a link that points at `target`, which need not be there.
"""
def link_put(target, path)
  free(path)
  told("ln", "-s", "--", target, path)
end

@doc """
name_put: give a file that is there one more name.
"""
def name_put(from, to)
  free(to)
  told("ln", "--", from, to)
end

def free(path)
  if tag(path, false) != nil
    refused("ln", "#{path}: File exists")
  end
end

@doc """
points_at: where a link points, as it was written. Refused for a path that is no link.
"""
def points_at(path)
  t = tag(path, false)
  if t.nil?
    refused("readlink", "#{path}: No such file or directory")
  elsif t.kind != :link
    refused("readlink", "#{path}: Invalid argument")
  end
  exec_capture("readlink", "-n", "--", path).stdout
end

@doc """
owner_put: give a path to a user and a group by their numbers, a link itself when `follow` is false.
"""
def owner_put(path, user, group, follow)
  way = if follow
    []
  else
    ["-h"]
  end
  told("chown", *append(way, ["#{to_s(user)}:#{to_s(group)}", "--", path]))
end

@doc """
times_put: when a path was last read and last changed, each in nanoseconds since 1970; nil leaves that one as it is.
"""
def times_put(path, read, changed)
  map(
    fn(row)
      if row[1] != nil
        told("touch", row[0], "-d", moment(row[1]), "--", path)
      end
    end,
    [["-a", read], ["-m", changed]]
  )
  nil
end

@doc """
moment: a time in nanoseconds since 1970 as `touch` reads it.

    moment(1_577_934_245_000_000_007) #=> "2020-01-02T03:04:05.000000007Z"
"""
def moment(ns)
  seconds = floor(ns / 1_000_000_000)
  clock = before_first(rfc3339_of_ms(seconds * 1000), ".")
  "#{clock}.#{pad_left(to_s(ns - seconds * 1_000_000_000), 9, "0")}Z"
end

def told(*words)
  r = exec_capture("env", "LC_ALL=C", *words)
  if r.status != 0
    refused(words[0], trim(r.stderr))
  end
end

@doc """
NUMBERS: the machine's number for what its small programs say in words.
"""
NUMBERS = {
  "Operation not permitted" => 1,
  "No such file or directory" => 2,
  "Permission denied" => 13,
  "File exists" => 17,
  "Not a directory" => 20,
  "Invalid argument" => 22,
  "Read-only file system" => 30
}

def refused(word, why)
  n = find(map_entries(NUMBERS), (kv) -> ends_with?(why, kv[0]))
  tail = if n != nil
    " (os error #{to_s(n[1])})"
  else
    ""
  end
  raise(:native_fn, "in native `#{word}`: #{why}#{tail}")
end

def refusal(f)
  f()
  ""
rescue e
  e.message
end

test "a path's mode and times are what was put there", {
  kind: :integration,
  allow: %i[entropy filesystem process]
}
  path = "#{temp_dir("nifuda")}/-a b"
  write_file(path, "x")
  mode_put(path, 256)
  assert octal(tag(path, true).mode) == "400"
  mode_put(path, 493)
  assert tag(path, true).mode == 493
  times_put(path, nil, 1_577_934_245_000_000_007)
  assert tag(path, true).modified == 1_577_934_245_000_000_007
  assert tag(path, true).accessed != 1_577_934_245_000_000_007
  times_put(path, -1_500_000_000, nil)
  assert tag(path, true).accessed == -1_500_000_000
  assert contains?(
    refusal(() -> mode_put("#{path}.no", 420)),
    "No such file or directory (os error 2)"
  )
  own = tag(path, true)
  owner_put(path, own.owner, own.group, false)
  assert tag(path, true).owner == own.owner
end

test "a link points where it was told, there or not, and a second name is the same file", {
  kind: :integration,
  allow: %i[entropy filesystem process]
}
  dir = temp_dir("nifuda")
  link_put(join_lines(["nowhere", "at all"]), "#{dir}/l")
  assert points_at("#{dir}/l") == join_lines(["nowhere", "at all"])
  assert tag("#{dir}/l", true).nil?
  assert tag("#{dir}/l", false).kind == :link
  assert contains?(refusal(() -> link_put("x", "#{dir}/l")), "File exists")
  write_file("#{dir}/a", "x")
  name_put("#{dir}/a", "#{dir}/b")
  assert tag("#{dir}/a", true).inode == tag("#{dir}/b", true).inode
  assert contains?(refusal(() -> points_at("#{dir}/a")), "Invalid argument")
  assert contains?(refusal(() -> points_at("#{dir}/c")), "No such file")
  assert sort(map(path_basename, ls(dir))) == %w[a b l]
end

test "moment"
  assert moment(1_577_934_245_000_000_007) == "2020-01-02T03:04:05.000000007Z"
end
