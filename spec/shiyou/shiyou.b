@moduledoc """
shiyou (仕様): what tsugiki keeps and what it owes. This is the one place to change first; `spec/check.b` holds it against the code.

    size(promises) > 0 #=> true
"""

use("retsu", [:size])

@doc """
promises: What tsugiki keeps, one promise a level. Each `name` is the name of a test, and `says` is the promise in plain words.

    promises[0][:name] #=> "a frame that is left gives back the one before"
"""
def promises()
  [
    {
      name: "a frame that is left gives back the one before",
      says: "a fault can say the way it came"
    },
    {
      name: "no lines are only the end",
      says: "a language whose blocks are indentation reads them here"
    },
    {
      name: "unsigned words hold past the signed range",
      says: "every width wraps, traps and divides as its own rule says"
    },
    {
      name: "a copy of the program runs on a state of its own, and its end is asked for by its number",
      says: "a guest starts programs and goes on while they run"
    },
    {
      name: "a number that fits is an Int, and equal numbers are equal values",
      says: "a language with no largest number has none"
    },
    {
      name: "a run of bytes moved by the word is the one moved byte by byte, at every start and length",
      says: "a guest with pointers has addresses"
    },
    {
      name: "threads go on in turn until what the main program waits for has come",
      says: "threads take turns on one processor"
    },
    {
      name: "a form reaches the words it names, each worked out once",
      says: "a lowered program names the words it runs on, and no others"
    },
    {
      name: "no items is a tree too",
      says: "a source file is parsed once for its text"
    },
    {
      name: "nothing asked is blue's own defaults, one per axis",
      says: "a guest's own way of running is asked for, one axis at a time"
    },
    {
      name: "a lookout says which end of a pipe is ready",
      says: "one place says which open numbers are ready"
    },
    {
      name: "a variable the guest sets is seen by the guest, and this program's own stay",
      says: "a guest changes its own variables and never this program's"
    },
    {
      name: "a run gives back what the rest needs",
      says: "a regular expression matches as backtracking engines do"
    },
    {
      name: "a refused word of the machine names its number, or none",
      says: "control flow is the guest's"
    },
    {
      name: "a mended text has one mark for each broken character",
      says: "a text may hold any byte"
    },
    {
      name: "a key written again keeps its place, and one removed and written again goes last",
      says: "a table keeps the order its keys came in"
    },
    {
      name: "a list is read up to its close, with or without a sign between",
      says: "any grammar reads its tokens from one kind of place"
    },
    {
      name: "a tie goes to the even digit, and what only looks like a tie does not",
      says: "a Float prints exactly"
    },
    {
      name: "a forged program answers as the slow way does, and a trap is no answer",
      says: "typed number code of any guest becomes machine code, and gives the same answers"
    },
    {
      name: "a body goes on where it stopped, with what it was sent",
      says: "generators and tasks stop in the middle and go on"
    },
    {
      name: "a return, a break and a failure each stop at their own word",
      says: "control flow is the guest's"
    },
    {
      name: "cleanups run newest first, and a trap runs none",
      says: "a cleanup and a trap mean what the guest says"
    },
    {
      name: "a number of 32 bits turns within its bits",
      says: "a wrapping word wraps at its own size"
    },
    {
      name: "a division truncates and its remainder keeps the sign",
      says: "division is the guest's, not blue's"
    },
    {
      name: "an open file does only what it was opened for, and its place moves",
      says: "a guest's own descriptor code runs over blue's file words"
    },
    {
      name: "a layer of one position holds only there, and a wrong place is refused",
      says: "in a folder of layers, `at/AXIS/POSITION` is read only when the run is at that position"
    },
    {
      name: "every byte comes back as it was, alone and beside text",
      says: "a text may hold any byte, when the guest asks for it"
    },
    {
      name: "a block is freed once, and nothing is read outside a block",
      says: "a wrong address is a trap, never an answer"
    },
    {name: "an overflow is a trap", says: "numbers keep their width"},
    {
      name: "a word nobody wrote is refused by name",
      says: "what is missing is named, never guessed"
    },
    {
      name: "a stray byte is kept as a half, and given back",
      says: "text from any bytes comes back as the same bytes"
    },
    {
      name: "a half goes through every wide encoding when it is let, and is refused when it is not",
      says: "half of a character is kept in a guest's text"
    },
    {
      name: "a text comes back from its form, control characters too",
      says: "a frozen program holds the same values as a live one"
    },
    {
      name: "a pair's two ends each read what the other writes, and one way can end alone",
      says: "the machine's words answer a number and a value, never a raise"
    },
    {
      name: "a class with no parents is its own order",
      says: "a name is found in the class the guest says is next"
    }
  ]
end

@doc """
owed: What tsugiki does not do yet, each with what it waits for.

    size(owed) #=> 2
"""
def owed()
  [
    {
      name: "two threads run at the same time",
      says: "threads take turns on one processor",
      after: []
    },
    {
      name: "a third guest language uses the parts as they are",
      says: "two do: Blood and Python",
      after: []
    }
  ]
end
