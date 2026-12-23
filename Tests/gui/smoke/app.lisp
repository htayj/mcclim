(defpackage "GUI-SMOKE"
  (:use "CLIM" "CLIM-LISP"))

(in-package "GUI-SMOKE")

(defun report (control &rest arguments)
  (format *trace-output* "~&SMOKE ~?~%" control arguments)
  (finish-output *trace-output*))

(define-application-frame smoke ()
  ((colour :initform +red+ :accessor colour))
  (:pretty-name "McCLIM GUI smoke test")
  (:panes (canvas :application :display-function 'display :scroll-bars nil)
          (listener :interactor :scroll-bars nil))
  (:layouts (default (vertically () (200 canvas) (100 listener))))
  (:menu-bar nil))

(define-presentation-type swatch ())

(defun display (frame pane)
  (with-output-as-presentation (pane 'the-swatch 'swatch)
    (draw-rectangle* pane 20 20 120 120 :ink (colour frame))))

(define-smoke-command (com-paint :name t) ((swatch 'swatch :gesture :select))
  (declare (ignore swatch))
  (setf (colour *application-frame*) +blue+)
  (report "painted"))

(define-smoke-command (com-quit :name t) ()
  (report "quit")
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'smoke :width 400 :height 300))
(report "stopped")
