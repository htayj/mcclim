(take-results)

(dolist (case '((:insert "abc def" ())
                (:beginning-of-line "abc def" ((:a :control)))
                (:end-of-line "abc def" ((:a :control) (:e :control)))
                (:forward-character "abc def" ((:a :control) (:f :control)))
                (:backward-character "abc def" ((:b :control)))
                (:forward-word "abc def ghi" ((:a :control) (:f :meta)))
                (:forward-word-twice "abc def ghi" ((:a :control) (:f :meta) (:f :meta)))
                (:backward-word "abc def" ((:b :meta)))
                (:backward-word-twice "abc def" ((:b :meta) (:b :meta)))
                (:forward-sexp "(a b) c" ((:a :control) (:f :control :meta)))
                (:backward-sexp "a (b c)" ((:b :control :meta)))
                (:beginning-of-buffer "abc def" ((:< :meta)))
                (:end-of-buffer "abc def" ((:< :meta) (:> :meta)))
                (:delete-character "abc" ((:a :control) (:d :control)))
                (:delete-character-at-end "abc" ((:d :control)))
                (:rubout-character "abc" ((:rubout)))
                (:rubout-at-start "abc" ((:a :control) (:rubout)))
                (:delete-word "abc def" ((:a :control) (:d :meta)))
                (:rubout-word "abc def" ((:rubout :meta)))
                (:delete-sexp "(a b) c" ((:a :control) (:k :control :meta)))
                (:control-meta-d "(a b) c" ((:a :control) (:d :control :meta)))
                (:rubout-sexp "a (b c)" ((:rubout :control :meta)))
                (:kill-line "abc def" ((:b :meta) (:k :control)))
                (:kill-line-at-start "abc def" ((:a :control) (:k :control)))
                (:clear-input "abc def" ((:clear-input)))
                (:make-parentheses "abc" ((:|(| :meta)))
                (:control-parenthesis "abc" ((:|(| :control)))
                (:transpose-characters "abc" ((:t :control)))
                (:transpose-characters-middle "abc" ((:b :control) (:t :control)))
                (:transpose-words "abc def" ((:b :meta) (:t :meta)))
                (:transpose-sexps "(a) (b)" ((:b :control :meta) (:t :control :meta)))
                (:upcase-word "abc def" ((:a :control) (:u :meta)))
                (:downcase-word "ABC DEF" ((:a :control) (:l :meta)))
                (:capitalize-word "abc def" ((:a :control) (:c :meta)))
                (:yank "abc def" ((:rubout :meta) (:a :control) (:y :control)))
                (:yank-next "abc def" ((:rubout :meta) (:rubout :meta)
                                       (:y :control) (:y :meta)))
                (:history-yank "abc" ((:y :control :meta)))
                (:show-arglist "car" ((:a :control :shift)))
                (:show-value "*print-base*" ((:v :control :shift)))
                (:show-documentation "car" ((:d :control :shift)))
                (:scroll-forward "abc" ((:v :control)))
                (:scroll-backward "abc" ((:v :meta)))
                (:numeric-forward "abcdef" ((:a :control) (:|3| :control) (:f :control)))
                (:numeric-delete "abcdef" ((:a :control) (:|2| :control) (:d :control)))
                (:numeric-backward "abcdef" ((:- :control) (:|2| :control) (:f :control)))
                (:forward-sexp-atom "foo-bar baz" ((:a :control) (:f :control :meta)))
                (:forward-sexp-dot "foo.bar baz" ((:a :control) (:f :control :meta)))
                (:forward-sexp-quote "'(a b) c" ((:a :control) (:f :control :meta)))
                (:forward-sexp-function "#'car x" ((:a :control) (:f :control :meta)))
                (:forward-sexp-string "x \"a b\" c"
                 ((:a :control) (:f :control :meta) (:f :control :meta)))
                (:forward-sexp-nested "(a (b c) d) e" ((:a :control) (:f :control :meta)))
                (:forward-sexp-unbalanced "(a b" ((:a :control) (:f :control :meta)))
                (:forward-sexp-count "a b c d"
                 ((:a :control) (:|2| :control) (:f :control :meta)))
                (:forward-sexp-minus "a b c d"
                 ((:|2| :control) (:- :control) (:f :control :meta)))
                (:forward-sexp-vector "#(a b) c" ((:a :control) (:f :control :meta)))
                (:forward-sexp-parenthesis-in-string "(\"a)\" b) c"
                 ((:a :control) (:f :control :meta)))
                (:backward-sexp-quote "'(a b) c" ((:b :control :meta) (:b :control :meta)))
                (:backward-sexp-parenthesis-in-string "(\"a)\" b) c"
                 ((:b :control :meta) (:b :control :meta)))
                (:backward-sexp-unbalanced "(a b" ((:b :control :meta) (:b :control :meta)))
                (:delete-sexp-twice "a (b c) d"
                 ((:a :control) (:k :control :meta) (:k :control :meta) (:e :control) (:y :control)))
                (:rubout-sexp-twice "a (b c) d"
                 ((:rubout :control :meta) (:rubout :control :meta) (:a :control) (:y :control)))
                (:make-parentheses-count "abc" ((:a :control) (:|3| :control) (:|(| :meta)))
                (:transpose-sexps-at-end "(a) (b)" ((:t :control :meta)))
                (:transpose-sexps-adjacent "(a)(b)" ((:b :control :meta) (:t :control :meta)))
                (:transpose-sexps-two-spaces "(a)  (b)"
                 ((:b :control :meta) (:t :control :meta)))
                (:transpose-words-at-start "abc def" ((:a :control) (:t :meta)))
                (:transpose-words-at-end "abc def" ((:t :meta)))
                (:transpose-words-inside "abc def" ((:b :control) (:t :meta)))
                (:transpose-words-hyphen "abc-def" ((:b :control) (:t :meta)))
                (:transpose-words-comma "abc, def" ((:b :meta) (:t :meta)))
                (:upcase-word-hyphen "fOO-bAR bAZ" ((:a :control) (:u :meta)))
                (:upcase-word-count "fOO bAR bAZ" ((:a :control) (:|2| :control) (:u :meta)))
                (:upcase-word-minus "fOO bAR bAZ" ((:|2| :control) (:- :control) (:u :meta)))
                (:upcase-word-count-too-large "fOO bAR"
                 ((:a :control) (:|9| :control) (:u :meta)))
                (:capitalize-word-inside "fOO bAR" ((:a :control) (:f :control) (:c :meta)))
                (:capitalize-word-count-too-large "fOO bAR"
                 ((:a :control) (:|9| :control) (:c :meta)))
                (:capitalize-word-minus "fOO bAR" ((:|1| :control) (:- :control) (:c :meta)))
                (:numeric-two-digits "abcdefghijklmnop"
                 ((:a :control) (:|1| :control) (:|2| :control) (:f :control)))
                (:numeric-meta "abcdef" ((:a :control) (:|3| :meta) (:f :control)))
                (:numeric-universal-twice "abcdefghijklmnopqrstuvwxyz"
                 ((:a :control) (:u :control) (:u :control) (:f :control)))
                (:numeric-digit-then-universal "abcdefghijklmnop"
                 ((:a :control) (:|3| :control) (:u :control) (:f :control)))
                (:numeric-digit-then-minus "abcdef"
                 ((:|2| :control) (:- :control) (:f :control)))
                (:numeric-minus "abcdef" ((:- :control) (:f :control)))
                (:numeric-zero "abcdef" ((:a :control) (:|0| :control) (:f :control)))
                (:numeric-abort "abcdef"
                 ((:a :control) (:|3| :control) (:g :control) (:f :control)))
                (:numeric-minus-delete "abcdef" ((:b :control) (:- :control) (:d :control)))
                (:numeric-typed "ab" ((:a :control) (:|3| :control)))
                (:numeric-typed-minus "ab" ((:a :control) (:- :control)))
                (:kill-digit-kill "ab cd ef gh"
                 ((:a :control) (:d :meta) (:|2| :control) (:d :meta) (:e :control) (:y :control)))
                (:counted-delete "abcdefg"
                 ((:a :control) (:|4| :control) (:d :control) (:e :control) (:y :control)))
                (:counted-delete-twice "hijklmn"
                 ((:a :control) (:|2| :control) (:d :control) (:|2| :control) (:d :control) (:e :control) (:y :control) (:y :meta)))
                (:counted-delete-after-kill "tt uu vv"
                 ((:a :control) (:d :meta) (:|2| :control) (:d :control) (:e :control) (:y :control)))
                (:counted-rubout "uvwxyz"
                 ((:|2| :control) (:rubout) (:a :control) (:y :control)))
                (:counted-rubout-after-kill "ww xx yy"
                 ((:rubout :meta) (:|2| :control) (:rubout) (:a :control) (:y :control)))
                (:delete-after-kill "tt uu vv"
                 ((:a :control) (:d :meta) (:d :control) (:e :control) (:y :control)))
                (:yank-after-yank-next "dd ee ff"
                 ((:a :control) (:d :meta) (:e :control) (:rubout :meta) (:y :control) (:y :meta) (:a :control) (:y :control)))
                (:yank-count "kk ll mm"
                 ((:a :control) (:d :meta) (:e :control) (:rubout :meta) (:|2| :control) (:y :control)))
                (:forward-word-punctuation "abc-def ghi" ((:a :control) (:f :meta)))))
  (probe (name-of "editor" (first case))
    (edited-text (second case) (third case))))

(take-results)
