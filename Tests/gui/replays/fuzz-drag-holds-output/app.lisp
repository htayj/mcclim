;;; Known failure. INVOKE-DRAG-AND-DROP in
;;; Toolkits/CLIM/presentations/drag-and-drop.lisp calls the body of the translator
;;; while the output is held back. This example's translator waits there for another
;;; input, and until it comes the window is not repainted.
(defvar *fuzz-examples* '("pixmaps"))
(load (merge-pathnames "../fuzz-examples/app.lisp" *load-truename*))
