(cl:in-package #:clim-properties)

(define-regression commands.frame.applies-the-command.with-nil
    commands.frame.applies-the-command
  (1 nil :keyword))

(define-regression commands.tables.visit-order.pin-1
    commands.tables.visit-order
  (:command-forest (:table nil nil) (:table (0) nil) (:table (0 1) nil)))

(define-regression commands.menu.shadow-inherited-item.pin-1
    commands.menu.shadow-inherited-item
  "One" t)

(define-regression commands.menu.remove-inherited-item.pin-1
    commands.menu.remove-inherited-item
  "One" t)

(define-regression commands.keystrokes.replace-inherited.pin-1
    commands.keystrokes.replace-inherited
  :commands-x t)

(define-regression commands.menu.remove-ignores-case.pin-1
    commands.menu.remove-ignores-case
  "One" :upcase)

(define-regression commands.tables.line-name-ignores-case.pin-1
    commands.tables.line-name-ignores-case
  "One" :upcase)

(define-regression commands.tables.line-name-taken-over.pin-1
    commands.tables.line-name-taken-over
  "One" t)

(define-regression commands.keystrokes.missing-condition.pin-1
    commands.keystrokes.missing-condition
  :commands-x)

(define-regression commands.tables.redefinition-keeps-inherit-menu.pin-1
    commands.tables.redefinition-keeps-inherit-menu
  t "One")

(define-regression commands.tables.name-keeps-other-prefixes.pin-1
    commands.tables.name-keeps-other-prefixes
  "CMD" ("SHOW"))

(define-regression commands.parser.string-round-trip.pin-1
    commands.parser.string-round-trip
  (:command-call (:required) (:keywords) nil))

(define-regression commands.parser.omitted-keywords.pin-1
    commands.parser.omitted-keywords
  (:command-call (:required) (:keywords ((:color :red) t) ((:string "") nil)) nil))

(define-regression commands.parser.plain-input-stream.pin-1
    commands.parser.plain-input-stream
  (:color :red))

(define-regression commands.enabled.without-menu-bar.pin-1
    commands.enabled.without-menu-bar
  nil)

(define-regression commands.parser.omitted-keywords.pin-2
    commands.parser.omitted-keywords
  (:command-call (:required (:string "")) (:keywords ((:string "") nil) ((:boolean nil) nil)) nil))

(define-regression commands.parser.argument-after-lisp-token.pin-2
    commands.parser.argument-after-lisp-token
  (:keyword :apple) (:boolean t))

(define-regression commands.tables.model.pin-1 commands.tables.model
  (:command-forest (:table nil nil) (:table nil nil) (:table nil nil) (:table nil nil)
                   (:table (2) t))
  ((:add-command 4 3 nil "Three" nil nil nil)
   (:add-menu-item 2 "Three" :command 0 nil nil nil)
   (:add-command 4 3 nil "Three" nil nil nil)))

(define-regression commands.menu.after-ignores-case.after-ignored
    commands.menu.after-ignores-case
    :same t)

(define-regression commands.tables.model.inheritance-depth-one
    commands.tables.model
    (:command-forest (:table nil nil) (:table (0) nil) (:table (5) nil))
    ((:add-command 0 0 nil nil nil nil nil)))

(define-regression commands.keystrokes.events.lookup-ignores-modifiers
    commands.keystrokes.events
    (:command-forest (:table nil nil)) ((:add-keystroke 0 :commands-x :command 0 nil)))

(define-regression commands.keystrokes.events.remove-leaves-menu-item
    commands.keystrokes.events
    (:command-forest (:table nil nil))
    ((:add-command 0 0 nil nil :commands-x nil nil) (:remove-command 0 0 nil)))

(define-regression commands.parser.keyword-arguments-as-typed.completed
    commands.parser.keyword-arguments-as-typed
  ((:abbreviated 3) (:abbreviated 12)) nil nil nil nil)

(define-regression commands.parser.keyword-arguments-as-typed.default-left-out
    commands.parser.keyword-arguments-as-typed
  ((:full nil) (:full 3)) t nil nil nil)

(define-regression commands.parser.keyword-arguments-as-typed.return-after-the-name
    commands.parser.keyword-arguments-as-typed
  ((:full 3)) nil nil t nil)

(define-regression commands.parser.keyword-arguments-as-typed.erased-before-another-accept
    commands.parser.keyword-arguments-as-typed
  ((:full 3)) nil t nil t)

(define-regression commands.parser.keyword-after-defaulted-arguments.completed
    commands.parser.keyword-after-defaulted-arguments
  (2) nil nil)

(define-regression commands.parser.keyword-after-defaulted-arguments.read
    commands.parser.keyword-after-defaulted-arguments
  (8 5 0) t nil)

(define-regression commands.parser.keyword-after-defaulted-arguments.typed
    commands.parser.keyword-after-defaulted-arguments
  (0 2 7) nil t)

(define-regression commands.strings.default-at-a-delimiter.member
    commands.strings.default-at-a-delimiter
  2 " x")

(define-regression commands.strings.default-at-a-delimiter.expression
    commands.strings.default-at-a-delimiter
  7 " x")

(define-regression commands.parser.argument-without-default-is-required.member
    commands.parser.argument-without-default-is-required
  2 "  :Style List")

(define-regression commands.strings.default-at-a-delimiter.position
    commands.strings.default-at-a-delimiter
  0 " ")

(define-regression commands.parser.presented-name-is-read-back.typed-pathname
    commands.parser.presented-name-is-read-back
  (#\a #\Space #\a) :pathname t)

(define-regression commands.parser.presented-name-is-read-back.typed-choice
    commands.parser.presented-name-is-read-back
  (#\a #\" #\a #\Space #\a) :choice t)

(define-regression commands.parser.presented-name-is-read-back.string
    commands.parser.presented-name-is-read-back
  (#\a #\" #\\) :string nil)

(define-regression commands.strings.quoted-words-as-on-genera.choice
    commands.strings.quoted-words-as-on-genera
  1 (#\Space))

(define-regression commands.parser.string-gives-what-the-line-gives.blank
    commands.parser.string-gives-what-the-line-gives
  ("a b" "b") "a b" t)

(define-regression commands.parser.string-gives-what-the-line-gives.first-word-only
    commands.parser.string-gives-what-the-line-gives
  ("a b" "b") "a" t)

(define-regression commands.strings.longest-choice.begins-a-longer-one
    commands.strings.longest-choice
  0)

(define-regression commands.parser.tab-completes-in-an-open-mark.mark-inside
    commands.parser.tab-completes-in-an-open-mark
  (#\a #\Space #\" #\a #\") 2)

(define-regression commands.parser.tab-completes-in-an-open-mark.behind-a-mark
    commands.parser.tab-completes-in-an-open-mark
  (#\a #\" #\Space #\a) 2)

(define-regression commands.parser.string-gives-what-the-line-gives.begins-a-longer-one
    commands.parser.string-gives-what-the-line-gives
  ("a" "a b") "a b" nil)

(define-regression commands.parser.string-gives-what-the-line-gives.falls-back
    commands.parser.string-gives-what-the-line-gives
  ("a" "a b") "a" t)

(define-regression commands.parser.unread-rest-is-an-error.no-argument
    commands.parser.unread-rest-is-an-error
  0 " x")

(define-regression commands.parser.unread-rest-is-an-error.integer
    commands.parser.unread-rest-is-an-error
  1 " x")

(define-regression commands.parser.unread-rest-is-an-error.string
    commands.parser.unread-rest-is-an-error
  2 " x")

(define-regression commands.parser.unread-rest-is-an-error.member
    commands.parser.unread-rest-is-an-error
  3 " x")

(define-regression commands.parser.unread-rest-is-an-error.boolean
    commands.parser.unread-rest-is-an-error
  4 " x")

(define-regression commands.parser.unread-rest-is-an-error.expression
    commands.parser.unread-rest-is-an-error
  5 " x")

(define-regression commands.parser.unread-rest-is-an-error.sequence
    commands.parser.unread-rest-is-an-error
  6 " x")

(define-regression commands.accept.unread-rest-of-a-single-value.field
    commands.accept.unread-rest-of-a-single-value
  0 " x" t)

(define-regression commands.accept.unread-rest-of-a-single-value.window
    commands.accept.unread-rest-of-a-single-value
  0 " x" nil)

(define-regression commands.accept.blanks-at-the-end-are-fine.string
    commands.accept.blanks-at-the-end-are-fine
  6 1 t)

(define-regression commands.accept.blanks-at-the-end-are-fine.window
    commands.accept.blanks-at-the-end-are-fine
  6 2 nil)

(define-regression commands.accept.blanks-at-the-end-are-fine.shorter-choice
    commands.accept.blanks-at-the-end-are-fine
  9 2 nil)

(define-regression commands.parser.string-gives-what-the-line-gives.word-begins-another
    commands.parser.string-gives-what-the-line-gives
  ("a b" "ab a") "a a" t)

(define-regression commands.parser.string-gives-what-the-line-gives.shorter-or-abbreviated
    commands.parser.string-gives-what-the-line-gives
  ("a" "ab b") "a b" t)

(define-regression commands.parser.string-gives-what-the-line-gives.fits-two-choices
    commands.parser.string-gives-what-the-line-gives
  ("a b" "ab b") "a" nil)

(define-regression commands.parser.string-gives-what-the-line-gives.abbreviates-the-shorter
    commands.parser.string-gives-what-the-line-gives
  ("ab" "ab a") "a" nil)

(define-regression commands.parser.string-gives-what-the-line-gives.begins-one-and-fits-another
    commands.parser.string-gives-what-the-line-gives
  ("a c a" "ab c") "a c" nil)

(define-regression commands.parser.string-gives-what-the-line-gives.last-word-only-begins
    commands.parser.string-gives-what-the-line-gives
  ("ab c" "a a") "a c" t)

(define-regression commands.parser.trailing-delimiter.no-more-keywords
    commands.parser.trailing-delimiter
  (:command-call (:required) (:keywords ((:boolean nil) nil) ((:string "") t)) nil))

(define-regression commands.accept.blank-behind-a-separator.window
    commands.accept.blank-behind-a-separator
  4 t nil nil)

(define-regression commands.accept.blank-behind-a-separator.argument
    commands.accept.blank-behind-a-separator
  5 t t t)

(define-regression commands.accept.blank-behind-a-separator.integer-argument
    commands.accept.blank-behind-a-separator
  0 t t nil)

(define-regression commands.accept.blank-behind-a-separator.single-choice
    commands.accept.blank-behind-a-separator
  7 t nil nil)

(define-regression commands.parser.string-gives-what-the-line-gives.blank-at-the-end
    commands.parser.string-gives-what-the-line-gives
  ("a" "a b") "a " nil)

(define-regression commands.errors.say-what-is-wrong.range
    commands.errors.say-what-is-wrong
  1 nil)

(define-regression commands.errors.say-what-is-wrong.choice
    commands.errors.say-what-is-wrong
  2 nil)

(define-regression commands.errors.say-what-is-wrong.several-choices
    commands.errors.say-what-is-wrong
  3 nil)

(define-regression commands.errors.say-what-is-wrong.rest-of-a-string
    commands.errors.say-what-is-wrong
  8 t)

(define-regression commands.errors.say-what-is-wrong.keyword
    commands.errors.say-what-is-wrong
  9 nil)

(define-regression commands.names.can-be-typed-once.disabled-in-the-table-itself
    commands.names.can-be-typed-once
  ((0 0)) ((0 1)) 0)

(define-regression commands.names.can-be-typed-once.in-both-tables
    commands.names.can-be-typed-once
  ((0 0) (1 1)) ((0 1) (2 2)) 4)
