;;;; What scripts/lint checks. A rule is off only for the reason given here. Code that is
;;;; right as it stands says so in place: ;; mallet:suppress RULE -- why. The findings that
;;;; upstream left in files that this fork has not changed are in scripts/lint-known.txt.
(:mallet-config
 (:extends :default)
 (:enable :unused-loop-variables)
 ;; The Listener, macros with constant arguments, and tests need EVAL.
 (:disable :no-eval)
 ;; These two do not see uses in the other files of a package.
 (:disable :unused-imported-symbols)
 (:disable :unused-local-nicknames)
 ;; The specification prescribes such lambda lists.
 (:disable :mixed-optional-and-key)
 ;; Style only.
 (:disable :needless-let*)
 ;; Not part of any system that we build, or examples in the text of manuals.
 (:ignore "Auxiliary/**/*.lisp" "Auxiliary/**/*.asd"
          "Documentation/**/*.lisp" "Documentation/**/*.asd")
 ;; Written with tabs and one-armed IFs throughout.
 (:for-paths ("Applications/Scigraph/")
   (:disable :no-tabs)
   (:disable :trailing-whitespace)
   (:disable :missing-else))
 ;; They ask whether something fails, and clean up.
 (:for-paths ("Tests/" "Tools/")
   (:disable :no-ignore-errors))
 ;; WITH-BRUSHES uses the variables around it by name; the box layout picks the major or
 ;; the minor of two values with (LAMBDA (MAJOR MINOR) ...).
 (:for-paths ("Extensions/render/image.lisp" "Extensions/render/vectors.lisp"
              "Toolkits/CLIM/panes/composition.lisp")
   (:disable :unused-variables)
   (:disable :unused-loop-variables)))
