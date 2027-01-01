# bidama-tsugiki 接ぎ木 — what any guest language needs to run on blue

A guest language brings its parser and its lowering. The rest is here, and names no
language. Three guests stand on it: Blood (`bidama-yuketsu`), Python (`bidama-hebi`) and
Go (`bidama-goban`).

```mermaid
flowchart BT
  t["tsugiki: 27 shared parts"] --> y["yuketsu: Blood"]
  t --> h["hebi: Python"]
  t --> g["goban: Go"]
  t -.-> n["the next guest"]
```

| A guest needs | Take |
|---|---|
| to read its source | `shiori` (a place in the tokens), `dansa` (blocks by indentation) |
| control flow | `nagare` (return, break, failure, trap), `tomarigi` (a body that stops and goes on), `koutai` (threads that take turns), `ikitsugi` (a program cut where it may wait, each piece a step), `atosaki` (the way a fault came) |
| numbers | `haba` (fixed widths), `keta` (any size), `shousuu` (a Float in digits) |
| values | `sekijun` (a table in order), `namamoji` (text of any bytes), `yomikae` (text to bytes and back in every encoding, half characters included), `kiokuiki` (memory with addresses), `moyou` (patterns), `yobisaki` (classes) |
| the machine | `yado` (files, sockets, clocks), `haken` (child programs, and the guest program itself started again), `mihari` (what is ready), `mochimono` (its variables), `nifuda` (the modes, times and links of its files) |
| to run | `kumiki` (forms to values), `kura` (parse once), `touketsu` (freeze to a file), `tanzou` (machine code), `kaji` (which functions become machine code, and when that pays) |
| to choose how close it runs to its own language | `kurai` |

To absorb a language, start at [docs/ABSORB.md](docs/ABSORB.md).

A part comes here when the next guest you can name also needs it. It is built and tested
alone first, and `spec/check.b` refuses one that names a guest.
