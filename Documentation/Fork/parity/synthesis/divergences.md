# Divergences that the mechanical ledger does not show

Written by `Tools/parity/divergences.py`; do not edit. The ledger
(`../mechanical/`) compares the fork and Franz CLIM 2 with the specification. It
does not compare them with CLIM 72.0 on Genera. This file does, symbol by symbol.

Only names and argument lists are compared. An argument list says what a call may
contain, not what it does. The groups of behaviour differences the tests accept are in
`Tests/parity/genera/known-gaps.lisp`. The reading of these lists is in
`../../reports/cart-franz.md`.

*Franz* tells how Franz CLIM 2 stands to the Genera symbol. "takes the Genera calls"
means that its argument list allows every call the Genera list allows. "absent"
means that Franz does not export the name; for a setf function, that none was found.

## A. Calls of Genera that the fork rejects (57)

The column *Spec* is the status the ledger gives the fork against the specification.

| Name | Spec | What the fork does not take | Franz | Genera | Fork |
| --- | --- | --- | --- | --- | --- |
| `(setf frame-properties)` | conforms | requires 3 arguments, Genera 2 | takes the Genera calls | `(new-value standard-application-frame)` | `(value frame property)` |
| `(setf port-properties)` | conforms | requires 3 arguments, Genera 2 | takes the Genera calls | `(properties port)` | `(property port indicator)` |
| `(setf text-style-mapping)` | conforms | accepts at most 4 positional arguments, Genera 5 | takes the Genera calls | `(mapping port style &optional character-set window)` | `(mapping port text-style &optional character-set)` |
| `accept-1` | conforms | rejects other keywords; keywords not accepted: present-p | takes the Genera calls | `(stream type &key (view (stream-default-view stream)) (default nil default-supplied-p) (default-type type) ((:history history-type) type) (insert-default nil) (replace-input t replace-supplied-p) (prompt t) (present-p nil) (query-identifier nil) (activation-gestures nil activation-gestures-p) (additional-activation-gestures nil) (delimiter-gestures nil delimiter-gestures-p) (additional-delimiter-gestures nil) (active-p t) &allow-other-keys)` | `(stream type &rest rest &key view default default-type display-default provide-default insert-default replace-input history active-p prompt prompt-mode query-identifier activation-gestures additional-activation-gestures delimiter-gestures additional-delimiter-gestures)` |
| `accept-present-default` | conforms | keywords not accepted: active-p prompt | takes the Genera calls | `(presentation-type stream view default default-supplied-p present-p query-identifier &key (prompt t) (active-p t))` | `(ptype stream view default default-supplied-p present-p query-identifier)` |
| `accept-values-command-button` | conforms | requires 2 arguments, Genera 1; in nested list: limits &rest to named keywords: cache-test cache-value documentation query-identifier resynchronize | differs: requires 2 arguments, Genera 1 | `(((&optional stream &key documentation query-identifier (cache-value t) (cache-test (function eql)) view resynchronize) prompt &body body))` | `((&optional stream &rest rest &key documentation query-identifier cache-value cache-test resynchronize) prompt &rest rest)` |
| `accept` | conforms | keywords not accepted: present-p | takes the Genera calls | `(type &rest accept-args &key (stream *standard-input*) (view (stream-default-view stream)) (default nil default-supplied-p) (default-type type) (history type) (provide-default nil) (prompt t) (prompt-mode (quote :normal)) (display-default prompt) (query-identifier nil) (activation-gestures nil) (additional-activation-gestures nil) (delimiter-gestures nil) (additional-delimiter-gestures nil) (insert-default nil) (replace-input t) (present-p nil) (active-p t))` | `(type &rest rest &key stream view default default-type provide-default insert-default replace-input history active-p prompt prompt-mode display-default query-identifier activation-gestures additional-activation-gestures delimiter-gestures additional-delimiter-gestures)` |
| `add-menu-item-to-command-table` | conforms | keywords not accepted: mnemonic | takes the Genera calls | `(command-table string type value &key documentation (after (quote :end)) keystroke mnemonic text-style (errorp t))` | `(command-table string type value &rest rest &key documentation after keystroke text-style errorp)` |
| `adjust-multiple-columns` | conforms | accepts at most 2 positional arguments, Genera 4 | takes the Genera calls | `(table stream &optional n-columns x-spacing)` | `(table-record stream)` |
| `atomic-decf` | conforms | accepts at most 1 positional arguments, Genera 2 | takes the Genera calls | `(reference &optional (delta 1))` | `(reference)` |
| `atomic-incf` | conforms | accepts at most 1 positional arguments, Genera 2 | takes the Genera calls | `(reference &optional (delta 1))` | `(reference)` |
| `bounding-rectangle` | conforms | accepts at most 1 positional arguments, Genera 2 | takes the Genera calls | `(region &optional reuse-rectangle)` | `(region)` |
| `cache-output-record` | conforms | accepts at most 3 positional arguments, Genera 4 | takes the Genera calls | `(output-record child uid id-test)` | `(record child unique-id)` |
| `command-enabled` | conforms | accepts at most 2 positional arguments, Genera 3 | differs: accepts at most 2 positional arguments, Genera 3 | `(command-name frame &optional command-table)` | `(command-name frame)` |
| `command-line-read-remaining-arguments-for-partial-command` | conforms | keywords not accepted: for-accelerator | takes the Genera calls | `(partial-command command-table stream start-location &key for-accelerator)` | `(command-table stream partial-command start-position)` |
| `coordinate` | conforms | accepts at most 1 positional arguments, Genera 2 | takes the Genera calls | `(x &optional (round-direction (quote round)))` | `(n)` |
| `copy-area` | conforms | accepts at most 7 positional arguments, Genera 8 | takes the Genera calls | `(medium from-x from-y width height to-x to-y &optional function)` | `(medium src-x src-y width height dst-x dst-y)` |
| `copy-from-pixmap` | conforms | accepts at most 8 positional arguments, Genera 9 | takes the Genera calls | `(pixmap pixmap-x pixmap-y width height medium medium-x medium-y &optional (function boole-1))` | `(pixmap src-x src-y width height destination dst-x dst-y)` |
| `copy-to-pixmap` | conforms | accepts at most 8 positional arguments, Genera 9 | takes the Genera calls | `(medium medium-x medium-y width height &optional pixmap (pixmap-x 0) (pixmap-y 0) (function boole-1))` | `(source src-x src-y width height &optional pixmap dst-x dst-y)` |
| `deallocate-resource` | conforms | accepts at most 2 positional arguments, Genera 3 | takes the Genera calls | `(name object &optional allocation-key)` | `(name object)` |
| `define-drag-and-drop-translator` | extended | in nested list: keywords not accepted: pointer-cursor | takes the Genera calls | `(name (from-type to-type destination-type command-table &key (gesture (quote :select)) tester documentation (menu t) priority feedback highlighting pointer-cursor) arglist &body body)` | `(name (from-type to-type destination-type command-table &rest rest &key gesture tester destination-tester documentation pointer-documentation menu priority feedback highlighting finish-on-release multiple-window) arglist &rest rest)` |
| `define-presentation-to-command-translator` | conforms | in nested list: keywords not accepted: maintain-history | takes the Genera calls | `(name (from-type command-name command-table &key (gesture (quote :select)) tester documentation pointer-documentation (menu t) priority (echo t) (maintain-history t)) arglist &body body)` | `(name (from-type command-name command-table &key gesture tester documentation pointer-documentation menu priority echo) arglist &rest rest)` |
| `display-command-menu` | conforms | rejects other keywords | takes the Genera calls | `(frame stream &rest keys &key command-table max-width max-height &allow-other-keys)` | `(frame stream &key command-table initial-spacing row-wise max-width max-height n-rows n-columns cell-align-x cell-align-y)` |
| `erase-output-record` | conforms | accepts at most 3 positional arguments, Genera 5 | differs: accepts at most 3 positional arguments, Genera 5 | `(record stream &optional errorp x-offset y-offset)` | `(record stream &optional errorp)` |
| `event-matches-gesture-name-p` | conforms | accepts at most 2 positional arguments, Genera 3 | takes the Genera calls | `(event gesture-name &optional port)` | `(event gesture-name)` |
| `filling-output` | extended | in nested list: requires 1 arguments, Genera 0 | takes the Genera calls | `((&optional stream &rest keys &key (fill-width (quote (80 :character))) (break-characters (quote ((:char 32)))) after-line-break after-line-break-initially) &body body)` | `((stream &rest rest &key fill-width break-characters after-line-break after-line-break-composed after-line-break-initially after-line-break-subsequent) &rest rest)` |
| `find-pane-named` | conforms | accepts at most 2 positional arguments, Genera 3 | takes the Genera calls | `(frame pane-name &optional errorp)` | `(frame pane-name)` |
| `frame-properties` | conforms | requires 2 arguments, Genera 1 | takes the Genera calls | `(standard-application-frame)` | `(frame property)` |
| `highlight-presentation` | conforms | accepts at most 3 positional arguments, Genera 4 | takes the Genera calls | `(record presentation-type stream state)` | `(record stream state)` |
| `invoke-with-text-style` | conforms | accepts at most 3 positional arguments, Genera 4 | takes the Genera calls | `(medium style continuation original-stream)` | `(medium cont text-style)` |
| `lookup-keystroke-command-item` | conforms | keywords not accepted: numeric-argument | takes the Genera calls | `(keystroke command-table &key (test (function keyboard-event-matches-gesture-name-p)) (numeric-argument 1))` | `(gesture command-table &key test numeric-arg)` |
| `menu-choose-from-drawer` | conforms | keywords not accepted: leave-menu-visible menu-type | takes the Genera calls | `(menu presentation-type drawer &key x-position y-position cache unique-id (id-test (function equal)) (cache-value t) (cache-test (function eql)) leave-menu-visible (default-presentation nil) pointer-documentation menu-type)` | `(menu presentation-type drawer &key x-position y-position cache unique-id id-test cache-value cache-test default-presentation pointer-documentation)` |
| `menu-command-parser` | conforms | keywords not accepted: timeout | takes the Genera calls | `(command-table stream &key timeout)` | `(command-table stream)` |
| `menu-read-remaining-arguments-for-partial-command` | conforms | keywords not accepted: for-accelerator | takes the Genera calls | `(partial-command command-table stream start-location &key for-accelerator)` | `(command-table stream partial-command start-position)` |
| `note-sheet-region-changed` | conforms | keywords not accepted: port-did-it | takes the Genera calls | `(sheet &key port-did-it)` | `(sheet)` |
| `note-sheet-transformation-changed` | conforms | keywords not accepted: port-did-it | takes the Genera calls | `(sheet &key port-did-it)` | `(sheet)` |
| `notify-user` | conforms | limits &rest to named keywords: associated-window documentation exit-boxes name style text-style title | takes the Genera calls | `(frame message &rest options)` | `(frame message &key associated-window title documentation exit-boxes name style text-style)` |
| `pointer-input-rectangle` | no | rejects other keywords | takes the Genera calls | `(&rest options &key rectangle (stream *standard-input*) (pointer (port-pointer (port stream))) multiple-window (finish-on-release *rubber-band-finish-on-release*) &allow-other-keys)` | `(&rest rest &key stream pointer multiple-window rectangle finish-on-release draw-on-exit)` |
| `port-properties` | conforms | requires 2 arguments, Genera 1 | takes the Genera calls | `(port)` | `(port indicator)` |
| `present` | conforms | rejects other keywords; keywords not accepted: prompt query-identifier | takes the Genera calls | `(object &optional (presentation-type (presentation-type-of object)) &rest present-args &key (stream *standard-output*) (view (stream-default-view stream)) (modifier nil) (acceptably nil) (for-context-type presentation-type) (single-box nil) (allow-sensitive-inferiors *allow-sensitive-inferiors*) (sensitive *allow-sensitive-inferiors*) prompt query-identifier (record-type (quote standard-presentation)) &allow-other-keys)` | `(object &optional type &rest rest &key stream for-context-type view modifier acceptably single-box sensitive allow-sensitive-inferiors record-type)` |
| `presentation-refined-position-test` | conforms | requires 7 arguments, Genera 4 | takes the Genera calls | `(record presentation-type x y)` | `(type-key parameters options type record x y)` |
| `presentation-type-specifier-p` | conforms | accepts at most 1 positional arguments, Genera 2 | takes the Genera calls | `(object &optional environment)` | `(object)` |
| `propagate-output-record-changes-p` | conforms | requires 5 arguments, Genera 3 | takes the Genera calls | `(record child mode &optional old-child-position old-child-extent)` | `(record child mode old-position old-bounding-rectangle)` |
| `queue-rescan` | conforms | accepts at most 1 positional arguments, Genera 2 | takes the Genera calls | `(istream &optional rescan-type)` | `(stream)` |
| `read-token` | conforms | keywords not accepted: timeout | takes the Genera calls | `(stream &key input-wait-handler pointer-button-press-handler click-only timeout)` | `(stream &key input-wait-handler pointer-button-press-handler click-only)` |
| `stream-character-width` | conforms | accepts at most 2 positional arguments, Genera 3 | takes the Genera calls | `(stream character &optional text-style)` | `(stream character &key text-style)` |
| `stream-close-text-output-record` | conforms | accepts at most 1 positional arguments, Genera 2 | takes the Genera calls | `(stream &optional wrapped)` | `(stream)` |
| `stream-line-height` | conforms | accepts at most 1 positional arguments, Genera 2 | takes the Genera calls | `(stream &optional text-style)` | `(stream &key text-style)` |
| `stream-pointer-position` | conforms | keywords not accepted: timeout | takes the Genera calls | `(stream &key timeout pointer)` | `(stream &key pointer)` |
| `stream-text-output-record` | conforms | requires 2 arguments, Genera 1 | takes the Genera calls | `(stream)` | `(stream text-style)` |
| `text-style-mapping` | conforms | accepts at most 3 positional arguments, Genera 4 | takes the Genera calls | `(port style &optional character-set window)` | `(port text-style &optional character-set)` |
| `tracking-pointer` | conforms | in nested list: requires 1 arguments, Genera 0 | takes the Genera calls | `((&optional stream &key pointer multiple-window transformp (context-type t) (highlight nil highlight-p)) &body clauses)` | `((sheet &rest rest &key pointer multiple-window transformp context-type highlight) &rest rest)` |
| `with-first-quadrant-coordinates` | conforms | in nested list: requires 1 arguments, Genera 0 | takes the Genera calls | `((&optional stream x y) &body body)` | `((stream &optional x y) &rest rest)` |
| `with-input-editing` | conforms | in nested list: keywords not accepted: scroll-after-motion-commands | differs: in nested list: keywords not accepted: scroll-after-motion-commands | `((&optional stream &key input-sensitizer initial-contents (class (quote (quote standard-input-editing-stream))) scroll-after-motion-commands) &body body)` | `((&optional stream &rest rest &key input-sensitizer initial-contents class) &rest rest)` |
| `with-local-coordinates` | conforms | in nested list: requires 1 arguments, Genera 0 | takes the Genera calls | `((&optional stream x y) &body body)` | `((stream &optional x y) &rest rest)` |
| `with-look-and-feel-realization` | conforms | in nested list: requires 2 arguments, Genera 0 | takes the Genera calls | `((&optional frame-manager frame) &body forms)` | `((frame-manager frame) &rest rest)` |
| `with-pointer-grabbed` | no | in nested list: requires 2 arguments, Genera 1; in nested list: limits &rest to named keywords: multiple-window pointer | takes the Genera calls | `((sheet &rest options) &body body)` | `((port sheet &rest rest &key pointer multiple-window) &rest rest)` |

## B. Names of `CLIM` and `CLIM-SYS` that the fork does not export (190)

*Ledger* says whether the ledger lists the name among the Franz extensions.

| Name | Spec | Ledger | Franz | Genera |
| --- | --- | --- | --- | --- |
| `*activity*` | no | Franz extension | defined |  |
| `*asynchronous-abort-gestures*` | no | Franz extension | defined |  |
| `*current-progress-note*` | no | Franz extension | defined |  |
| `*default-generation-separation*` | no | Franz extension | defined |  |
| `*default-within-generation-separation*` | no | Franz extension | defined |  |
| `*kill-ring*` | no | not listed | absent |  |
| `*x11-bitmap-search-path*` | no | not listed | absent |  |
| `accept-method` | no | Franz extension | takes the Genera calls | `(type-key parameters options type stream view &key default default-type)` |
| `accept-present-default-method` | no | Franz extension | takes the Genera calls | `(type-key parameters options type stream view default default-supplied-p present-p query-identifier &key (prompt t) (active-p t))` |
| `accept-values-command-parser` | no | Franz extension | takes the Genera calls | `(command-name command-table stream partial-command &key own-window)` |
| `activity-frame-window-close` | no | Franz extension | takes the Genera calls | `(frame)` |
| `activity-frame-window-select` | no | Franz extension | takes the Genera calls | `(frame)` |
| `activity-frame` | no | Franz extension | defined |  |
| `activity-quit` | no | Franz extension | takes the Genera calls | `(activity)` |
| `activity` | no | Franz extension | defined |  |
| `add-color-to-palette` | no | not listed | absent | `(palette &rest colors)` |
| `add-watcher` | no | Franz extension | exported, nothing defined | `(port watcher)` |
| `bounding-rectangle-bottom` | no | Franz extension | takes the Genera calls | `(region)` |
| `bounding-rectangle-center*` | no | Franz extension | takes the Genera calls | `(region)` |
| `bounding-rectangle-center` | no | Franz extension | takes the Genera calls | `(region)` |
| `bounding-rectangle-left` | no | Franz extension | takes the Genera calls | `(region)` |
| `bounding-rectangle-right` | no | Franz extension | takes the Genera calls | `(region)` |
| `bounding-rectangle-set-position` | no | Franz extension | takes the Genera calls | `(region x y)` |
| `bounding-rectangle-top` | no | Franz extension | takes the Genera calls | `(region)` |
| `catch-abort-gestures` | no | Franz extension | takes the Genera calls | `((format-string &rest format-args) &body body)` |
| `clim-stream-sheet` | no | Franz extension | defined |  |
| `color-not-found` | no | Franz extension | defined |  |
| `command-menu-enabled` | no | not listed | absent | `(command-table frame)` |
| `contrasting-dash-patterns-limit` | no | Franz extension | takes the Genera calls | `(port)` |
| `convert-from-absolute-to-relative-coordinates` | no | Franz extension | takes the Genera calls | `(stream output-record)` |
| `convert-from-ancestor-to-descendant-coordinates` | no | Franz extension | takes the Genera calls | `(ancestor descendant)` |
| `convert-from-descendant-to-ancestor-coordinates` | no | Franz extension | takes the Genera calls | `(descendant ancestor)` |
| `convert-from-relative-to-absolute-coordinates` | no | Franz extension | takes the Genera calls | `(stream output-record)` |
| `decode-indirect-view` | no | Franz extension | takes the Genera calls | `(type view frame-manager &rest args &key query-identifier read-only)` |
| `define-frame-command` | no | not listed | absent | `(command-table-name name-and-options arguments &body body)` |
| `define-genera-application` | no | not listed | absent | `(frame-name &body keys &key pretty-name select-key left top right bottom (width +fill+ width-p) (height +fill+ height-p) &allow-other-keys)` |
| `define-pane-type` | no | not listed | absent | `(type lambda-list &body body)` |
| `deiconify-frame` | no | not listed | absent | `(frame)` |
| `describe-presentation-type-method` | no | Franz extension | takes the Genera calls | `(type-key parameters options type stream plural-count)` |
| `do-history-elements` | no | Franz extension | takes the Genera calls | `((history element-var index-var &key index offset cutoff-length test) &body body)` |
| `dolist-noting-progress` | no | Franz extension | takes the Genera calls | `((var listform name &optional stream (note-var (quote *current-progress-note*))) &body body)` |
| `dotimes-noting-progress` | no | Franz extension | takes the Genera calls | `((var countform name &optional stream (note-var (quote *current-progress-note*))) &body body)` |
| `draw-bezier-curve*` | no | Franz extension | takes the Genera calls | `(medium position-seq &rest args &key line-style line-thickness line-unit line-dashes line-cap-shape ink clipping-region transformation (filled nil))` |
| `draw-bezier-curve` | no | Franz extension | takes the Genera calls | `(medium points &rest args &key line-style line-thickness line-unit line-dashes line-cap-shape ink clipping-region transformation (filled nil))` |
| `draw-pixmap` | no | Franz extension | takes the Genera calls | `(medium pixmap point &rest args &key ink clipping-region transformation (function boole-1))` |
| `draw-regular-polygon*` | no | Franz extension | takes the Genera calls | `(medium x1 y1 x2 y2 nsides &rest args &key (filled t) (handedness :left) (closed t) line-style line-thickness line-unit line-dashes line-joint-shape line-cap-shape ink clipping-region transformation)` |
| `draw-regular-polygon` | no | Franz extension | takes the Genera calls | `(medium point1 point2 nsides &rest args &key (handedness :left) (closed t) (filled t) line-style line-thickness line-unit line-dashes line-joint-shape line-cap-shape ink clipping-region transformation)` |
| `draw-triangle*` | no | Franz extension | takes the Genera calls | `(medium x1 y1 x2 y2 x3 y3 &rest args &key (filled t) line-style line-thickness line-unit line-dashes line-joint-shape ink clipping-region transformation)` |
| `draw-triangle` | no | Franz extension | takes the Genera calls | `(medium p1 p2 p3 &rest args &key (filled t) line-style line-thickness line-unit line-dashes line-joint-shape ink clipping-region transformation)` |
| `dynamic-color-color` | no | Franz extension | takes the Genera calls | `(dynamic-color)` |
| `execute-command-in-frame` | no | Franz extension | takes the Genera calls | `(frame command &rest initargs)` |
| `find-named-color` | no | Franz extension | takes the Genera calls | `(name palette &key)` |
| `fix-coordinate` | no | Franz extension | takes the Genera calls | `(coord)` |
| `fix-coordinates` | no | Franz extension | takes the Genera calls | `(&body coords)` |
| `frame-activity` | no | Franz extension | takes the Genera calls | `(activity-frame)` |
| `frame-manager-clear-progress-note` | no | Franz extension | takes the Genera calls | `(framem note)` |
| `frame-manager-default-exit-boxes` | no | Franz extension | takes the Genera calls | `(framem)` |
| `frame-manager-dialog-view` | no | Franz extension | takes the Genera calls | `(standard-frame-manager)` |
| `frame-manager-display-help` | no | Franz extension | takes the Genera calls | `(framem frame stream continuation)` |
| `frame-manager-display-pointer-documentation-string` | no | Franz extension | takes the Genera calls | `(framem frame stream string)` |
| `frame-manager-display-pointer-documentation` | no | Franz extension | takes the Genera calls | `(framem frame presentation input-context window x y stream)` |
| `frame-manager-display-progress-note` | no | Franz extension | takes the Genera calls | `(framem note)` |
| `frame-manager-exit-box-labels` | no | Franz extension | takes the Genera calls | `(framem frame view)` |
| `frame-manager-palette` | no | Franz extension | takes the Genera calls | `(standard-frame-manager)` |
| `frame-manager-pointer-documentation-stream` | no | Franz extension | takes the Genera calls | `(framem frame stream)` |
| `frame-manager-select-file` | no | Franz extension | takes the Genera calls | `(framem &rest options &key frame associated-window title documentation exit-boxes name file-search-proc directory-list-label file-list-label)` |
| `frame-palette` | no | Franz extension | takes the Genera calls | `(frame)` |
| `gadget-indicator-type` | no | Franz extension | takes the Genera calls | `(toggle-button)` |
| `graft-pixels-per-point` | no | Franz extension | takes the Genera calls | `(standard-graft)` |
| `hierarchical-menu-choose` | no | Franz extension | differs: keywords not accepted: background foreground | `(items &key (associated-window (frame-top-level-sheet *application-frame*)) text-style foreground background default-item label (scroll-bars :vertical) printer presentation-type x-position y-position (cache nil) (unique-id items) (id-test (function equal)) (cache-value items) (cache-test (function equal)) max-width max-height n-rows n-columns x-spacing y-spacing (row-wise nil) (cell-align-x (quote :left)) (cell-align-y (quote :top)) menu-type)` |
| `highlight-presentation-method` | no | Franz extension | takes the Genera calls | `(type-key parameters options type record stream state)` |
| `history-element` | no | not listed | absent | `(history index &optional fixup-p)` |
| `history-length` | no | not listed | absent | `(history)` |
| `history-maximum-length` | no | not listed | absent | `(basic-history)` |
| `history-top-element` | no | Franz extension | takes the Genera calls | `(history)` |
| `iconify-frame` | no | not listed | absent | `(frame)` |
| `input-editor-buffer` | no | Franz extension | takes the Genera calls | `(input-editing-stream-mixin)` |
| `invoke-accept-values-command-button` | conforms | not listed | takes the Genera calls | `(stream continuation view prompt &key)` |
| `layered-color-color` | no | Franz extension | exported, nothing defined |  |
| `layered-color` | no | Franz extension | takes the Genera calls | `(layered-color-set &rest layers)` |
| `list-pane-mode` | no | Franz extension | takes the Genera calls | `(list-pane)` |
| `make-accept-result` | no | not listed | absent | `(&key display-string unique-id text-style object type)` |
| `make-dynamic-color` | no | Franz extension | takes the Genera calls | `(color)` |
| `make-layered-color-set` | no | Franz extension | takes the Genera calls | `(&rest layers)` |
| `make-noise-string` | no | not listed | absent | `(&key display-string unique-id text-style)` |
| `make-palette` | no | Franz extension | takes the Genera calls | `(port &key)` |
| `make-presentation-history-element` | no | not listed | absent | `(&key (#:object (quote nil)) (#:type (quote nil)) (#:string nil) (#:view nil) ((storage-area storage-area) *default-cons-area*))` |
| `make-presentation-type-history` | no | Franz extension | takes the Genera calls | `(type &key (maximum-length *default-history-length*) history-name)` |
| `map-over-presentation-type-supertypes-method` | no | Franz extension | takes the Genera calls | `(type-class parameters options type function)` |
| `medium-draw-bezier-curve*` | no | Franz extension | takes the Genera calls | `(sheet position-seq filled)` |
| `medium-draw-character*` | no | Franz extension | takes the Genera calls | `(stream char x y align-x align-y towards-x towards-y transform-glyphs)` |
| `medium-draw-pixmap*` | no | Franz extension | takes the Genera calls | `(sheet pixmap x y function)` |
| `medium-draw-string*` | no | Franz extension | takes the Genera calls | `(stream string x y start end align-x align-y towards-x towards-y transform-glyphs)` |
| `menu-bar-command-table` | no | Franz extension | takes the Genera calls | `(menu-bar)` |
| `menu-bar-text-style` | no | Franz extension | exported, nothing defined | `(menu-bar)` |
| `menu-bar` | no | Franz extension | defined |  |
| `note-cursor-change` | no | Franz extension | takes the Genera calls | `(cursor type old new)` |
| `note-frame-layout-changed` | no | Franz extension | takes the Genera calls | `(framem frame)` |
| `note-progress-in-phases` | no | Franz extension | takes the Genera calls | `(numerator &optional (denominator 1) (phase-number 1) (n-phases 1) (note *current-progress-note*))` |
| `note-progress` | no | Franz extension | takes the Genera calls | `(numerator &optional (denominator 1) (note *current-progress-note*))` |
| `note-viewport-position-changed` | no | Franz extension | takes the Genera calls | `(frame pane x y)` |
| `noting-progress` | no | Franz extension | takes the Genera calls | `((stream name &optional (note-var (quote *current-progress-note*))) &body body)` |
| `output-record-set-end-cursor-position` | no | Franz extension | takes the Genera calls | `(record nx ny)` |
| `output-record-set-position` | no | Franz extension | takes the Genera calls | `(record x y)` |
| `output-record-set-start-cursor-position` | no | Franz extension | takes the Genera calls | `(record nx ny)` |
| `palette-color-p` | no | Franz extension | takes the Genera calls | `(basic-palette)` |
| `palette-dynamic-p` | no | Franz extension | takes the Genera calls | `(basic-palette)` |
| `palette-full` | no | Franz extension | defined |  |
| `palette` | no | Franz extension | defined |  |
| `palettep` | no | Franz extension | takes the Genera calls | `(object)` |
| `pointer-click-hold-event` | no | Franz extension | defined |  |
| `pointer-native-position` | no | Franz extension | takes the Genera calls | `(pointer)` |
| `pointer-set-native-position` | no | Franz extension | takes the Genera calls | `(pointer x y &optional port-did-it)` |
| `pointer-set-position` | no | Franz extension | takes the Genera calls | `(pointer x y &optional port-did-it)` |
| `pop-history-element` | no | Franz extension | takes the Genera calls | `(history)` |
| `port-alive-p` | no | Franz extension | takes the Genera calls | `(basic-port)` |
| `port-default-palette` | no | Franz extension | takes the Genera calls | `(basic-port)` |
| `port-set-pointer-cursor` | no | Franz extension | takes the Genera calls | `(port pointer cursor)` |
| `position-sheet-carefully` | no | Franz extension | takes the Genera calls | `(sheet x y)` |
| `position-sheet-near-pointer` | no | Franz extension | takes the Genera calls | `(sheet &optional x y)` |
| `present-method` | no | Franz extension | takes the Genera calls | `(type-key parameters options object type stream view &key acceptably for-context-type)` |
| `presentation-default-preprocessor-method` | no | Franz extension | takes the Genera calls | `(type-key default type &key default-type)` |
| `presentation-event` | no | Franz extension | defined |  |
| `presentation-history-element-object` | no | Franz extension | takes the Genera calls | `(structure)` |
| `presentation-history-element-type` | no | Franz extension | takes the Genera calls | `(structure)` |
| `presentation-refined-position-test-method` | no | Franz extension | takes the Genera calls | `(type-key parameters options type record x y)` |
| `presentation-subtypep-method` | no | Franz extension | takes the Genera calls | `(type-key type putative-supertype)` |
| `presentation-type-history-method` | no | Franz extension | takes the Genera calls | `(type-key parameters type)` |
| `presentation-type-specifier-p-method` | no | Franz extension | takes the Genera calls | `(type-key parameters options type)` |
| `presentation-typep-method` | no | Franz extension | takes the Genera calls | `(type-key parameters object type)` |
| `primitive-sheet-output-mixin` | no | Franz extension | defined |  |
| `print-history-element` | no | not listed | absent | `(history element stream)` |
| `progress-note-name` | no | Franz extension | takes the Genera calls | `(progress-note)` |
| `push-history-element` | no | Franz extension | takes the Genera calls | `(history element)` |
| `r-tree-output-history` | no | Franz extension | defined |  |
| `r-tree-output-record` | no | Franz extension | defined |  |
| `realize-graft` | no | Franz extension | takes the Genera calls | `(port graft)` |
| `relayout-frame` | no | not listed | absent | `(frame)` |
| `remove-color-from-palette` | no | not listed | absent | `(palette &rest colors)` |
| `reset-history` | no | Franz extension | takes the Genera calls | `(history)` |
| `reset-watcher` | no | Franz extension | exported, nothing defined | `(watcher how)` |
| `scroll-bar-current-size` | no | not listed | absent | `(scroll-bar)` |
| `scroll-bar-current-value` | no | not listed | absent | `(scroll-bar)` |
| `select-activity-active-frame` | no | Franz extension | takes the Genera calls | `(activity frame)` |
| `set-gadget-items` | no | Franz extension | takes the Genera calls | `(set-gadget-mixin)` |
| `set-gadget-name-key` | no | Franz extension | takes the Genera calls | `(set-gadget-mixin)` |
| `set-gadget-test` | no | Franz extension | takes the Genera calls | `(set-gadget-mixin)` |
| `set-gadget-value-key` | no | Franz extension | takes the Genera calls | `(set-gadget-mixin)` |
| `sheet-child` | no | Franz extension | takes the Genera calls | `(sheet)` |
| `sheet-native-region*` | no | Franz extension | takes the Genera calls | `(sheet)` |
| `sheet-permanently-enabled-mixin` | no | Franz extension | defined |  |
| `size-frame-from-contents` | no | Franz extension | takes the Genera calls | `(stream &key width height (right-margin 10) (bottom-margin 10) (size-setter (function window-set-inside-size)))` |
| `slider-decimal-places` | no | Franz extension | takes the Genera calls | `(slider)` |
| `standard-graft` | no | Franz extension | defined |  |
| `start-application-frame` | no | Franz extension | takes the Genera calls | `(activity frame-name &rest frame-options)` |
| `start-initial-application-frame` | no | Franz extension | takes the Genera calls | `(activity)` |
| `stop-application-frame` | no | Franz extension | takes the Genera calls | `(activity frame)` |
| `stream-pointers` | no | Franz extension | takes the Genera calls | `(stream)` |
| `stream-primary-pointer` | no | Franz extension | takes the Genera calls | `(stream)` |
| `stream-restore-input-focus` | no | Franz extension | takes the Genera calls | `(stream old-focus)` |
| `stream-set-pointer-position` | no | Franz extension | takes the Genera calls | `(stream x y &key pointer)` |
| `stream-string-output-size` | no | Franz extension | takes the Genera calls | `(stream string &key)` |
| `text-style-mapping-exists-p` | no | Franz extension | takes the Genera calls | `(port style &optional character-set exact-size-required)` |
| `top-level-sheet` | no | Franz extension | defined |  |
| `translate-coordinates` | no | Franz extension | takes the Genera calls | `(x-delta y-delta &body coordinate-pairs)` |
| `translate-positions` | no | Franz extension | takes the Genera calls | `(x-delta y-delta &body positions)` |
| `viewport-viewport-region` | no | Franz extension | takes the Genera calls | `(viewport)` |
| `viewport` | no | Franz extension | defined |  |
| `window-children` | no | Franz extension | takes the Genera calls | `(window)` |
| `window-inside-bottom` | no | Franz extension | takes the Genera calls | `(stream)` |
| `window-inside-height` | no | Franz extension | takes the Genera calls | `(stream)` |
| `window-inside-left` | no | Franz extension | takes the Genera calls | `(stream)` |
| `window-inside-right` | no | Franz extension | takes the Genera calls | `(stream)` |
| `window-inside-top` | no | Franz extension | takes the Genera calls | `(stream)` |
| `window-inside-width` | no | Franz extension | takes the Genera calls | `(stream)` |
| `window-label` | no | Franz extension | exported, nothing defined | `(stream)` |
| `window-margins` | no | Franz extension | takes the Genera calls | `(stream)` |
| `window-parent` | no | Franz extension | takes the Genera calls | `(window)` |
| `window-root` | no | Franz extension | takes the Genera calls | `(window)` |
| `window-set-inside-size` | no | Franz extension | takes the Genera calls | `(window new-width new-height)` |
| `window-set-viewport-position` | no | Franz extension | takes the Genera calls | `(window x y)` |
| `window-stream-p` | no | Franz extension | takes the Genera calls | `(x)` |
| `window-top-level-window` | no | Franz extension | takes the Genera calls | `(window)` |
| `windowp` | no | Franz extension | takes the Genera calls | `(object)` |
| `with-aligned-prompts` | no | Franz extension | takes the Genera calls | `((stream &rest args) &body body)` |
| `with-delayed-recoloring` | no | Franz extension | takes the Genera calls | `(&body body)` |
| `with-medium-state-cached` | no | Franz extension | takes the Genera calls | `((medium) &body body)` |
| `with-presentations-to-string` | no | Franz extension | takes the Genera calls | `((stream &optional string &rest options &key (element-type (quote (quote character))) (end-of-line-action (quote :allow)) (end-of-page-action (quote :allow))) &body body)` |
| `yank-from-history` | no | Franz extension | takes the Genera calls | `(history &key)` |
| `yank-next-from-history` | no | Franz extension | takes the Genera calls | `(history &key)` |

## C. Names of `CLIM-SILICA` that the fork does not export (199)

The fork has no package of this name; some of these are internals of the Genera port.

| Name | Spec | Franz | Genera |
| --- | --- | --- | --- |
| `*all-drawing-options*` | no | defined |  |
| `*default-pane-background*` | no | defined |  |
| `*default-pane-foreground*` | no | defined |  |
| `*modifier-keys*` | no | defined |  |
| `*null-text-style*` | no | defined |  |
| `*pointer-buttons*` | no | defined |  |
| `*ports*` | no | defined |  |
| `*standard-character-set*` | no | defined |  |
| `+highlighting-line-style+` | no | defined |  |
| `activate-gadget-event` | no | defined |  |
| `all-drawing-options-lambda-list` | no | takes the Genera calls | `(drawing-options)` |
| `allocate-event` | no | takes the Genera calls | `(event-class &rest initargs)` |
| `basic-pixmap-medium` | no | defined |  |
| `change-scroll-bar-values` | no | takes the Genera calls | `(scroll-bar &key)` |
| `change-space-requirements-to-default` | no | takes the Genera calls | `(pane)` |
| `change-space-requirements-to` | no | takes the Genera calls | `(pane space-requirement)` |
| `choose-from-pull-down-menu` | no | takes the Genera calls | `(menu &optional button &key cascade-p)` |
| `clear-space-requirement-cache` | no | takes the Genera calls | `(pane)` |
| `clear-space-requirement-caches-in-tree` | no | takes the Genera calls | `(sheet)` |
| `clear-space-requirement-caching-in-ancestors` | no | takes the Genera calls | `(menu)` |
| `client-overridability-mixin` | no | defined |  |
| `composite-pane` | no | absent |  |
| `compute-gadget-label-size` | no | takes the Genera calls | `(pane)` |
| `compute-list-pane-selected-items` | no | takes the Genera calls | `(sheet value)` |
| `compute-menu-bar-pane` | no | takes the Genera calls | `(frame command-table)` |
| `compute-symmetric-value` | no | takes the Genera calls | `(min1 max1 value1 min2 max2)` |
| `compute-text-x-adjustment` | no | takes the Genera calls | `(align-x stream string text-style &optional start end)` |
| `compute-text-y-adjustment` | no | takes the Genera calls | `(align-y descent ascent height)` |
| `copy-event` | no | takes the Genera calls | `(event)` |
| `deallocate-event` | no | takes the Genera calls | `(event)` |
| `default-space-requirements` | no | takes the Genera calls | `(pane &key)` |
| `define-display-device` | no | takes the Genera calls | `(name class &key font-for-undefined-style)` |
| `define-graphics-generic` | no | takes the Genera calls | `(name arguments &rest args &key keywords-to-spread drawing-options optional-positions-to-transform positions-to-transform distances-to-transform position-sequences-to-transform medium-method-body)` |
| `define-text-style-mappings-1` | no | takes the Genera calls | `(port character-set specs)` |
| `define-text-style-mappings` | no | takes the Genera calls | `(port character-set &body specs)` |
| `distribute-event-1` | no | takes the Genera calls | `(port event)` |
| `drag-gadget-event` | no | defined |  |
| `draw-gadget-label` | no | takes the Genera calls | `(pane medium x y &key)` |
| `dropshadow-pane` | no | absent |  |
| `fit-region*-in-region*` | no | takes the Genera calls | `(left1 top1 right1 bottom1 left2 top2 right2 bottom2)` |
| `focus-gadget` | no | defined |  |
| `focus-in-callback` | no | absent | `(gadget client id)` |
| `focus-in-gadget-event` | no | defined |  |
| `focus-out-callback` | no | absent | `(gadget client id)` |
| `focus-out-gadget-event` | no | defined |  |
| `foreground-background-and-text-style-mixin` | no | absent |  |
| `frame-input-buffer` | no | takes the Genera calls | `(standard-application-frame)` |
| `frame-manager-matches-options-p` | no | takes the Genera calls | `(framem port &key)` |
| `frame-manager-note-pretty-name-changed` | no | takes the Genera calls | `(framem frame)` |
| `frame-shell` | no | takes the Genera calls | `(standard-application-frame)` |
| `frame-user-specified-position-p` | no | takes the Genera calls | `(standard-application-frame)` |
| `frame-user-specified-size-p` | no | takes the Genera calls | `(standard-application-frame)` |
| `frame-wrapper` | no | takes the Genera calls | `(framem frame pane)` |
| `gadget-alignment` | no | takes the Genera calls | `(labelled-gadget-mixin)` |
| `gadget-columns` | no | takes the Genera calls | `(text-editor)` |
| `gadget-editable-p` | no | takes the Genera calls | `(slider)` |
| `gadget-event` | no | defined |  |
| `gadget-focus-in-callback` | no | takes the Genera calls | `(focus-gadget)` |
| `gadget-focus-out-callback` | no | takes the Genera calls | `(focus-gadget)` |
| `gadget-lines` | no | takes the Genera calls | `(text-editor)` |
| `gadget-supplied-scrolling` | no | takes the Genera calls | `(frame-manager frame contents &rest #:ignore-93)` |
| `gadget-visible-items` | no | takes the Genera calls | `(list-pane)` |
| `generic-label-pane` | no | defined |  |
| `generic-scroller-pane` | no | defined |  |
| `get-drawing-function-description` | no | takes the Genera calls | `(name)` |
| `graft-mm-height` | no | takes the Genera calls | `(standard-graft)` |
| `graft-mm-width` | no | takes the Genera calls | `(standard-graft)` |
| `graft-pixel-height` | no | takes the Genera calls | `(standard-graft)` |
| `graft-pixel-width` | no | takes the Genera calls | `(standard-graft)` |
| `inhibit-updating-scroll-bars` | no | differs: requires 1 arguments, Genera 0 | `(&body body)` |
| `initialize-pull-down-menu` | no | takes the Genera calls | `(menu &body buttons)` |
| `invoke-callback-function` | no | takes the Genera calls | `(function &rest args)` |
| `invoke-with-menu-as-popup` | no | takes the Genera calls | `(framem window continuation)` |
| `invoke-with-mouse-grabbed-in-window` | no | takes the Genera calls | `(framem window continuation &key)` |
| `invoke-with-pointer-grabbed` | no | takes the Genera calls | `(sheet continuation &rest options)` |
| `invoke-with-sheet-medium` | no | takes the Genera calls | `(sheet continuation)` |
| `layout-mixin` | no | defined |  |
| `leaf-pane` | no | absent |  |
| `list-pane-selected-item-p` | no | takes the Genera calls | `(sheet item)` |
| `make-pane-arglist` | no | takes the Genera calls | `(framem type &rest options)` |
| `make-pane-class` | no | takes the Genera calls | `(framem class &rest options)` |
| `make-pixmap-medium` | no | takes the Genera calls | `(port sheet &key width height)` |
| `make-pull-down-menu` | no | takes the Genera calls | `(&key port)` |
| `map-endpoint-sequence` | no | takes the Genera calls | `(function positions)` |
| `map-position-sequence` | no | takes the Genera calls | `(function positions)` |
| `medium-+y-upward-p` | no | takes the Genera calls | `(stream)` |
| `medium-draw-transformed-rectangles*` | no | takes the Genera calls | `(medium position-seq filled)` |
| `medium-text-bounding-box` | no | takes the Genera calls | `(sheet string x y start end align-x align-y text-style towards-x towards-y transform-glyphs transformation)` |
| `menu-bar-button` | no | defined |  |
| `menu-bar-pane` | no | defined |  |
| `merged-text-style` | no | takes the Genera calls | `(character style)` |
| `mirror->sheet` | no | takes the Genera calls | `(port mirror)` |
| `mirror-edges*` | no | exported, nothing defined | `(port sheet)` |
| `mirror-inside-edges*` | no | takes the Genera calls | `(port sheet)` |
| `mirror-inside-region*` | no | takes the Genera calls | `(port sheet)` |
| `mirror-native-edges*` | no | takes the Genera calls | `(port sheet)` |
| `mirror-region*` | no | takes the Genera calls | `(port sheet)` |
| `mirror-region-updated` | no | takes the Genera calls | `(port sheet)` |
| `mirror-region` | no | takes the Genera calls | `(port sheet)` |
| `mirror-visible-p` | no | takes the Genera calls | `(port sheet)` |
| `modifier-keysym` | no | defined |  |
| `non-drawing-option-keywords` | no | takes the Genera calls | `(arglist)` |
| `note-layout-mixin-region-changed` | no | takes the Genera calls | `(pane &key)` |
| `note-sheet-tree-grafted` | no | takes the Genera calls | `(port sheet)` |
| `pane-contents` | no | takes the Genera calls | `(scroller-pane)` |
| `parse-gesture-spec` | no | takes the Genera calls | `(gesture-spec)` |
| `pixmap-from-menu-item` | no | differs: accepts at most 4 positional arguments, Genera 5 | `(associated-window menu-item printer presentation-type &optional text-style)` |
| `pixmap-sheet` | no | defined |  |
| `pixmap-stream` | no | defined |  |
| `pixmap` | no | defined |  |
| `pointer-native-x-position` | no | takes the Genera calls | `(standard-pointer)` |
| `pointer-native-y-position` | no | takes the Genera calls | `(standard-pointer)` |
| `pointer-x-position` | no | takes the Genera calls | `(standard-pointer)` |
| `pointer-y-position` | no | takes the Genera calls | `(standard-pointer)` |
| `popup-menu-sheet` | no | defined |  |
| `port-allocate-pixmap` | no | takes the Genera calls | `(port medium width height)` |
| `port-canonical-gesture-specs` | no | takes the Genera calls | `(basic-port)` |
| `port-canonicalize-gesture-spec` | no | takes the Genera calls | `(port gesture-spec &optional modifier-state)` |
| `port-deallocate-pixmap` | no | takes the Genera calls | `(port pixmap)` |
| `port-default-pane-background` | no | absent | `(port &optional background)` |
| `port-default-pane-foreground` | no | absent | `(port &optional foreground)` |
| `port-default-text-style` | no | absent | `(basic-port)` |
| `port-dispatch-override` | no | absent | `(basic-port)` |
| `port-display` | no | takes the Genera calls | `(genera-port)` |
| `port-draw-cursor` | no | differs: requires 8 arguments, Genera 6 | `(port cursor stream x y on-p &optional focus)` |
| `port-event-loop` | no | takes the Genera calls | `(port)` |
| `port-event-wait` | no | takes the Genera calls | `(port waiter &key (wait-reason *whostate-awaiting-user-input*) timeout)` |
| `port-frame-managers` | no | absent | `(basic-port)` |
| `port-glyph-for-character` | no | takes the Genera calls | `(port character style &optional our-font)` |
| `port-grabbing-sheet` | no | absent | `(basic-port)` |
| `port-graft-class` | no | takes the Genera calls | `(port)` |
| `port-grafts` | no | takes the Genera calls | `(basic-port)` |
| `port-input-focus-selection` | no | takes the Genera calls | `(basic-port)` |
| `port-invalidate-gesture-specs` | no | takes the Genera calls | `(port)` |
| `port-invoke-with-pointer-grabbed` | no | takes the Genera calls | `(port sheet continuation &key)` |
| `port-mirror->sheet-table` | no | takes the Genera calls | `(basic-port)` |
| `port-move-frame` | no | takes the Genera calls | `(port frame x y)` |
| `port-note-cursor-change` | no | takes the Genera calls | `(port cursor stream type old new)` |
| `port-note-frame-adopted` | no | takes the Genera calls | `(port frame)` |
| `port-pointer-position` | no | absent | `(port pointer)` |
| `port-process` | no | takes the Genera calls | `(basic-port)` |
| `port-set-pointer-position` | no | takes the Genera calls | `(port pointer x y)` |
| `port-set-sheet-grabbed-pointer-cursor` | no | takes the Genera calls | `(port sheet cursor)` |
| `port-set-sheet-pointer-cursor` | no | takes the Genera calls | `(port sheet cursor)` |
| `port-terminated` | no | takes the Genera calls | `(port condition)` |
| `port-trace-thing` | no | takes the Genera calls | `(basic-port)` |
| `port-undefined-text-style` | no | takes the Genera calls | `(basic-port)` |
| `process-event-locally` | no | takes the Genera calls | `(sheet event)` |
| `pull-down-menu-button` | no | defined |  |
| `pull-down-menu-frame` | no | defined |  |
| `pull-down-menu` | no | defined |  |
| `repaint-affected-command-buttons` | no | absent | `(frame command-name enable)` |
| `scroll-bar-shaft-pane` | no | defined |  |
| `scroll-bar-target-pane` | no | defined |  |
| `scroll-bar-value-changed-callback` | no | takes the Genera calls | `(sheet client id value size)` |
| `scroller-pane-gadget-supplies-scrolling-p` | no | takes the Genera calls | `(scroller-pane)` |
| `scroller-pane-horizontal-scroll-bar` | no | takes the Genera calls | `(scroller-pane)` |
| `scroller-pane-vertical-scroll-bar` | no | takes the Genera calls | `(scroller-pane)` |
| `set-mirror-edges*` | no | exported, nothing defined | `(port sheet minx miny maxx maxy)` |
| `set-mirror-region*` | no | exported, nothing defined | `(port sheet minx miny maxx maxy)` |
| `set-sheet-mirror-edges*` | no | takes the Genera calls | `(port sheet left top right bottom)` |
| `sheet-actual-native-edges*` | no | takes the Genera calls | `(sheet)` |
| `sheet-cached-device-region` | no | takes the Genera calls | `(sheet-transformation-mixin)` |
| `sheet-cached-device-transformation` | no | takes the Genera calls | `(sheet-transformation-mixin)` |
| `sheet-cursor` | no | takes the Genera calls | `(leaf-pane)` |
| `sheet-grabbed-pointer-cursor` | no | exported, nothing defined |  |
| `sheet-shell` | no | takes the Genera calls | `(sheet)` |
| `sheet-top-level-mirror` | no | takes the Genera calls | `(sheet)` |
| `sheet-top-level-sheet` | no | takes the Genera calls | `(sheet)` |
| `space-requirement-cache-mixin` | no | defined |  |
| `space-requirement-mixin` | no | defined |  |
| `standard-sheet` | no | defined |  |
| `standardize-text-style-1` | no | takes the Genera calls | `(port style character-set size-alist)` |
| `standardize-text-style` | no | takes the Genera calls | `(port style &optional character-set)` |
| `stream-scan-character-for-writing` | no | takes the Genera calls | `(stream medium character style cursor-x max-x)` |
| `stream-scan-string-for-writing-1` | no | exported, nothing defined | `(stream medium string start end style cursor-x max-x &optional glyph-buffer)` |
| `stream-scan-string-for-writing` | no | takes the Genera calls | `(stream medium string start end style cursor-x max-x &optional glyph-buffer)` |
| `text-style-index` | no | takes the Genera calls | `(text-style)` |
| `text-style-mapping*` | no | takes the Genera calls | `(port style &optional character-set window)` |
| `transform-distances` | no | takes the Genera calls | `(transform &body distances)` |
| `transform-position-sequence` | no | takes the Genera calls | `(transform positions &optional copy-p)` |
| `transform-positions` | no | takes the Genera calls | `(transform &body positions)` |
| `update-frame-settings` | no | takes the Genera calls | `(framem frame)` |
| `update-mirror-region-1` | no | takes the Genera calls | `(port sheet parent)` |
| `update-mirror-region` | no | takes the Genera calls | `(port sheet)` |
| `update-mirror-transformation-1` | no | takes the Genera calls | `(port sheet parent)` |
| `update-mirror-transformation` | no | takes the Genera calls | `(port sheet)` |
| `update-region` | no | takes the Genera calls | `(sheet nleft ntop nright nbottom &key no-repaint)` |
| `update-scroll-bar-value` | no | takes the Genera calls | `(pane scroll-bar coord min max)` |
| `update-scroll-bars` | no | takes the Genera calls | `(viewport)` |
| `update-slider-value` | no | takes the Genera calls | `(pane coord min max)` |
| `value-changed-gadget-event` | no | defined |  |
| `viewport-contents-extent` | no | takes the Genera calls | `(viewport)` |
| `viewport-region-changed` | no | takes the Genera calls | `(pane viewport)` |
| `window-shift-visible-region` | no | takes the Genera calls | `(window old-left old-top old-right old-bottom new-left new-top new-right new-bottom)` |
| `with-medium-clipping-region` | no | takes the Genera calls | `((medium region) &body body)` |
| `with-menu-as-popup` | no | takes the Genera calls | `((menu) &body body)` |
| `with-mouse-grabbed-in-window` | no | takes the Genera calls | `((window &rest options) &body body)` |
| `wrapping-space-mixin` | no | defined |  |

## D. Setf functions of Genera that were not found in the fork (85)

Found by a scan of the source text, not in a loaded image.

| Name | Accessor in the fork | Franz |
| --- | --- | --- |
| `(setf cell-min-height)` | exported | takes the Genera calls |
| `(setf cell-min-width)` | exported | takes the Genera calls |
| `(setf command-menu-enabled)` | absent | absent |
| `(setf cursor-focus)` | exported | takes the Genera calls |
| `(setf displayed-output-record-ink)` | exported | takes the Genera calls |
| `(setf dynamic-color-color)` | absent | takes the Genera calls |
| `(setf frame-activity)` | absent | takes the Genera calls |
| `(setf frame-manager-dialog-view)` | absent | takes the Genera calls |
| `(setf frame-manager-frames)` | exported | takes the Genera calls |
| `(setf frame-manager-palette)` | absent | takes the Genera calls |
| `(setf frame-name)` | exported | takes the Genera calls |
| `(setf frame-shell)` | absent | takes the Genera calls |
| `(setf frame-state)` | exported | takes the Genera calls |
| `(setf frame-top-level-sheet)` | exported | takes the Genera calls |
| `(setf gadget-active-p)` | exported | takes the Genera calls |
| `(setf gadget-alignment)` | absent | takes the Genera calls |
| `(setf gadget-columns)` | absent | takes the Genera calls |
| `(setf gadget-editable-p)` | absent | takes the Genera calls |
| `(setf gadget-lines)` | absent | takes the Genera calls |
| `(setf gadget-orientation)` | exported | takes the Genera calls |
| `(setf graph-node-object)` | exported | takes the Genera calls |
| `(setf history-maximum-length)` | absent | absent |
| `(setf history-top-element)` | absent | takes the Genera calls |
| `(setf input-editor-buffer)` | absent | takes the Genera calls |
| `(setf layered-color-color)` | absent | takes the Genera calls |
| `(setf list-pane-mode)` | absent | takes the Genera calls |
| `(setf medium-+y-upward-p)` | absent | takes the Genera calls |
| `(setf medium-merged-text-style)` | exported | takes the Genera calls |
| `(setf medium-sheet)` | exported | takes the Genera calls |
| `(setf menu-bar-command-table)` | absent | takes the Genera calls |
| `(setf output-record-contents-ok)` | exported | takes the Genera calls |
| `(setf output-record-unique-id)` | exported | takes the Genera calls |
| `(setf pane-contents)` | absent | takes the Genera calls |
| `(setf pane-foreground)` | exported | takes the Genera calls |
| `(setf pane-name)` | exported | takes the Genera calls |
| `(setf pane-text-style)` | exported | takes the Genera calls |
| `(setf point-x)` | exported | takes the Genera calls |
| `(setf point-y)` | exported | takes the Genera calls |
| `(setf pointer-button-state)` | exported | takes the Genera calls |
| `(setf pointer-native-x-position)` | absent | takes the Genera calls |
| `(setf pointer-native-y-position)` | absent | takes the Genera calls |
| `(setf pointer-x-position)` | absent | takes the Genera calls |
| `(setf pointer-y-position)` | absent | takes the Genera calls |
| `(setf port-alive-p)` | absent | absent |
| `(setf port-default-text-style)` | absent | absent |
| `(setf port-dispatch-override)` | absent | absent |
| `(setf port-frame-managers)` | absent | absent |
| `(setf port-grabbing-sheet)` | absent | absent |
| `(setf port-input-focus-selection)` | absent | takes the Genera calls |
| `(setf port-modifier-state)` | exported | takes the Genera calls |
| `(setf port-process)` | absent | takes the Genera calls |
| `(setf port-undefined-text-style)` | absent | takes the Genera calls |
| `(setf presentation-history-element-object)` | absent | absent |
| `(setf presentation-history-element-type)` | absent | absent |
| `(setf progress-note-name)` | absent | takes the Genera calls |
| `(setf rectangle-max-x)` | exported | takes the Genera calls |
| `(setf rectangle-max-y)` | exported | takes the Genera calls |
| `(setf rectangle-min-x)` | exported | takes the Genera calls |
| `(setf rectangle-min-y)` | exported | takes the Genera calls |
| `(setf scroll-bar-current-size)` | absent | absent |
| `(setf scroll-bar-current-value)` | absent | absent |
| `(setf scroller-pane-gadget-supplies-scrolling-p)` | absent | takes the Genera calls |
| `(setf scroller-pane-horizontal-scroll-bar)` | absent | takes the Genera calls |
| `(setf scroller-pane-vertical-scroll-bar)` | absent | takes the Genera calls |
| `(setf set-gadget-items)` | absent | takes the Genera calls |
| `(setf set-gadget-name-key)` | absent | takes the Genera calls |
| `(setf set-gadget-test)` | absent | takes the Genera calls |
| `(setf set-gadget-value-key)` | absent | takes the Genera calls |
| `(setf sheet-cached-device-region)` | absent | takes the Genera calls |
| `(setf sheet-cached-device-transformation)` | absent | takes the Genera calls |
| `(setf sheet-cursor)` | absent | takes the Genera calls |
| `(setf sheet-device-transformation)` | exported | takes the Genera calls |
| `(setf sheet-event-queue)` | exported | takes the Genera calls |
| `(setf sheet-grabbed-pointer-cursor)` | absent | takes the Genera calls |
| `(setf sheet-medium)` | exported | takes the Genera calls |
| `(setf sheet-native-transformation)` | exported | takes the Genera calls |
| `(setf space-requirement-height)` | exported | takes the Genera calls |
| `(setf space-requirement-width)` | exported | takes the Genera calls |
| `(setf stream-output-history)` | exported | takes the Genera calls |
| `(setf stream-pointers)` | absent | absent |
| `(setf stream-primary-pointer)` | absent | absent |
| `(setf stream-rescanning-p)` | exported | takes the Genera calls |
| `(setf stream-text-output-record)` | exported | takes the Genera calls |
| `(setf viewport-viewport-region)` | absent | takes the Genera calls |
| `(setf window-label)` | absent | takes the Genera calls |

## E. Exported by the fork with nothing defined, defined on Genera (2)

The ledger counts these among the exports without a definition and does not say that Genera defines them.

| Name | Franz | Genera |
| --- | --- | --- |
| `cursor-set-position` | takes the Genera calls | `(cursor nx ny &optional fastp)` |
| `suggest` | takes the Genera calls | `(name &rest objects)` |

## F. Names outside the specification where the fork and Franz differ (9)

Exported by both and defined in both.

| Name | Difference | Franz | Fork |
| --- | --- | --- | --- |
| `(setf port)` | the fork rejects: keywords not accepted: graft | `(port sheet &key graft)` | `(value object)` |
| `accept-values-pane-displayer` | Franz rejects: rejects other keywords | `(frame pane &key displayer resynchronize-every-pass check-overlapping view align-prompts max-height max-width)` | `(frame stream &key displayer resynchronize-every-pass align-prompts &allow-other-keys)` |
| `draw-pixmap*` | Franz rejects: limits &rest to named keywords: clipping-region function ink transformation | `(medium pixmap x y &rest rest &key ink clipping-region transformation function)` | `(stream pixmap x y &rest rest)` |
| `format-graph-from-root` | Franz rejects: requires 3 arguments, the fork 1; limits &rest to named keywords: arc-drawer arc-drawing-options center-nodes cutoff-depth generation-separation graph-type key maximize-generations merge-duplicates move-cursor orientation store-objects stream test within-generation-separation | `(root-object object-printer inferior-producer &rest rest &key stream orientation center-nodes cutoff-depth merge-duplicates graph-type key test arc-drawer arc-drawing-options generation-separation within-generation-separation maximize-generations store-objects move-cursor)` | `(root-object &rest rest)` |
| `make-frame-manager` | the fork rejects: rejects other keywords; keywords not accepted: palette | `(port &key palette &allow-other-keys)` | `(port)` |
| `pointer-input-rectangle*` | Franz rejects: keywords not accepted: draw-on-exit | `(&key left top right bottom stream pointer multiple-window finish-on-release)` | `(&key stream pointer multiple-window left top right bottom finish-on-release draw-on-exit)` |
| `pointer-input-rectangle` | the fork rejects: rejects other keywords | `(&rest rest &key rectangle &allow-other-keys)` | `(&rest rest &key stream pointer multiple-window rectangle finish-on-release draw-on-exit)` |
| `pointer-place-rubber-band-line*` | Franz rejects: keywords not accepted: draw-on-exit finish-on-release | `(&key start-x start-y stream pointer multiple-window)` | `(&key stream pointer multiple-window start-x start-y finish-on-release draw-on-exit)` |
| `with-pointer-grabbed` | the fork rejects: in nested list: requires 2 arguments, Franz 1; in nested list: limits &rest to named keywords: multiple-window pointer | `((sheet &rest rest) &rest rest)` | `((port sheet &rest rest &key pointer multiple-window) &rest rest)` |

## G. Names of the specification that Genera exports with nothing defined (45)

Not a gap of the fork. Genera gives no behaviour to compare with, so the specification and Franz decide.

| Name | Franz |
| --- | --- |
| `adjust-item-list-cells` | exported, nothing defined |
| `bursting-input-queuer` | exported, nothing defined |
| `cell-align-x` | exported, nothing defined |
| `cell-align-y` | exported, nothing defined |
| `device-clipping-region` | exported, nothing defined |
| `device-transformation` | exported, nothing defined |
| `dispatch-crossing-event` | exported, nothing defined |
| `dispatch-device-event` | exported, nothing defined |
| `display-medium` | exported, nothing defined |
| `distribute-device-event` | exported, nothing defined |
| `enter-region` | exported, nothing defined |
| `exit-region` | exported, nothing defined |
| `extended-input-stream` | exported, nothing defined |
| `extended-output-stream` | exported, nothing defined |
| `find-pane-for-frame` | exported, nothing defined |
| `gadget-label-align-x` | exported, nothing defined |
| `gadget-label-align-y` | exported, nothing defined |
| `grid-pane` | exported, nothing defined |
| `hrack-pane` | exported, nothing defined |
| `invoke-with-output-to-output-record` | exported, nothing defined |
| `invoking-input-contract` | exported, nothing defined |
| `make-device-font-text-style` | defined |
| `menu-item-options` | exported, nothing defined |
| `output-record-hit-detection-rectangle*` | exported, nothing defined |
| `pointer-button-hold-event` | exported, nothing defined |
| `poll-pointer` | exported, nothing defined |
| `presentation-modifier` | exported, nothing defined |
| `queue-input` | exported, nothing defined |
| `restraining-pane` | exported, nothing defined |
| `restraining` | exported, nothing defined |
| `sheet-allocated-region` | exported, nothing defined |
| `sheet-grafted-p` | exported, nothing defined |
| `shrink-frame` | defined |
| `standard-event-distributor` | exported, nothing defined |
| `standard-extended-input-stream` | exported, nothing defined |
| `standard-extended-output-stream` | exported, nothing defined |
| `standard-graph-output-record` | exported, nothing defined |
| `standard-input-contract` | exported, nothing defined |
| `standard-input-stream` | exported, nothing defined |
| `standard-output-recording-stream` | exported, nothing defined |
| `standard-output-stream` | exported, nothing defined |
| `toggle-button-indicator-type` | exported, nothing defined |
| `vrack-pane` | exported, nothing defined |
| `with-output-buffered` | exported, nothing defined |
| `with-output-protection` | exported, nothing defined |
