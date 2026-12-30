(cl:in-package #:clim-properties)

(define-regression input.editor.counted-kill-then-yank-restores.delete-word
    input.editor.counted-kill-then-yank-restores
  "a " 0 :delete-word)

(define-regression input.editor.commands-match-model.counted-kill-line
    input.editor.commands-match-model
  ((:type #\a) (:command :newline) (:type #\b) (:command :bob) (:counted :kill-line)
   (:command :yank)))

(define-regression input.editor.kill-goes-to-the-front-of-the-ring.after-one-step
    input.editor.kill-goes-to-the-front-of-the-ring
  2 1)

(define-regression input.editor.transpose-permutes-the-text.one-character
    input.editor.transpose-permutes-the-text
  "a" 1)

(define-regression input.editor.transpose-swaps-neighbours.end-of-line
    input.editor.transpose-swaps-neighbours
  "ab
a" 2)

(define-regression input.gestures.every-button-event-can-be-matched.hold
    input.gestures.every-button-event-can-be-matched
  :hold)

(define-regression input.gestures.wildcard-modifiers-match-any-state.no-modifiers
    input.gestures.wildcard-modifiers-match-any-state
  0)

(define-regression input.queue.child-configuration-events-are-kept.simple
    input.queue.child-configuration-events-are-kept
  :simple)

(define-regression input.queue.events-remain-readable-without-a-port.read
    input.queue.events-remain-readable-without-a-port
  :simple :read)

(define-regression input.queue.listen-tells-whether-events-are-queued.empty
    input.queue.listen-tells-whether-events-are-queued
  :simple nil)

(define-regression input.queue.listen-tells-whether-events-are-queued.empty-concurrent
    input.queue.listen-tells-whether-events-are-queued
  :concurrent nil)

(define-regression input.queue.overdue-events-are-released-together.two
    input.queue.overdue-events-are-released-together
  :simple 2)

(define-regression input.queue.typed-peek-discards-other-events.one
    input.queue.typed-peek-discards-other-events
  1)

(define-regression input.buffer.marks-track-edits.backward-stops-at-line-start
    input.buffer.marks-track-edits
    "
a" 0 0 ((:set-position 4) (:buffer-command :backward)))

(define-regression input.gestures.match-their-specifications.gesture-match-ignores-shift
    input.gestures.match-their-specifications
    ((:gesture :keyboard :left 0)) 0 0)

(define-regression input.gestures.a-key-and-its-character-are-one.escape-is-no-character
    input.gestures.a-key-and-its-character-are-one
    :escape :name :escape :both 0 0)

(define-regression input.gestures.a-key-and-its-character-are-one.keys-without-a-character-match-no-character
    input.gestures.a-key-and-its-character-are-one
    :escape :name :escape :name 0 0)

(define-regression input.queue.appended-events-keep-their-order.motion-compression-ignores-sheet
    input.queue.appended-events-keep-their-order
    :simple ((:event :motion 1 0 0) (:event :motion 0 0 0)))

(define-regression input.buffer.marks-track-edits.position-off-by-one-after-first-line
    input.buffer.marks-track-edits
    "
" 0 1 ((:insert #\a)))

(define-regression input.queue.matches-model.prepend-appends
    input.queue.matches-model
    :simple ((:append (:event :key 0 0 0)) (:prepend (:event :key 0 0 0))))

(define-regression input.slides.extend-and-edit.slide-forgets-its-anchor
    input.slides.extend-and-edit
    "a" 1 (2 2) "")

(define-regression input.editor.rescan-ignores-corrected-errors.unparse-drops-the-last-item
    input.editor.rescan-ignores-corrected-errors
    (0) ((:mistake 5 ",")))

(define-regression input.editor.counts-repeat-commands.minus-two
    input.editor.counts-repeat-commands
  "abab" 4 (:count (:minus 2)) :forward)

(define-regression input.editor.counts-repeat-commands.two-digits
    input.editor.counts-repeat-commands
  "aaaaaaaaaaaaaaa" 0 (:count (1 2)) :forward)

(define-regression input.editor.counts-repeat-characters.three
    input.editor.counts-repeat-characters
  (:count (3)))

(define-regression input.editor.sexp-commands-treat-a-list-as-one-thing.parenthesis-in-string
    input.editor.sexp-commands-treat-a-list-as-one-thing
  (:list "" ("\"a) b\"")))

(define-regression input.editor.sexp-commands-treat-a-list-as-one-thing.vector
    input.editor.sexp-commands-treat-a-list-as-one-thing
  (:list "#" ("ab" "()")))

(define-regression input.editor.sexp-commands-accept-any-text.unterminated-string
    input.editor.sexp-commands-accept-any-text
  "\"(a" 0 :delete-sexp)

(define-regression input.editor.transpose-sexps-keeps-the-separator.two-spaces
    input.editor.transpose-sexps-keeps-the-separator
  "(a)" "ab" "  ")

(define-regression input.editor.insert-parentheses-puts-the-cursor-inside.middle
    input.editor.insert-parentheses-puts-the-cursor-inside
  "ab" 1)

(define-regression input.editor.word-case-commands.capitalize-two
    input.editor.word-case-commands
  "aB-aB a" 0 (:count (2)) :capitalize-word)

(define-regression input.editor.word-case-commands.more-words-than-there-are
    input.editor.word-case-commands
  "aB aB" 0 (:count (9)) :upcase-word)

(define-regression input.editor.transpose-words-keeps-the-separator.comma-and-space
    input.editor.transpose-words-keeps-the-separator
  "abc" "b" ", " 2)

(define-regression input.editor.scrolling-moves-the-output.three-lines
    input.editor.scrolling-moves-the-output
  3)

(define-regression input.editor.yank-next-skips-equal-entries.two-equal-kills
    input.editor.yank-next-skips-equal-entries
  ("b" "a" "a") 1)

(define-regression input.editor.yank-prefers-a-foreign-clipboard.own-kill
    input.editor.yank-prefers-a-foreign-clipboard
  nil)

(define-regression input.editor.counted-kill-then-yank-restores.erase
    input.editor.counted-kill-then-yank-restores
  "ab ab" 5 :erase)

(define-regression input.editor.counted-deletion-joins-the-kill-before-it.delete
    input.editor.counted-deletion-joins-the-kill-before-it
  "ab ab" 0 2 (:delete-word :delete))

(define-regression input.accept-help.nested-forms-combine-as-on-genera.override
    input.accept-help.nested-forms-combine-as-on-genera
  3)

(define-regression input.accept-help.help-gesture-calls-the-help.help
    input.accept-help.help-gesture-calls-the-help
  nil)

(define-regression input.completion.suggestions-pass-on-their-keywords.any-input
    input.completion.suggestions-pass-on-their-keywords
  "ba" t)

(define-regression input.completion.unmatched-text-is-refused.no-match
    input.completion.unmatched-text-is-refused
  "x")

(define-regression input.editor.sexp-commands-accept-any-text.two-atoms
    input.editor.sexp-commands-accept-any-text
  "a b" 0 :delete-sexp)

(define-regression input.editor.transpose-words-needs-two-words.first-word
    input.editor.transpose-words-needs-two-words
  "abc" 0)

(define-regression input.editor.sexp-commands-treat-a-list-as-one-thing.parenthesis-in-symbol
    input.editor.sexp-commands-treat-a-list-as-one-thing
  (:list "" ("|a (b|")))

(define-regression input.editor.activated-buffer-matches-model.text-after-a-line-break
    input.editor.activated-buffer-matches-model
  ((:command :newline) (:type #\a)))

(define-regression input.editor.early-return-leaves-input.one-editor
    input.editor.early-return-leaves-input
  (1) nil 2)

(define-regression input.editor.early-return-leaves-input.two-editors
    input.editor.early-return-leaves-input
  (1 1) nil 1)

(define-regression input.editor.early-return-leaves-input.nested-and-empty
    input.editor.early-return-leaves-input
  (1 0 1) t 1)

(define-regression input.editor.accept-waits-for-activation.closing-parenthesis
    input.editor.accept-waits-for-activation
  form nil)

(define-regression input.editor.accept-waits-for-activation.activated-form
    input.editor.accept-waits-for-activation
  form t)

(define-regression input.editor.accept-without-reading-ends.one-character
    input.editor.accept-without-reading-ends
  (#\a))

(define-regression input.string-stream.keeps-what-follows.two-lines
    input.string-stream.keeps-what-follows
  1 2)

(define-regression input.accept.wrapped-streams-read-as-their-stream.empty-line-follows
    input.accept.wrapped-streams-read-as-their-stream
  ("a" ""))

(define-regression input.cursor.stays-on-its-line.two-lines
    input.cursor.stays-on-its-line
  (((:text 1)) ((:text 1))) 0 0)

(define-regression input.cursor.stays-on-its-line.small-text-before-a-wrapped-line
    input.cursor.stays-on-its-line
  (((:small 1) (:text 9) (:text 12))) 0 1)

(define-regression input.cursor.stays-on-its-line.behind-a-flat-object
    input.cursor.stays-on-its-line
  (((:box 3)) ((:box 43) (:text 10)) ((:small 3) (:text 5))) 1 0)

(define-regression input.editor.accepts-share-an-editor.two-numbers
    input.editor.accepts-share-an-editor
  (1 2) 0 "")

(define-regression input.editor.accepts-share-an-editor.return-gives-the-default
    input.editor.accepts-share-an-editor
  (1) 1 "")

(define-regression input.editor.accepts-share-an-editor.erased-first
    input.editor.accepts-share-an-editor
  (5 6) 0 "7 8")

(define-regression input.editor.accept-leaves-its-delimiter.two-words
    input.editor.accept-leaves-its-delimiter
  ("cd"))

(define-regression input.editor.accept-skips-the-delimiter-before-it.two-numbers
    input.editor.accept-skips-the-delimiter-before-it
  (1 2) nil nil nil)

(define-regression input.editor.accept-skips-the-delimiter-before-it.blank-and-default
    input.editor.accept-skips-the-delimiter-before-it
  (1) t nil nil)

(define-regression input.editor.accept-skips-the-delimiter-before-it.erased-delimiter
    input.editor.accept-skips-the-delimiter-before-it
  (13 4) nil t nil)

(define-regression input.editor.accept-skips-the-delimiter-before-it.erased-before-a-prompt
    input.editor.accept-skips-the-delimiter-before-it
  (13 4) nil t "Number")

(define-regression input.editor.auto-activate-ends-with-the-object.list
    input.editor.auto-activate-ends-with-the-object
  0 form t t nil)

(define-regression input.editor.auto-activate-ends-with-the-object.list-without-the-option
    input.editor.auto-activate-ends-with-the-object
  0 form nil t nil)

(define-regression input.editor.auto-activate-ends-with-the-object.symbol-and-space
    input.editor.auto-activate-ends-with-the-object
  10 command-or-form t t t)

(define-regression input.editor.auto-activate-leaves-what-follows.blank
    input.editor.auto-activate-leaves-what-follows
  "(a b)" t "xy")

(define-regression input.editor.auto-activate-leaves-what-follows.second-list
    input.editor.auto-activate-leaves-what-follows
  "(a b)" nil "(c)")

(define-regression input.editor.types-share-an-editor.or-first
    input.editor.types-share-an-editor
  0 :first nil t)

(define-regression input.editor.types-share-an-editor.and-first
    input.editor.types-share-an-editor
  13 :first nil nil)

(define-regression input.editor.types-share-an-editor.blank-and-default
    input.editor.types-share-an-editor
  2 :second t t)

(define-regression input.editor.types-share-an-editor.boolean-after-a-blank
    input.editor.types-share-an-editor
  4 :second nil nil)

(define-regression input.editor.types-share-an-editor.pathname-after-a-blank
    input.editor.types-share-an-editor
  9 :second nil nil)

(define-regression input.editor.types-share-an-editor.own-type-after-a-blank
    input.editor.types-share-an-editor
  12 :second nil nil)

(define-regression input.editor.types-share-an-editor.own-completion-after-a-blank
    input.editor.types-share-an-editor
  16 :second nil nil)

(define-regression input.editor.types-share-an-editor.default-of-a-completing-type-first
    input.editor.types-share-an-editor
  5 :first t t)

(define-regression input.editor.types-share-an-editor.or-with-string-takes-its-default
    input.editor.types-share-an-editor
  1 :second t nil)

(define-regression input.editor.types-share-an-editor.pathname-default-first
    input.editor.types-share-an-editor
  9 :first t t)

(define-regression input.editor.types-share-an-editor.or-default-keeps-the-blank
    input.editor.types-share-an-editor
  0 :second t t)

(define-regression input.editor.every-newline-makes-a-line.down-to-the-second-line
    input.editor.every-newline-makes-a-line
  "ab
b" :set-buffer :next-line 0)

(define-regression input.editor.every-newline-makes-a-line.kill-the-first-line
    input.editor.every-newline-makes-a-line
  "ab
b" :set-buffer :kill-line 0)

(define-regression input.editor.the-text-of-a-result-has-lines.backward
    input.editor.the-text-of-a-result-has-lines
  "ab
b" :backward-word)

(define-regression input.editor.the-text-of-a-result-has-lines.delete
    input.editor.the-text-of-a-result-has-lines
  "ab" :delete)

(define-regression input.editor.a-click-keeps-the-lines-of-a-result.two-lines
    input.editor.a-click-keeps-the-lines-of-a-result
  "ab
b")

(define-regression input.editor.a-click-keeps-the-lines-of-a-result.only-a-newline
    input.editor.a-click-keeps-the-lines-of-a-result
  "
")

(define-regression input.editor.types-share-an-editor.default-of-keyword-alone
    input.editor.types-share-an-editor
  6 :alone t nil)

(define-regression input.editor.types-share-an-editor.default-of-keyword-alone-blank
    input.editor.types-share-an-editor
  6 :alone t t)

(define-regression input.editor.types-share-an-editor.default-of-keyword-first
    input.editor.types-share-an-editor
  6 :first t nil)

(define-regression input.editor.types-share-an-editor.default-of-keyword-first-blank
    input.editor.types-share-an-editor
  6 :first t t)

(define-regression input.editor.types-share-an-editor.default-of-keyword-second
    input.editor.types-share-an-editor
  6 :second t nil)

(define-regression input.editor.types-share-an-editor.default-of-keyword-second-blank
    input.editor.types-share-an-editor
  6 :second t t)

(define-regression input.editor.types-share-an-editor.default-of-expression-alone
    input.editor.types-share-an-editor
  11 :alone t nil)

(define-regression input.editor.types-share-an-editor.default-of-expression-alone-blank
    input.editor.types-share-an-editor
  11 :alone t t)

(define-regression input.editor.types-share-an-editor.default-of-expression-first
    input.editor.types-share-an-editor
  11 :first t nil)

(define-regression input.editor.types-share-an-editor.default-of-expression-first-blank
    input.editor.types-share-an-editor
  11 :first t t)

(define-regression input.editor.types-share-an-editor.default-of-expression-second
    input.editor.types-share-an-editor
  11 :second t nil)

(define-regression input.editor.types-share-an-editor.default-of-expression-second-blank
    input.editor.types-share-an-editor
  11 :second t t)

(define-regression input.buffer.linear-positions-match-a-string.three-lines
    input.buffer.linear-positions-match-a-string
  ((:put 0 #\a) (:put 1 #\Newline) (:put 2 #\b) (:put 3 #\Newline)) 1)

(define-regression input.editor.a-rescan-removes-the-noise-strings-behind-it.before-and-behind
    input.editor.a-rescan-removes-the-noise-strings-behind-it
  (:noise #\a #\Newline :noise #\a) 2 :set-buffer)

(define-regression input.buffer.cursors-compare-like-their-positions.far-apart
    input.buffer.cursors-compare-like-their-positions
  "a
b" 40 ((0 40) (40 0) (3 2) (1 1)))

(define-regression input.gadget.keeps-the-value-it-is-given.newline-in-a-field
    input.gadget.keeps-the-value-it-is-given
  :field "a
b" "
")

(define-regression input.gadget.deletes-one-character.newline-in-a-field
    input.gadget.deletes-one-character
  :field "a
b" 1)

(define-regression input.gestures.other-key-names-mean-the-standard-ones.other-key-names-are-unknown
    input.gestures.other-key-names-mean-the-standard-ones
  (:prior :page-up) :other :keystroke 0)

(define-regression input.gestures.other-key-names-mean-the-standard-ones.keystrokes-are-compared-by-their-text
    input.gestures.other-key-names-mean-the-standard-ones
  (:next :page-down) :standard :keystroke 2)

(define-regression input.gestures.other-key-names-mean-the-standard-ones.physical-gesture
    input.gestures.other-key-names-mean-the-standard-ones
  (:next :page-down) :other :physical-gesture 0)

(define-regression input.gestures.keypad-keys-do-what-the-others-do.keypad-keys-stand-alone
    input.gestures.keypad-keys-do-what-the-others-do
  (:kp-home :home) 0)

(define-regression input.editor.a-key-draws-the-lines-that-it-changes.one-of-many
    input.editor.a-key-draws-the-lines-that-it-changes
  12 7 :character)

(define-regression input.editor.a-key-draws-the-lines-that-it-changes.motion
    input.editor.a-key-draws-the-lines-that-it-changes
  12 7 :motion)

(define-regression input.gestures.shift-need-not-be-named-with-its-character.sign
    input.gestures.shift-need-not-be-named-with-its-character
  (#\_ (:control :shift) (#\_ :control) t))

(define-regression input.gestures.shift-need-not-be-named-with-its-character.letter-key
    input.gestures.shift-need-not-be-named-with-its-character
  (#\C (:control :shift) (:c :control) nil))

(define-regression input.gestures.shift-need-not-be-named-with-its-character.arrow
    input.gestures.shift-need-not-be-named-with-its-character
  (nil (:control :shift) (:right :control) nil))

(define-regression input.editor.a-message-is-scrolled-into-view.full-pane
    input.editor.a-message-is-scrolled-into-view
  30 2)

(define-regression input.editor.a-message-is-scrolled-into-view.higher-than-the-pane
    input.editor.a-message-is-scrolled-into-view
  30 40)

(define-regression input.editor.a-message-fits-the-pane.narrow
    input.editor.a-message-fits-the-pane
  (5 2 3 2 8 4 7 9 6 2 5) 160)

(define-regression input.editor.a-message-fits-the-pane.long-word
    input.editor.a-message-fits-the-pane
  (4 40 4) 160)

(define-regression input.editor.a-program-can-word-its-errors.one-word
    input.editor.a-program-can-word-its-errors
  "a")

(define-regression input.editor.a-message-names-the-key-that-leaves.control
    input.editor.a-message-names-the-key-that-leaves
  (:input-leave "Control-X"))

(define-regression input.completion.matchers-agree-with-their-models.more-chunks-than-the-choice
    input.completion.matchers-agree-with-their-models
  (#\a #\Space #\b) () nil nil)

(define-regression input.completion.matchers-agree-with-their-models.other-case
    input.completion.matchers-agree-with-their-models
  (#\a #\Space #\b) (#\a #\- #\a) t t)

(define-regression input.editor.a-message-uses-the-width-beside-a-margin.forty
    input.editor.a-message-uses-the-width-beside-a-margin
  (5 2 3 2 8 4 7 9 6 2 5) 200 40)

(define-regression input.completion.matchers-agree-with-their-models.empty
    input.completion.matchers-agree-with-their-models
  () () nil nil)

(define-regression input.editor.the-end-of-the-input-is-no-shortcut.form
    input.editor.the-end-of-the-input-is-no-shortcut
  0 nil)

(define-regression input.editor.the-end-of-the-input-is-no-shortcut.delimiter
    input.editor.the-end-of-the-input-is-no-shortcut
  3 (#\x :control))

(define-regression input.editor.the-end-of-the-input-is-no-shortcut.choice
    input.editor.the-end-of-the-input-is-no-shortcut
  5 nil)

(define-regression input.editor.a-value-in-the-input-is-no-shortcut.pin
    input.editor.a-value-in-the-input-is-no-shortcut
  7)

(define-regression input.editor.an-accelerator-is-signalled-even-if-it-ends-the-input.form
    input.editor.an-accelerator-is-signalled-even-if-it-ends-the-input
  0)

(define-regression input.editor.any-description-of-a-type-fits-into-the-message.lines
    input.editor.any-description-of-a-type-fits-into-the-message
  (:lines "a thing of two lines") "x")

(define-regression input.editor.any-description-of-a-type-fits-into-the-message.failure
    input.editor.any-description-of-a-type-fits-into-the-message
  (:failure "of the type") "x")

(define-regression input.editor.pointer-commands-find-the-same-place.behind-a-noise-string
    input.editor.pointer-commands-find-the-same-place
  (((:small 4) (:text 6))) 60 5)

(define-regression input.editor.pointer-commands-find-the-same-place.in-an-object
    input.editor.pointer-commands-find-the-same-place
  (((:text 2) (:box 8) (:text 3))) 100 5)
