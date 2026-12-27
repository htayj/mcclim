(defpackage #:shown-setters-probe
  (:use #:clim #:clim-lisp))

(in-package #:shown-setters-probe)

(defvar *large* (make-text-style :fix :roman 24))
(defvar *bold* (make-text-style :fix :bold 16))

(define-application-frame shown-setters-probe ()
  ((label :initarg :label :reader first-label)
   (ink :initarg :ink :reader canvas-ink)
   (lines :initarg :lines :reader canvas-lines)
   (steps :initarg :steps :initform '() :accessor remaining-steps))
  (:menu-bar nil)
  (:panes (canvas (make-pane 'application-pane
                             :foreground (canvas-ink *application-frame*)
                             :scroll-bars nil :display-function 'display-lines))
          (changing push-button :label (first-label *application-frame*))
          (next push-button :label "Next" :activate-callback 'next-step)
          (quit push-button :label "Quit" :activate-callback 'leave))
  (:layouts (default (vertically (:width 640 :height 300)
                       (240 canvas)
                       (60 (horizontally () changing next quit))))))

(defun display-lines (frame stream)
  (loop for (line text-style) in (canvas-lines frame)
        do (if text-style
               (with-text-style (stream text-style)
                 (write-line line stream))
               (write-line line stream))))

(defun named (frame name)
  (find-pane-named frame name))

(defun place (pane window)
  (with-bounding-rectangle* (left top right bottom) pane
    (mapcar #'round
            (multiple-value-list
             (transform-position (climi::sheet-delta-transformation pane window)
                                 (/ (+ left right) 2) (/ (+ top bottom) 2))))))

(defun note-places (frame event)
  "Log the size of the window and the middle of each button in it."
  (gui-log:note "~A~{ ~D~}" event
                (append (multiple-value-list
                         (bounding-rectangle-size (frame-top-level-sheet frame)))
                        (loop for name in '(changing next quit)
                              append (place (named frame name) (frame-top-level-sheet frame))))))

(defun next-step (gadget)
  (let ((frame (pane-frame gadget)))
    (funcall (pop (remaining-steps frame)) frame)))

(defun leave (gadget)
  (frame-exit (pane-frame gadget)))

(defun long-label (frame)
  (setf (gadget-label (named frame 'changing)) "a label that is much longer")
  (note-places frame "LONG"))

(defun red (frame)
  (setf (pane-foreground (named frame 'canvas)) +red+)
  (note-places frame "RED"))

(defun large-line (frame)
  (setf (pane-text-style (named frame 'canvas)) *large*)
  (write-line "two" (named frame 'canvas))
  (note-places frame "LARGE"))

(defun change-in-another-process (frame)
  (clim-sys:make-process
   (lambda ()
     (setf (gadget-label (named frame 'changing)) "short"
           (pane-foreground (named frame 'canvas)) +blue+
           (pane-text-style (named frame 'canvas)) *bold*)
     (note-places frame "OTHER"))))

(defun bold-line (frame)
  (write-line "three" (named frame 'canvas))
  (note-places frame "BOLD"))

(defmethod run-frame-top-level :before ((frame shown-setters-probe) &key)
  (enable-frame frame)
  (note-places frame "SHOWN"))

(defun run (&rest initargs)
  (run-frame-top-level (apply #'make-application-frame 'shown-setters-probe initargs)))

(run :label "a" :ink +black+ :lines '(("one" nil))
     :steps (list 'long-label 'red 'large-line 'change-in-another-process 'bold-line))
(run :label "short" :ink +blue+
     :lines `(("one" nil) ("two" ,*large*) ("three" ,*bold*)))
