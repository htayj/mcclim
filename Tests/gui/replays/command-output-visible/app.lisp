(defpackage #:command-output-probe
  (:use #:clim #:clim-lisp))

(in-package #:command-output-probe)

(defun log-probe (control &rest arguments)
  (format *trace-output* "~&PROBE ~?~%" control arguments)
  (finish-output *trace-output*))

(defun button (label function)
  (make-pane 'push-button :label label
             :activate-callback (lambda (gadget)
                                  (declare (ignore gadget))
                                  (funcall function))))

(define-application-frame command-output-probe ()
  ((record :initform nil :accessor record))
  (:pretty-name "Command output probe")
  (:command-table (command-output-probe :inherit-from (global-command-table)))
  (:panes (canvas :application :scroll-bars nil :display-time nil)
          (other :application :scroll-bars nil :display-time nil)
          (draw (button "Draw" 'com-draw))
          (erase (button "Erase" 'com-erase))
          (add (button "Add" 'com-add))
          (elsewhere (button "Elsewhere" 'com-elsewhere))
          (flush (button "Flush" 'com-flush))
          (quit (button "Quit" 'com-quit)))
  (:layouts (default (vertically ()
                       (200 (horizontally () (300 canvas) (300 other)))
                       (40 (horizontally ()
                             (100 draw) (100 erase) (100 add)
                             (100 elsewhere) (100 flush) (100 quit)))))))

(defun draw (pane)
  (draw-rectangle* pane 20 20 120 120 :ink +red+))

(defun pane (name)
  (find-pane-named *application-frame* name))

(define-command-output-probe-command (com-draw :menu "Draw") ()
  (setf (record *application-frame*)
        (with-new-output-record (t)
          (draw *standard-output*)))
  (log-probe "draw"))

(define-command-output-probe-command (com-erase :menu "Erase") ()
  (erase-output-record (record *application-frame*) *standard-output*)
  (log-probe "erase"))

(define-command-output-probe-command (com-add :menu "Add") ()
  (stream-add-output-record *standard-output* (record *application-frame*))
  (log-probe "add"))

(define-command-output-probe-command (com-elsewhere :menu "Elsewhere") ()
  (draw (pane 'other))
  (log-probe "elsewhere"))

(define-command-output-probe-command com-flush ()
  (finish-output (pane 'canvas))
  (finish-output (pane 'other))
  (log-probe "flush"))

(define-command-output-probe-command (com-batch :menu "Batch") ()
  (setf (medium-buffering-output-p *standard-output*) t)
  (draw *standard-output*)
  (log-probe "batch"))

(define-command-output-probe-command (com-show :menu "Show") ()
  (finish-output *standard-output*)
  (setf (medium-buffering-output-p *standard-output*) nil)
  (log-probe "show"))

(define-command-output-probe-command (com-reset :menu "Reset") ()
  (window-clear (pane 'canvas))
  (window-clear (pane 'other))
  (finish-output (pane 'canvas))
  (finish-output (pane 'other))
  (log-probe "reset"))

(define-command-output-probe-command com-quit ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'command-output-probe))
(log-probe "stopped")
