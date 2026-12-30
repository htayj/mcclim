(cl:in-package #:clim-properties)

(define-regression presentations.type-of.names-and-parents.unregistered-classes
    presentations.type-of.names-and-parents
  0 2)

(define-regression presentations.subtypep.and-reflexive.pin-1
    presentations.subtypep.and-reflexive
  (:ptyped (:ptype-and (:ptype :boolean) (:ptype-satisfies :anything)) nil))

(define-regression presentations.subtypep.and-below-second.pin-1
    presentations.subtypep.and-below-second
  (:ptyped (:ptype-range :integer nil nil) 1)
  (:ptyped (:ptype-range :integer nil 2) 1 2))

(define-regression presentations.subtypep.exclusive-integer-bound.pin-1
    presentations.subtypep.exclusive-integer-bound
  0 0 :rational)

(define-regression presentations.subtypep.integer-ratio-bound.pin-1
    presentations.subtypep.integer-ratio-bound
  0 0 :ratio)

(define-regression presentations.subtypep.covering-or.pin-1
    presentations.subtypep.covering-or
  0 0 0)

(define-regression presentations.subtypep.or-never-denies.pin-1
    presentations.subtypep.or-never-denies
  (:ptyped (:ptype-range :integer nil nil) 1)
  (:ptyped (:ptype :string) "a")
  (:ptyped (:ptype-range :ratio nil nil) 1/2))

(define-regression presentations.typep.not-satisfies.pin-1
    presentations.typep.not-satisfies
  (:ptyped (:ptype-range :integer nil nil) 1))

(define-regression presentations.typep.not-abbreviation.pin-1
    presentations.typep.not-abbreviation
  (:ptyped (:ptype-choice :member :red) :red)
  0)

(define-regression presentations.round-trip.character.pin-1
    presentations.round-trip.character
  (:ptyped (:ptype :character) #\a))

(define-regression presentations.round-trip.string-with-quotes.pin-1
    presentations.round-trip.string-with-quotes
  (:ptyped (:ptype :string) "\""))

(define-regression presentations.round-trip.subset-alist.pin-1
    presentations.round-trip.subset-alist
  (:ptyped (:ptype-choice :subset-alist (:pentry :dotted "one" 1)) (:pvalue-list 1)))

(define-regression presentations.rejects.empty-sequences.pin-1
    presentations.rejects.empty-sequences
  (:ptyped (:ptype-range :integer nil nil) 1))

(define-regression presentations.rejects.empty-subsets.pin-1
    presentations.rejects.empty-subsets
  (:ptyped (:ptype-choice :subset :red :redder) (:pvalue-list :red :redder)))

(define-regression presentations.rejects.empty-subsets.pin-2
    presentations.rejects.empty-subsets
  (:ptyped (:ptype-choice :subset :red) (:pvalue-list :red)))

(define-regression presentations.round-trip.other-separators.pin-1
    presentations.round-trip.other-separators
  (:ptyped (:ptype-sequence (:ptype-range :integer nil nil)) (:pvalue-list 1 1))
  #\Space)

(define-regression presentations.round-trip.other-separators.pin-2
    presentations.round-trip.other-separators
  (:ptyped (:ptype-sequence (:ptype-range :integer nil nil)) (:pvalue-list 1 1))
  #\|)

(define-regression presentations.round-trip.or-with-numeric-strings.pin-1
    presentations.round-trip.or-with-numeric-strings
  (:ptyped (:ptype-range :integer nil nil) 1))

(define-regression presentations.prints.names-with-separators.pin-1
    presentations.prints.names-with-separators
  "a,b" :member-sequence)

(define-regression presentations.prints.names-with-separators.pin-2
    presentations.prints.names-with-separators
  "a,b" :subset-sequence)

(define-regression presentations.any-text.expression.pin-1
    presentations.any-text.expression
  "")

(define-regression presentations.any-text.expression.pin-2
    presentations.any-text.expression
  "(")

(define-regression presentations.translators.nil-priority.computed
    presentations.translators.nil-priority 0)

(define-regression presentations.translators.test-any-gesture.pin-1
    presentations.translators.test-any-gesture
  (:ptranslator (:ptype :integer) (:ptype :integer) 0 t t nil 0)
  :left 0)

(define-regression presentations.translators.test-from-parameters.pin-1
    presentations.translators.test-from-parameters
  (:ptranslator (:ptype :integer) (:ptype :integer) 0 :select t nil 0)
  (:ptyped (:ptype-range :integer nil 2) 1 2)
  0)

(define-regression presentations.translators.test-context-parameters.pin-1
    presentations.translators.test-context-parameters
  (:ptranslator (:ptype :integer) (:ptype :integer) 0 :select t nil 0)
  (:ptyped (:ptype-range :integer nil 2) 1 2)
  0)

(define-regression presentations.subtypep.implies-typep.integer-ignores-high-bound
    presentations.subtypep.implies-typep
    (:ptyped (:ptype :real) 0.0d0) (:ptyped (:ptype-range :real nil -1) -2 -1))

(define-regression presentations.translators.menu-context.outer
    presentations.translators.menu-context (integer 0 9))

(define-regression presentations.translators.applicable.low-order-priority-ignored
    presentations.translators.applicable
    ((:ptranslator (:ptype :t) (:ptype :integer) 0 :select t nil 0))
    ((:ptranslator (:ptype :t) (:ptype :integer) 1 :select t nil 0)) 0 :integer :integer
    :integer)

(define-regression presentations.specifier.expansion-idempotent.member-tested-with-eq
    presentations.specifier.expansion-idempotent
    (:ptyped (:ptype-choice :member-sequence "a") "a"))

(define-regression presentations.round-trip.expression.numbers-read-in-octal
    presentations.round-trip.expression
    8 :t)

(define-regression presentations.round-trip.nested-sequence.sequence-printed-with-semicolons
    presentations.round-trip.nested-sequence
    (:ptyped (:ptype-sequence (:ptype-sequence (:ptype-range :integer nil nil)))
     (:pvalue-list (:pvalue-list 1 1))))

(define-regression presentations.translators.applicable.tester-ignored
    presentations.translators.applicable
    nil ((:ptranslator (:ptype :integer) (:ptype :integer) 0 :select nil nil 0)) 0 :integer
    :integer :integer)

(define-regression presentations.translators.find-meta-types.translator-cache-kept
    presentations.translators.find-meta-types
    (:ptyped (:ptype :string) "") (:ptyped (:ptype :float) 0.0d0))

(define-regression presentations.describe.names-the-bounds.description-drops-the-high-bound
    presentations.describe.names-the-bounds
    (:ptyped (:ptype-range :integer nil 2) 1 2))

(define-regression presentations.translators.ties.redefined
    presentations.translators.ties
  ((:define 0 0) (:define 0 1) (:define 0 0)) 0)

(define-regression presentations.translators.ties.removed-and-defined-again
    presentations.translators.ties
  ((:define 0 0) (:define 0 1) (:remove 0 0) (:define 0 0)) 0)

(define-regression presentations.translators.ties.own-table-first
    presentations.translators.ties
  ((:define 1 2) (:define 2 4) (:define 0 1)) 3)

(define-regression presentations.translators.argument-names.mixed-case
    presentations.translators.argument-names 3 4)

(define-regression presentations.translators.identity.application-first
    presentations.translators.identity
  1 :same t)

(define-regression presentations.translators.identity.symbol-as-expression
    presentations.translators.identity
  0 expression nil)

(define-regression presentations.translators.identity.expression-for-anything
    presentations.translators.identity
  7 t nil)

(define-regression presentations.translators.identity.form-stays-unquoted
    presentations.translators.identity
  10 form nil)

(define-regression presentations.translators.nested-contexts.outer-has-higher-priority
    presentations.translators.nested-contexts
  ((:ptranslator (:ptype :integer) (:ptype :rational) 0 :select t t 0)
   (:ptranslator (:ptype :integer) (:ptype :real) 1 :select t t 0))
  ((:integer 1)) (:rational :real))

(define-regression presentations.translators.nested-contexts.inner-at-a-tie
    presentations.translators.nested-contexts
  ((:ptranslator (:ptype :integer) (:ptype :rational) 0 :select t t 0)
   (:ptranslator (:ptype :integer) (:ptype :real) 0 :select t t 0))
  ((:integer 1)) (:rational :real))

(define-regression presentations.translators.nested-contexts.superior-with-the-same-box
    presentations.translators.nested-contexts
  ((:ptranslator (:ptype :integer) (:ptype :real) 0 :select t t 0)
   (:ptranslator (:ptype :rational) (:ptype :real) 2 :select t t 0))
  ((:rational 1) (:integer 1)) (:real))

(define-regression presentations.translators.nested-contexts.first-in-a-context-counts
    presentations.translators.nested-contexts
  ((:ptranslator (:ptype :integer) (:ptype :ratio) 1 :select t t 0)
   (:ptranslator (:ptype :integer) (:ptype :real) 0 :select t t 0)
   (:ptranslator (:ptype :number) (:ptype :real) 2 :select t t 0))
  ((:integer 1)) (:ratio :real))

(define-regression presentations.translators.nested-contexts.larger-presentation
    presentations.translators.nested-contexts
  ((:ptranslator (:ptype :integer) (:ptype :real) 0 :select t t 0)
   (:ptranslator (:ptype :rational) (:ptype :real) 2 :select t t 0))
  ((:rational 2) (:integer 1)) (:real))

(define-regression presentations.translators.nested-contexts.small-for-the-outer-context
    presentations.translators.nested-contexts
  ((:ptranslator (:ptype :ratio) (:ptype :ratio) 0 :select t t 0)
   (:ptranslator (:ptype :integer) (:ptype :integer) 0 :select t t 0))
  ((:integer 1) (:ratio 2)) (:ratio :integer))

(define-regression presentations.translators.nested-contexts.large-for-the-only-context
    presentations.translators.nested-contexts
  ((:ptranslator (:ptype :ratio) (:ptype :ratio) 0 :select t t 0)
   (:ptranslator (:ptype :integer) (:ptype :integer) 0 :select t t 0))
  ((:integer 1) (:ratio 2)) (:ratio))

(define-regression presentations.translators.nested-contexts.small-for-the-inner-context
    presentations.translators.nested-contexts
  ((:ptranslator (:ptype :ratio) (:ptype :ratio) 0 :select t t 0)
   (:ptranslator (:ptype :integer) (:ptype :integer) 0 :select t t 0))
  ((:integer 1) (:ratio 2)) (:integer :ratio))

(define-regression presentations.translators.nested-contexts.size-before-priority
    presentations.translators.nested-contexts
  ((:ptranslator (:ptype :ratio) (:ptype :ratio) 10 :select t t 0)
   (:ptranslator (:ptype :integer) (:ptype :integer) 1 :select t t 0))
  ((:integer 1) (:ratio 2)) (:ratio :integer))

(define-regression presentations.translators.nested-contexts.same-size-in-another-shape
    presentations.translators.nested-contexts
  ((:ptranslator (:ptype :ratio) (:ptype :ratio) 0 :select t t 0)
   (:ptranslator (:ptype :integer) (:ptype :integer) 1 :select t t 0))
  ((:integer 3) (:ratio 2)) (:ratio :integer))

(define-regression presentations.round-trip.or.first-type-reads-one-word
    presentations.round-trip.or
  (:ptyped (:ptype-or (:ptype :keyword)
                      (:ptype-choice :member-alist (:pentry :listed "one more" 2)))
   2))

(define-regression presentations.method.type-argument-has-any-name.kind
    presentations.method.type-argument-has-any-name
  kind "inch" "-")
