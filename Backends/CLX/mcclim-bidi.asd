(in-package #:asdf-user)

(defsystem "mcclim-bidi"
  :description "Analyze the writing directions in a string."
  :depends-on ("alexandria" "cl-unicode")
  :components ((:file "bidi")))
