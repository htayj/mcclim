(defpackage #:scroller-contents-probe
  (:use #:clim #:clim-lisp))

(in-package #:scroller-contents-probe)

(define-application-frame scroller-contents-probe ()
  ((contents :initarg :contents :reader first-contents)
   (label :initarg :label :reader first-label)
   (steps :initarg :steps :initform '() :accessor remaining-steps))
  (:menu-bar nil)
  (:panes (short :application :scroll-bars nil :borders nil :display-time t
                              :display-function 'display-short)
          (tall :application :scroll-bars nil :borders nil :display-time t
                             :display-function 'display-tall)
          (note (make-clim-stream-pane :label (first-label *application-frame*)
                                       :scroll-bars nil :borders nil))
          (next push-button :label "Next" :activate-callback 'next-step)
          (quit push-button :label "Quit" :activate-callback 'leave))
  (:layouts (default (vertically (:width 400 :height 400)
                       (200 (scrolling (:scroll-bars t :name 'scroller)
                              (find-named-pane (first-contents *application-frame*))))
                       (120 note)
                       (80 (horizontally () (200 next) (200 quit)))))))

(defun find-named-pane (name)
  (cdr (assoc name (climi::frame-panes-for-layout *application-frame*))))

(defun display-short (frame stream)
  (declare (ignore frame))
  (draw-rectangle* stream 10 10 60 60 :ink +blue+))

(defun display-tall (frame stream)
  (declare (ignore frame))
  (draw-rectangle* stream 10 10 60 60 :ink +red+)
  (draw-rectangle* stream 500 900 600 1000 :ink +green+))

(defun next-step (gadget)
  (let ((frame (pane-frame gadget)))
    (funcall (pop (remaining-steps frame)) frame)))

(defun leave (gadget)
  (frame-exit (pane-frame gadget)))

(defun exchange (frame)
  (setf (silica:pane-contents (find-pane-named frame 'scroller)) (find-named-pane 'tall))
  (gui-log:note "EXCHANGED"))

(defun label-in-another-process (frame)
  (let ((stream (climi::find-pane-of-type (find-pane-named frame 'note) 'clim-stream-pane)))
    (clim-sys:make-process
     (lambda ()
       (setf (window-label stream) "a much longer label")
       (gui-log:note "LABELLED")))))

(defun run (&rest initargs)
  (run-frame-top-level (apply #'make-application-frame 'scroller-contents-probe initargs)))

(run :contents 'short :label "label" :steps (list 'exchange 'label-in-another-process))
(gui-log:note "FIRST ENDED")
(run :contents 'tall :label "a much longer label")
