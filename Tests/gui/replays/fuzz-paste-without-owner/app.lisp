;;; Known failure. A middle click on a text field asks for the primary selection. If
;;; no client owns it, the X server answers with the property None, for which
;;; FIND-OUTSTANDING-REQUEST in Backends/CLX/clipboard.lisp finds no request, and the
;;; application waits forever.
(defvar *fuzz-known-failure* "REQUEST-SELECTION")
(defvar *fuzz-examples* '("calculator-app"))
(load (merge-pathnames "../fuzz-examples/app.lisp" *load-truename*))
