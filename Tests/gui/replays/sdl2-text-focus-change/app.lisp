(defpackage #:sdl2-text-probe
  (:use #:clim #:clim-lisp #:clim-extensions)
  (:export #:log-probe #:hold-events))

(in-package #:sdl2-text-probe)

(defun log-probe (control &rest arguments)
  (format *trace-output* "~&PROBE ~?~%" control arguments)
  (finish-output *trace-output*))

(defun hold-events ()
  (log-probe "holding"))

(when (find-package "MCCLIM-SDL2")
  (load (merge-pathnames "../sdl2-text-focus-change/watch-text.lisp" *load-truename*)))

(defvar *changing-focus* nil)

(defclass typing-pane (basic-pane) ())

(defmethod climi::note-input-focus-changed :after ((pane typing-pane) (state (eql t)))
  (when *changing-focus*
    (hold-events)))

(defmethod handle-event ((pane typing-pane) (event key-press-event))
  (let ((character (keyboard-event-character event)))
    (when (and character (graphic-char-p character))
      (log-probe "typed ~A as a key" character))))

(defmethod handle-event ((pane typing-pane) (event climi::window-ime-commit-event))
  (log-probe "typed ~A as text" (climi::ime-text event)))

(defun change-focus (pane)
  (let ((*changing-focus* t))
    (setf (climi::port-keyboard-input-focus (port pane))
          (find-pane-named (pane-frame pane) 'other))))

(defun toggle-text (pane)
  (let ((port (port pane)))
    (climi::set-mirror-ime port pane (not (climi::ime-enabled-p port)))
    (log-probe "text ~:[off~;on~]" (climi::ime-enabled-p port))))

(defmethod handle-event ((pane typing-pane) (event pointer-button-press-event))
  (let ((button (pointer-event-button event)))
    (cond ((eql button +pointer-left-button+) (change-focus pane))
          ((eql button +pointer-middle-button+) (toggle-text pane))
          ((eql button +pointer-right-button+) (frame-exit (pane-frame pane))))))

(define-application-frame sdl2-text-probe ()
  ()
  (:pretty-name "McCLIM Text Probe")
  (:menu-bar nil)
  (:panes (first (make-pane 'typing-pane :background +beige+))
          (other (make-pane 'typing-pane :background +light-blue+)))
  (:layouts (default (vertically () (1/2 first) (1/2 other)))))

(run-frame-top-level
 (make-application-frame 'sdl2-text-probe :width 400 :height 300))
