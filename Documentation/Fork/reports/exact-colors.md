# Colors keep their components

Branch `w/exact-colors`, from next `6a46e48a`. Not pushed.

## Note for applications

`(eq (make-rgb-color 1 0 0) +red+)` was true in McCLIM and is false now, as in CLIM on
Genera. `make-rgb-color`, `make-gray-color` and `make-ihs-color` make a new color each time.
Compare colors with `clime:design-equalp`, or compare the values of `color-rgb`. This also
holds for `case`, `member`, `assoc`, and hash tables whose test is not on the components.
A color that is the cache value of `updating-output` needs
`:cache-test #'clime:design-equalp`, or its output is made again at each redisplay.
`design-equalp` is exported from `CLIM-EXTENSIONS`.

## What was wrong

- `make-rgb-color` looked for a color by its components rounded to 8 bits. After
  `(make-gray-color 1/2)`, `(make-gray-color 128/255)` returned the color 1/2. The table was
  weak, so this depended on the garbage collector and on what had run before.
- `make-named-color` gave an unnamed color that was in use a name, and gave the second of
  two names for one color the first name.
- Two processes could get two objects for one color.
- The renderer truncated components to pixel levels. Everything else rounds.

Genera 8.5, CLIM 72.0: equal colors are not EQ, EQUAL or EQUALP, for the four functions
that make colors and opacities, and `+red+` is not EQ to `(make-rgb-color 1 0 0)`.

## What it is now

- `make-rgb-color` has no table. A call takes 20 to 63 ns, before 110 to 210 ns.
- Named colors are in a shared table by name and exact components, for literals in compiled
  files. The names that the program uses bound it. Adding takes a lock, a lookup does not.
- `climi::color-octet` is the one rule: the nearest of 256 levels.
- CLX computes the pixel from the masks of the visual if the screen is true color, and asks
  the server nothing. Two processes need no protection for that. Other screens have a table
  by the three levels; it is a shared table, so adding to it takes its lock. Such a screen
  has few colors: with 8 bits the server refuses more, before this change too.
- A screen with 10 bits for each component shows steps of 8 bits.

## Who compared colors by object

| Where | Now |
|---|---|
| `color-table` of CLX: hash table by object, never emptied | by levels, and unused on true color screens |
| Palettes: `pushnew` and `remove` | `design-equalp` |
| Faces of Drei: `equal` on inks | `design-equalp` |
| Gadget views of dialogs: `equal` on initargs such as `:background`, so a view made at each redisplay was a new one | `design-equalp` for designs |
| Two checks in `Tests/ledger/bitmap-files.lisp`, three properties in `drawing` | `design-equalp`, or one object |
| `Examples/logic-cube.lisp`: `eql` | no change, all colors come from one list |
| `design-cache` of CLX, resources of SVG | no change, they hold patterns and regions |
| Output records, `with-drawing-options` | no change, they use `design-equalp` already |
| Methods on `+foreground-ink+`, `+background-ink+`, `+flipping-ink+` | no change, not colors from `make-rgb-color` |

Searched: EQ, EQL, EQUAL, CASE, MEMBER, ASSOC, FIND, REMOVE, PUSHNEW and hash tables on
colors and inks, in Applications, Examples, Backends, Extensions, Libraries, Silex and
Toolkits. Opacities were never shared. Two equal translucent inks are still unequal for
`design-equalp`, as before.

## Measured

| | Before | After |
|---|---|---|
| Redisplay of 8000 records, constant inks, median | 955 to 979 ms | 924 to 931 ms |
| The same, new inks for each draw | 961 to 975 ms | 920 to 978 ms |
| `design-equalp`, same object | 5 to 8 ns | 7 to 8 ns |
| `design-equalp`, equal new object | the same object | 60 ns, no consing |
| `argb32-from-ink` | 69 to 77 ns | 83 to 92 ns |
| Requests to X for 1000 points, one ink | 1 | 1 |
| The same, an equal new ink for each point | 1 | 1 |
| The same, 1000 different inks | 760 | 512 |
| Entries in the table of CLX after that | 511 | 0 |

The pixels that CLX computes are those that the server allocates, for 256 grays.

The picture that XRender uses for text and translucent inks, read back from the server:

| Ink | Before | After |
|---|---|---|
| gray 1/2 | 7F | 80 |
| white, opacity 1/2, premultiplied | 7F | 80 |
| gray 1/2, opacity 1/2, premultiplied | 3F, opacity 7F | 40, opacity 80 |
| gray 1/3, 0.45, 0.7451, white, red | the same | the same |

Before, `(make-gray-color 0.45)` returned the color 0.451, a constant of CLIM.

## Pictures that move by one level

Nearly all in the renderer. Truncation made each of these one level too dark in one or more
components; CLX painted them right before, so the two now agree.

- 512 of the 752 constants of CLIM, listed at the end.
- Three of the default grays of gadgets: 0.45, 0.65 and 0.92. 0.75 stays.
- Other components that are not a whole number of levels, and opacities, such as 1/2.
- With XRender: text and translucent inks whose level is exactly halfway, such as 1/2. None
  of the 752 constants is.
- Components of the form n/255 do not move, so images that are read from files stay.

No picture is stored in the tree, so there is none to accept anew.

## Tests

- `drawing.color.components-are-kept` was a known failure and is a normal property, with a
  pin that holds one color while it makes the other. The case of seed 675 is a pin for 1/2.
- The drawing properties accepted a pixel one level away from the color. They do not now.
- Planted: `drawing.close-colors-are-one-object`, `drawing.pixels-are-truncated`,
  `threads.named-colors-are-not-shared`. The gray of the palette is 1/2, halfway between two
  levels, so that random trials find truncation too: they do with the three seeds tried.
- Unit tests: close colors, names, color literals in a compiled file, rounding.

## Checked

`scripts/test`: PASS, 87 warnings as the baseline. Properties `drawing` and `threads`, normal
and planted: PASS. `scripts/lint`: PASS. Replays: 9 cases on CLX and 8 on SDL2 that have to do
with colors or pixels, PASS. 72 of 75 systems load, over older build output that ASDF
rebuilt; the other three are `mcclim-bezier`, as before. Not run: the other suites, all replays,
parity, FreeType.

## The constants that move in the renderer

alice-blue aliceblue antique-white antiquewhite antiquewhite1 antiquewhite2
antiquewhite3 antiquewhite4 aquamarine aquamarine1 aquamarine2 aquamarine3 aquamarine4
azure2 azure3 azure4 beige bisque bisque1 bisque2 bisque3 bisque4 blanched-almond
blanchedalmond blue-violet blue2 blue3 blueviolet brown brown2 brown3 burlywood
burlywood1 burlywood2 burlywood3 burlywood4 cadet-blue cadetblue cadetblue2 cadetblue3
chartreuse chartreuse1 chartreuse2 chartreuse3 chocolate chocolate1 chocolate2
chocolate3 chocolate4 coral coral2 coral3 coral4 cornflower-blue cornflowerblue cornsilk
cornsilk1 cornsilk2 cornsilk3 cornsilk4 cyan2 cyan3 dark-goldenrod dark-gray dark-grey
dark-khaki dark-olive-green dark-orange dark-salmon dark-slate-blue dark-slate-gray
dark-slate-grey dark-turquoise darkgoldenrod darkgoldenrod1 darkgoldenrod2
darkgoldenrod3 darkgray darkgrey darkkhaki darkolivegreen darkolivegreen1
darkolivegreen2 darkolivegreen3 darkolivegreen4 darkorange darkorange1 darkorange2
darkorange3 darkorchid1 darkorchid2 darkorchid3 darkorchid4 darksalmon darkseagreen2
darkseagreen3 darkslateblue darkslategray darkslategray2 darkslategray3 darkslategrey
darkturquoise deep-pink deep-sky-blue deeppink deeppink1 deeppink2 deeppink3 deeppink4
deepskyblue deepskyblue1 deepskyblue2 deepskyblue3 deepskyblue4 dodger-blue dodgerblue
dodgerblue1 dodgerblue2 dodgerblue3 dodgerblue4 firebrick firebrick1 firebrick2
firebrick3 forest-green forestgreen gainsboro ghost-white ghostwhite gold gold1 gold2
gold3 gold4 goldenrod goldenrod2 goldenrod3 goldenrod4 gray11 gray13 gray15 gray17
gray19 gray2 gray22 gray24 gray26 gray28 gray31 gray33 gray35 gray37 gray39 gray4 gray42
gray44 gray46 gray48 gray50 gray51 gray53 gray55 gray57 gray59 gray6 gray62 gray64
gray66 gray68 gray71 gray73 gray75 gray77 gray79 gray8 gray82 gray84 gray86 gray88
gray90 gray91 gray93 gray95 gray97 gray99 green-yellow green2 green3 greenyellow grey11
grey13 grey15 grey17 grey19 grey2 grey22 grey24 grey26 grey28 grey31 grey33 grey35
grey37 grey39 grey4 grey42 grey44 grey46 grey48 grey50 grey51 grey53 grey55 grey57
grey59 grey6 grey62 grey64 grey66 grey68 grey71 grey73 grey75 grey77 grey79 grey8 grey82
grey84 grey86 grey88 grey90 grey91 grey93 grey95 grey97 grey99 honeydew2 honeydew3
honeydew4 hotpink2 hotpink3 hotpink4 indian-red indianred indianred2 indianred3 ivory2
ivory3 ivory4 khaki khaki1 khaki2 khaki3 lavenderblush2 lavenderblush3 lavenderblush4
lawn-green lawngreen lemon-chiffon lemonchiffon lemonchiffon1 lemonchiffon2
lemonchiffon3 lemonchiffon4 light-blue light-cyan light-goldenrod light-goldenrod-yellow
light-green light-pink light-salmon light-sea-green light-sky-blue light-slate-blue
light-slate-gray light-slate-grey light-steel-blue light-yellow lightblue lightblue1
lightblue2 lightblue3 lightblue4 lightcyan lightcyan1 lightcyan2 lightcyan3 lightcyan4
lightgoldenrod lightgoldenrod2 lightgoldenrod3 lightgoldenrod4 lightgoldenrodyellow
lightgreen lightpink lightpink2 lightpink3 lightpink4 lightsalmon lightsalmon1
lightsalmon2 lightsalmon3 lightsalmon4 lightseagreen lightskyblue lightskyblue2
lightskyblue3 lightslateblue lightslategray lightslategrey lightsteelblue
lightsteelblue2 lightsteelblue3 lightyellow lightyellow1 lightyellow2 lightyellow3
lightyellow4 lime-green limegreen magenta2 magenta3 maroon maroon1 maroon2 maroon3
maroon4 medium-aquamarine medium-blue medium-orchid medium-purple medium-sea-green
medium-slate-blue medium-spring-green medium-turquoise mediumaquamarine mediumblue
mediumorchid mediumorchid1 mediumorchid2 mediumorchid3 mediumorchid4 mediumpurple
mediumpurple1 mediumpurple2 mediumpurple3 mediumpurple4 mediumseagreen mediumslateblue
mediumspringgreen mediumturquoise midnight-blue midnightblue misty-rose mistyrose
mistyrose1 mistyrose2 mistyrose3 moccasin navajo-white navajowhite navajowhite1
navajowhite2 navajowhite3 navajowhite4 olive-drab olivedrab olivedrab1 olivedrab2
olivedrab3 olivedrab4 orange2 orange3 orange4 orangered2 orangered3 orchid orchid1
orchid2 orchid3 orchid4 pale-goldenrod pale-green pale-turquoise pale-violet-red
palegoldenrod palegreen palegreen1 palegreen2 palegreen3 palegreen4 paleturquoise
paleturquoise1 paleturquoise2 paleturquoise3 palevioletred palevioletred1 palevioletred2
palevioletred3 palevioletred4 peach-puff peachpuff peachpuff1 peachpuff2 peachpuff3 peru
pink pink1 pink2 pink3 pink4 plum1 plum2 plum3 powder-blue powderblue purple1 purple2
purple3 purple4 red2 red3 rosybrown2 rosybrown3 royal-blue royalblue royalblue1
royalblue2 royalblue3 royalblue4 saddle-brown saddlebrown salmon1 salmon2 salmon3
salmon4 sandy-brown sandybrown seagreen1 seagreen2 seagreen3 seashell seashell1
seashell2 seashell3 seashell4 sienna1 sienna2 sienna3 sienna4 sky-blue skyblue skyblue1
skyblue2 skyblue3 skyblue4 slate-blue slate-gray slate-grey slateblue slateblue1
slateblue2 slateblue3 slateblue4 slategray slategray2 slategray3 slategray4 slategrey
snow2 snow3 spring-green springgreen springgreen1 springgreen2 springgreen3 steel-blue
steelblue steelblue1 steelblue2 steelblue3 tan tan1 tan2 tan3 tan4 thistle thistle2
thistle3 tomato tomato1 tomato2 tomato3 tomato4 turquoise turquoise2 turquoise3 violet
violet-red violetred violetred1 violetred2 violetred3 violetred4 wheat1 wheat2 wheat3
wheat4 yellow-green yellow2 yellow3 yellowgreen

## Gray 1/2 in documents

A PDF or PostScript file contains the level itself, `0.5 0.5 0.5 rg` or `0.500 0.500 0.500
setrgbcolor`. On a device with 8 bits that is 127.5. Ghostscript makes 127 of it, the renderer and
rsvg make 128. The properties that compare a document with the drawing therefore allow one level
in what Ghostscript painted with an ink. The background, SVG and the renderer must agree exactly.
