# Ovals and item lists against Genera

Branch `w/oval`, from next `a773ec53`. Not pushed.

## Note for applications

- `draw-oval` and `draw-oval*` draw shorter ovals: the x radius is half of the whole width, and
  the y radius half of the whole height. Before, the round ends came on top of that. Who calls
  them with two different radii gets another picture; who had made the radii smaller to make up
  for it must stop doing so. With equal radii the result is a circle.
- Borders of shape `:oval` are as before.
- `formatting-item-list` and `format-items` take `:equalize-column-widths`.

## Ovals

- An oval at 50, 50 with the radii 30 and 10 went from 10 to 90. It goes from 20 to 80 now, as in
  Franz; Genera records 20 to 82 and paints 22 to 80. The specification draws a rectangle and
  replaces its two short sides with arcs (graphics.tex:649-652). Genera's answers are in
  `Tests/properties/drawing/genera/oval.expected`.
- In the tree only the `:oval` border draws ovals, besides `Examples/drawing-tests.lisp`. No
  label or gadget does. The border makes its oval longer by the round ends, as Franz does, so
  that they do not cover what it surrounds.
- **Not followed: the size of Genera's border.** It does not add the round ends: around a
  rectangle from 60 to 120 its record goes from 57 to 125.

## Item lists

- **`:equalize-column-widths`** gives all columns the width of the widest cell. The Franz copy of
  the specification describes it for item lists (table-formatting.tex:304-306), but does not name
  it in the arguments, and Franz does not implement it. Genera 8.5, CLIM 72.0, refuses it: "not a
  valid keyword" (`Tests/properties/formatting/genera/equal-items.lisp`). It is false by default.
  `:max-width` then counts the columns that fit with that width.
- **Not followed: `:max-width`.** Genera and Franz put all items in one row if they fit.
  Otherwise they take every column to be as wide as the widest item. We use the real widths of
  the columns and can fit more of them: items 20 to 30 wide in 110 give three columns here and
  two there. The specification asks only that the list is not wider than `:max-width`.
- **Not followed: `:row-wise nil`.** Genera takes the widths of the columns from the wrong items,
  so items can overlap: in `two-rows-down` of `Tests/properties/formatting/genera/items.expected`
  an item ends at 20 and the next column begins at 16. Franz does not do that.

