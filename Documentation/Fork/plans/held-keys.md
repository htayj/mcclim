# Held keys, and keys beside text

A proposal. Nothing here is built. It has three parts: a rule for what a port sends while a key is held, a
mark on repeated presses, and presses and releases of keys that also give text. The mark and the last part
are extensions of this fork. The rule is point 5 of [silica-contract.md](../reports/silica-contract.md).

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

SDL2 does this for every key that comes as a press. CLX has to drop the release before a repeated press.
Two ways:

- Ask the X server for it. The XKB extension has a setting for this, *detectable auto-repeat*, for one
  client. Whether our CLX library can make this request has to be looked up.
- Keep a release back until the next event is read. If that is a press of the same key with the same time
  stamp, drop the release. That the time stamps are equal has to be measured first.

The first is better, because it needs no guess. What can break: a program on CLX that takes each release for
the end of a key gets fewer of them, which is what it wanted.

## 2. The mark on a repeated press

`keyboard-event-repeat-p event`, exported from `CLIM-EXTENSIONS`. True for a press that the server repeats,
false for everything else.

With the rule above the core can tell this by itself for every port: a press of a key that is already down.
SDL's own mark is then only a check. This is better than a mark that stays false on CLX, so the mark should
come after the rule and not before it.

The core forgets which keys are down when the keyboard leaves the window. The first press after that counts as
new, although the key may have been held all the time.

## 3. Presses and releases beside text

`sheet-wants-key-events-p sheet`, a generic function exported from `CLIM-EXTENSIONS`. The default is false,
and then nothing changes. A pane that answers true gets, while text input is on,

- each press and each release of every key, as `key-press-event` and `key-release-event`, with the mark, and
- the text as well, as `window-ime-commit-event`.

Such a pane must take its text only from the text events. A press of `d` has the character `d` too, and a
pane that uses both inserts it twice. So standard streams, text fields and editors never answer true.

An input method can take a press for itself. Then there is text and no press, so a program must not wait for
a press that belongs to a text.

Another way is a class of its own for these presses, which no pane handles. Then nobody has to ask for them.
But every character typed anywhere would send two events more, a program that reads events itself would meet
a class it does not know, and a terminal would have to handle two classes for one keyboard.

### The case, with this

The pane of the question answers true. A press of `y` without the mark starts the second. A release of `y`,
the loss of the keyboard (`note-input-focus-changed`) or a hidden window ends it. Text is ignored. A press
that is marked neither starts nor ends anything, so a key that was already down when the question appeared
does not answer it, as long as the window had the keyboard before.

## Steps

| Step | Work | Test |
|---|---|---|
| 1 | Measure the time stamps on CLX, and look for the XKB request in the library | none |
| 2 | The rule in the contract, and the mend for CLX | replay with a held key on both, where the replay turns repeat on; planted: a release before each press |
| 3 | The mark | law on the scripted port: random presses, repeats, releases and changes of the keyboard; the mark is true exactly for a second press without a release or a change between; planted: the first press marked, a key remembered after the keyboard left |
| 4 | Presses beside text | replay on SDL2: a pane that asks gets press, repeats, release and text, a pane beside it only text, a text field each character once; planted in the replay's program: a field that asks |

Steps 2 and 3 are one piece, step 4 is another.

## To decide

1. The rule as it stands above? Proposal: yes.
2. The names `keyboard-event-repeat-p` and `sheet-wants-key-events-p`? Proposal: yes.
3. The ordinary event classes for step 4 and not classes of their own? Proposal: the ordinary ones.
