(defpackage #:gadget-setters-probe
  (:use #:clim #:clim-lisp))

(in-package #:gadget-setters-probe)

(define-application-frame gadget-setters-probe ()
  ((ink :initarg :ink :reader first-ink)
   (orientation :initarg :orientation :reader first-orientation)
   (alignment :initarg :alignment :reader first-alignment)
   (active :initarg :active :reader first-active)
   (columns :initarg :columns :reader first-columns)
   (steps :initarg :steps :initform '() :accessor remaining-steps))
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil :display-function 'display-lines)
          (box (make-pane 'radio-box :choices '("one" "two" "three")
                                     :orientation (first-orientation *application-frame*)))
          (slider (make-pane 'slider :min-value 0 :max-value 9 :value 3 :show-value-p t
                                     :orientation (first-orientation *application-frame*)))
          (editor (make-pane :text-editor :value "text" :nlines 2
                                          :ncolumns (first-columns *application-frame*)))
          (changing push-button :label "ab" :align-x (first-alignment *application-frame*)
                                :active (first-active *application-frame*))
          (next push-button :label "Next" :activate-callback 'next-step)
          (quit push-button :label "Quit" :activate-callback 'leave))
  (:layouts (default (vertically (:width 640 :height 400)
                       (80 canvas)
                       (180 (horizontally () box slider +fill+))
                       (80 (horizontally () editor +fill+))
                       (60 (horizontally () (300 changing) (150 next) (150 quit)))))))

(defun display-lines (frame stream)
  (with-drawing-options (stream :ink (first-ink frame))
    (write-line "first line" stream))
  (write-line "second line" stream))

(defun named (name)
  (find-pane-named *application-frame* name))

(defun place (pane window)
  (with-bounding-rectangle* (left top right bottom) pane
    (mapcar #'round
            (multiple-value-list
             (transform-position (climi::sheet-delta-transformation pane window)
                                 (/ (+ left right) 2) (/ (+ top bottom) 2))))))

(defun note-places (frame event)
  "Log the size of the window and the middle of each button, the box, slider and editor in it."
  (let ((window (frame-top-level-sheet frame)))
    (gui-log:note "~A~{ ~D~}" event
                  (append (multiple-value-list (bounding-rectangle-size window))
                          (loop for name in '(changing next quit box slider editor)
                                append (place (find-pane-named frame name) window))))))

(defun next-step (gadget)
  (let ((frame (pane-frame gadget)))
    (funcall (pop (remaining-steps frame)) frame)))

(defun leave (gadget)
  (frame-exit (pane-frame gadget)))

(defun red-line (frame)
  (let* ((canvas (named 'canvas)) (lines '()))
    (labels ((visit (record)
               (if (typep record 'displayed-output-record)
                   (push record lines)
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history canvas)))
    (setf (displayed-output-record-ink
           (find "first line" lines :key #'text-displayed-output-record-string :test #'equal))
          +red+))
  (note-places frame "INK"))

(defun turn (frame)
  (setf (gadget-orientation (named 'box)) :horizontal
        (gadget-orientation (named 'slider)) :horizontal)
  (note-places frame "TURNED"))

(defun change-in-another-process (frame)
  (let ((changing (named 'changing))
        (editor (climi::find-pane-of-type (named 'editor) 'text-editor)))
    (clim-sys:make-process
     (lambda ()
       (setf (silica:gadget-alignment changing) :right
             (gadget-active-p changing) nil
             (silica:gadget-columns editor) 30)
       (note-places frame "OTHER")))))

(defmethod run-frame-top-level :before ((frame gadget-setters-probe) &key)
  (enable-frame frame)
  (note-places frame "SHOWN"))

(defun run (&rest initargs)
  (run-frame-top-level (apply #'make-application-frame 'gadget-setters-probe initargs)))

(run :ink +black+ :orientation :vertical :alignment :left :active t :columns 10
     :steps (list 'red-line 'turn 'change-in-another-process))
(run :ink +red+ :orientation :horizontal :alignment :right :active nil :columns 30)
