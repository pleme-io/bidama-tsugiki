@moduledoc """
mochimono (持ち物, belongings): the variables a guest program was given, with what the guest itself has changed. The variables of this program stay as they are.

    variable_put("", "x") #=> false
"""

use("moji", [:after_first])
use("retsu", [:first])

@doc """
VARS: the guest's variables as `NAME=value`, or nil until somebody asks for all of them.
"""
VARS = cell(nil)

@doc """
variables: every variable the guest's program was given, as `NAME=value`, in the machine's order, with what the guest itself has changed.
"""
def variables()
  if cell_get(VARS).nil?
    cell_put(VARS, given_variables)
  end
  cell_get(VARS)
end

def given_variables()
  filter(
    (v) -> contains?(v, "="),
    split(exec_capture("env", "-0").stdout, "\u{0}")
  ) rescue
    []
end

@doc """
variable_pairs: every variable as its name and its value.
"""
def variable_pairs()
  map((v) -> [first(split(v, "=")), after_first(v, "=")], variables)
end

@doc """
variable_put: a variable the guest sets for itself and for the programs it starts, or takes away with nil. False when no variable can have the name.

    variable_put("A=B", "x") #=> false
"""
def variable_put(name, value)
  if name == "" or contains?(name, "=")
    false
  else
    others = filter((v) -> not starts_with?(v, "#{name}="), variables)
    cell_put(
      VARS,
      if value.nil?
        others
      else
        append(others, ["#{name}=#{value}"])
      end
    )
    true
  end
end

@doc """
setting: one variable: whether it is set, and its value.

    setting("MOCHIMONO_NONE") #=> [false, ""]
"""
def setting(name)
  if cell_get(VARS).nil?
    v = getenv(name)
    [v != nil, to_s(v)]
  else
    v = find(cell_get(VARS), (v) -> starts_with?(v, "#{name}="))
    [
      v != nil,
      if v.nil?
        ""
      else
        after_first(v, "=")
      end
    ]
  end
end

KEEPERS = %w[/bin /usr/bin]

@doc """
BY_NAME: whether a program asked for in `/bin` or `/usr/bin` that is not there is looked for by its name. Off, a path is only a path, as the machine itself has it.
"""
BY_NAME = cell(true)

@doc """
found_here: where a program is on this machine. A bare name is looked for in the guest's `PATH`, as C's `posix_spawnp` does, whatever variables the program itself is given. A path in `/bin` or `/usr/bin` that this machine does not have goes by its name while `BY_NAME` holds, for a machine that keeps its programs elsewhere.

    found_here("/nowhere/at/all") #=> "/nowhere/at/all"
"""
def found_here(program)
  if contains?(program, "/") and
      (
        path_exists(program) or
        not cell_get(BY_NAME) or
        not member?(path_dirname(program), KEEPERS)
      )
    program
  else
    name = path_basename(program)
    dir = find(
      split(setting("PATH")[1], ":"),
      (d) -> d != "" and path_exists("#{d}/#{name}")
    )
    if dir.nil?
      program
    else
      "#{dir}/#{name}"
    end
  end
end

test "a variable the guest sets is seen by the guest, and this program's own stay", {
  kind: :integration,
  allow: %i[environment process]
}
  cell_put(VARS, nil)
  assert setting("YADO_NONE") == [false, ""]
  assert not empty?(variables)
  assert variable_put("YADO_NONE", "a=b")
  assert setting("YADO_NONE") == [true, "a=b"]
  assert not any?((v) -> starts_with?(v, "YADO_NONE="), given_variables)
  assert member?("YADO_NONE=a=b", variables)
  assert member?(%w[YADO_NONE a=b], variable_pairs)
  assert variable_put("YADO_NONE", nil)
  assert setting("YADO_NONE") == [false, ""]
  assert not variable_put("A=B", "x")
  cell_put(VARS, nil)
end

test "a program is found by its name where the machine keeps it, and a path is only a path when that is off", {
  kind: :integration,
  allow: %i[entropy environment filesystem process]
}
  dir = temp_dir("mochimono")
  write_file("#{dir}/only-here", "")
  variable_put("PATH", "/nowhere:#{dir}")
  held = "#{dir}/only-here"
  assert found_here("only-here") == held
  assert found_here("/bin/only-here") == held
  assert found_here("/usr/bin/only-here") == held
  assert found_here("/opt/only-here") == "/opt/only-here"
  assert found_here(held) == held
  assert found_here("/bin/not-anywhere") == "/bin/not-anywhere"
  cell_put(BY_NAME, false)
  assert found_here("/bin/only-here") == "/bin/only-here"
  assert found_here("only-here") == held
  cell_put(BY_NAME, true)
  cell_put(VARS, nil)
  rm_rf(dir)
end
