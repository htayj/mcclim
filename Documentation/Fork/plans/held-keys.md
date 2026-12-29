# Held keys, and keys beside text

All four steps are built: the rule for a held key, the mark on a repeated press, and presses and releases
of keys that also give text. The rule is point 5 of
[silica-contract.md](../reports/silica-contract.md).

## The case that asks for it

A program asks a question that ends something, and wants the answer only if the user holds `y` for a
second. On SDL2 with text input on it gets the text "y", once and then again and again, and nothing when the
key comes up. It cannot tell a held key from a key pressed many times, and not when it is let go. A terminal
pane has the same trouble if the program in it asks for releases.

Today such a pane can turn text input off with `set-mirror-ime` while it asks. Then `y` comes as a press and
a release. It still cannot tell a repeated press from a new one on every port.

## What arrives now

Measured on Xvfb with key repeat turned on, each key held for 1.5 s. The first repeat came after 0.66 s and
the others every 40 ms.

| Key held | CLX | SDL2, text input on |
|---|---|---|
| Up, Return, Control+d | press, then a release and a press for each repeat, at the end a release | press, then a press for each repeat, at the end one release |
| d | the same | text "d" for the press and for each repeat, no press, no release |
| Shift, Control | one press, one release | one press, one release |

SDL marks each repeated press. The port reads the mark and drops it. On CLX the release and the press of a
repeat came within 2 ms, mostly in the same one. Not measured: a window manager, a real keyboard, an input method, Wayland.

## What the references have

- **The specification** has the two event classes with a key name and a character. It says nothing of
  repeats, and does not know text input.
- **Franz CLIM** has no mark for a repeat. Its Genera port makes a press and a release for each character
  typed, so a held key gives pairs. One path of its Xt port drops releases.
- **Genera's own CLIM** was not looked at.

So no reference decides this.

## 1. The rule for a held key

> A held key gives one press, then further presses while the server repeats it, and one release at the end.
> A modifier key does not repeat. No release is promised once the keyboard has gone to another window.

SDL2 does this for every key that comes as a press. CLX drops the release before a repeated press.
The XKB extension could turn these releases off, but our CLX library does not have it. So the port looks at
the event after a release. If that is a press of the same key with the same time stamp, it leaves the
release out.

What can break: a program on CLX that takes each release for the end of a key gets fewer of them, which is
what it wanted.

## 2. The mark on a repeated press

`keyboard-event-repeat-p event`, exported from `CLIM-EXTENSIONS`. True for a press that the server repeats,
false for everything else.

The port gives the mark with the event. SDL has one. On CLX a repeat is known by the release before it,
which has the same time stamp, so the port marks the press after a release that it has left out. Neither
port counts which keys are down. So a release that was lost, for example to a menu, or a second keyboard
with the same key does not make a new press a repeat.

On CLX, a key that is held while the keyboard goes to another window and comes back is marked as a repeat.
SDL2 sends a release when the keyboard leaves, forgets the key, and does not mark the first press after the
keyboard comes back. So the port marks it. X sends a list of the keys that are down right after the keyboard
has come. The port keeps it until the keyboard comes again, and takes a key out when it is let go. To ask
for the keys later would be wrong: the answer already has a key that was pressed just then. Wayland has no
such list in SDL2, and nothing is marked there. A port that gives no mark has no repeats to tell.

## 3. Presses and releases beside text

`sheet-wants-key-events-p sheet`, a generic function exported from `CLIM-EXTENSIONS`. The default is false,
and then nothing changes. A pane that answers true gets, while text input is on,

- each press and each release of every key, as `key-press-event` and `key-release-event`, with the mark, and
- the text as well, as `window-ime-commit-event`.

Such a pane must take its text only from the text events. A press of `d` has the character `d` too, and a
pane that uses both inserts it twice. So standard streams, text fields and editors never answer true.

**Only the text tells the letter.** The name and the character of a press need not. With a Russian layout,
the key that types U+043D was seen on SDL2 as a press named `y`, by its place on a US keyboard.

**The order.** The text of a press comes after it and before any other press or release, of the same key too.
So a pane can pair them. No text before the next key event means that the press gave none. An input method
can break this: it can take a press for itself, so that there is text and no press, or give the text later.
SDL does not tell a program which press a text belongs to.

### Giving up a composition

A program must be able to give up text that an input method has begun and not finished, for example when a
question takes the keyboard. `port-discard-composition port`, exported from `CLIM-EXTENSIONS`: the input
method forgets the open text, no commit comes for it, and the pane hears of an empty composition. It does
nothing where the port has no input method.

`set-mirror-ime` with `nil` does the same. The SDL2 port stops and starts the text input of SDL for it. By
reading, `SDL_ClearComposition` does nothing on X11. Not tested with a real input method.

Another way is a class of its own for these presses, which no pane handles. Then nobody has to ask for them.
But every character typed anywhere would send two events more, a program that reads events itself would meet
a class it does not know, and a terminal would have to handle two classes for one keyboard.

### The case, with this

The pane of the question answers true. A press of `y` without the mark starts the second. A release of `y`,
the loss of the keyboard (`note-input-focus-changed`) or a hidden window ends it. The text that follows the
press tells whether the key is `y` in the layout of the user. A press that is marked neither starts nor ends
anything, so a key that was already down when the question appeared does not answer it. On Wayland the pane
has to leave out presses for a moment after the keyboard has come to its window, as the first one can be old.

## Steps

| Step | Work | Test |
|---|---|---|
| 1 | Measure the time stamps on CLX, and look for the XKB request in the library | none |
| 2 | The rule in the contract, and the mend for CLX | replay with a held key on both, where the replay turns repeat on; planted: a release before each press |
| 3 | The mark | law on the scripted port: random presses, repeats, releases and changes of the keyboard; without a mark of the port it is true exactly for a second press without a release or a change between, with one it is that mark; planted: the first press marked, a key remembered after the keyboard left, the reckoning put before the mark of the port |
| 4 | Presses beside text | replay on SDL2: a pane that asks gets press, repeats, release and text, a pane beside it only text, a text field each character once; the same with a Russian, a German and a French layout; planted in the replay's program: a field that asks |

Steps 2 and 3 are one piece, step 4 is another.

## Keyboard layouts

Measured on Xvfb with `setxkbmap`, one key at a time, by its place on a US keyboard. SDL2 is given without
text input, where a program has only the press.

| Layout, key | It types | CLX: name, character | SDL2: name, character |
|---|---|---|---|
| Russian, `y` | U+043D | `CYRILLIC-en`, none | `Y`, `y` |
| Russian, `[` | U+0445 | `CYRILLIC-ha`, none | `[`, `[` |
| German, `y` | `z` | `z`, `z` | `Z`, `z` |
| German, `[` | U+00FC | `u-DIAERESIS`, U+00FC | U+00DC, none |
| German, `-` | U+00DF | `SSHARP`, U+00DF | U+00DF, none |
| French, `q` | `a` | `a`, `a` | `A`, `a` |
| French, `1` | `&` | `&`, `&` | `1`, `1` |

- **CLX** names the key by what it types. The character is right or missing, never another one. For Russian
  letters it is missing. The third level (AltGr) is not applied: German AltGr+q gives `q`, not `@`.
- **SDL2** without text input gives the character of another key for Russian letters and for French digits,
  and none for U+00FC and U+00DF.
- **SDL2 with text input** gave the right text in each of these cases, also `@` for German AltGr+q. The keys
  for U+00FC and U+00DF came as a press without a character and as text, today already.

## Time stamps on CLX

In all the repeats of the measurement, the release and the press of a repeat had the same time stamp.

## Open

1. The character of a press on SDL2 without text input. Proposal: none if the key does not type it. How SDL
   can tell that has to be looked up.
