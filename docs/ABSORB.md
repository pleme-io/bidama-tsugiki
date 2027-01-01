# Absorb the next language

Up: [README](../README.md) · Doctrine: [`theory/TSUGIKI.md`](https://github.com/pleme-io/theory/blob/main/TSUGIKI.md) · Worked examples: [`bidama-yuketsu`](https://github.com/pleme-io/bidama-yuketsu) (Blood), [`bidama-hebi`](https://github.com/pleme-io/bidama-hebi) (Python), [`bidama-goban`](https://github.com/pleme-io/bidama-goban) (Go)

```mermaid
flowchart LR
  T[source text] --> K[kumu<br/>a tree] --> U[utsusu<br/>blue's own forms]
  U -->|live| R[run, each definition at its first call]
  U -->|frozen| Z[touketsu<br/>a blue program]
  G[tsugiki<br/>shared by every guest language] --> U
  G --> R
  L[layers<br/>parts of the guest's library, replaced by name] --> U
```

## What you get, and what you write

| Part | Who has it | Where |
|---|---|---|
| A place in the tokens, refusals, blocks by indentation | ✅ shared | `shiori`, `dansa` |
| Return, break, failure, trap, cleanups | ✅ shared | `nagare` |
| A body that stops and goes on, threads that take turns | ✅ shared | `tomarigi`, `koutai` |
| A lowered program cut where it may wait; the way a fault came | ✅ shared | `ikitsugi`, `atosaki` |
| Numbers: fixed widths, any size, a Float in digits | ✅ shared | `haba`, `keta`, `shousuu` |
| Text: stray bytes, every encoding, half characters | ✅ shared | `namamoji`, `yomikae` |
| Tables in order, classes, patterns, memory | ✅ shared | `sekijun`, `yobisaki`, `moyou`, `kiokuiki` |
| A parse kept under the hash of its text; a form made into a value | ✅ shared | `kura`, `kumiki` |
| How close it runs to its own language, one position per axis | ✅ shared | `kurai` |
| Machine code, and which functions earn it | ✅ shared | `tanzou`, `kaji` |
| A lowered program written as a blue program | ✅ shared | `touketsu` |
| Files, streams, sockets, clock, other programs, itself started again | ✅ shared | `yado`, `haken`, `mochimono` |
| The mode, times and links of a file | ✅ shared | `nifuda` |
| Which open files, sockets and clocks are ready | ✅ shared | `mihari` |
| Tokens, grammar, names to files, tree to forms | ❌ you write it | `yuketsu/yomu`, `kumu`, `hon`, `utsusu` |
| Words of its standard types | ❌ you write it | `yuketsu/miyaku`, `hebi/kotoba`, `goban/mono` |

`spec/check.b` is red when a shared part is missing from this table: a part nobody can
find is written a second time.

## Give each construct one home

Take the first row that fits, and only one. The reason is in
[`theory/TSUGIKI.md`](https://github.com/pleme-io/theory/blob/main/TSUGIKI.md#the-map-one-construct-one-home).

| # | The construct | Its home |
|---|---|---|
| 1 | means what one of blue's forms means | that form, written by the lowering |
| 2 | needs a behaviour that a shared part has | that part |
| 3 | needs a behaviour that you can name a second guest for | a new part in `tsugiki`, tested alone first |
| 4 | is this guest's alone | the guest's own words |
| 5 | is a library function near the machine | a layer, by name, in the guest's language |
| 6 | has no home yet | `:guest_missing`, with its name |

## The order that worked

1. **Parse the whole tree of its own source first.** The parse rate is the first honest number.
2. **Lower at the first call.** A gap then costs one test, not the program.
3. **Refuse by name.** Each gap raises `:guest_missing` with the word that is missing. The tally of those names is the work list.
4. **Run its own tests.** They are the specification. Compare output byte for byte with the real compiler.
5. **Replace the machine by name.** Write a layer in the guest language over the few functions that touch memory or the kernel.
6. **Freeze last.** The frozen program starts at once.

## Traps we paid for

| Trap | Rule |
|---|---|
| A local variable had the name of a type, and 45 tests failed | a local name always wins |
| `0.0 - x` loses the sign of zero | negate with `x * -1.0` |
| Two workers wrote one cache file | a random name, then a rename |
| A new field in the tree was not in the list of names | each run parsed the file again; raise `FORM` and add the name |
| A test read the guest's own memory layout | count those tests apart; they are not a gap in the language |
| Text with control characters froze wrong, so one file gave 55 of 110 frozen and 108 live | run a sample live and frozen before a full count |
| A judge skipped every program that needs the real library, and was green | declare the library as a tool of the check, and count what ran |
| One process judged 57 programs and took 13 GB | one process for each program |
| A test asked for `/bin/echo`, and this machine keeps it elsewhere | `mochimono::found_here`, on by default, with a switch |
