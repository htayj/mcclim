(defpackage "KEY-NAMES"
  (:use "CLIM-LISP" "CLIM"))
(in-package "KEY-NAMES")

(defun note-value (gadget value)
  (declare (ignore gadget))
  (gui-log:note "FIELD ~S" value))

(define-application-frame key-names () ()
  (:menu-bar nil)
  (:panes (stream :application :scroll-bars nil)
          (field :text-field :value "" :value-changed-callback 'note-value
                             :activate-callback (lambda (gadget)
                                                  (declare (ignore gadget))
                                                  (gui-log:note "ACTIVATED")))
          (editor (make-pane 'drei:drei-gadget-pane))
          (quit :push-button :label "Quit"
                             :activate-callback (lambda (gadget)
                                                  (frame-exit (pane-frame gadget)))))
  (:layouts (default (vertically (:width 300)
                       (100 stream)
                       (40 field)
                       (200 (scrolling (:height 200) editor))
                       (40 quit))))
  (:geometry :left 0 :top 0 :width 300 :height 380))

(defmethod handle-event :before ((sheet clim-stream-pane) (event key-press-event))
  (when (eq (pane-name sheet) 'stream)
    (gui-log:note "KEY ~S ~S ~D~{ ~A~}." (keyboard-event-key-name event)
                  (keyboard-event-character event) (event-modifier-state event)
                  (loop for gesture in '(:help :edit :possibilities)
                        when (event-matches-gesture-name-p event gesture)
                          collect gesture))))

(defun note-place (sheet name)
  (multiple-value-bind (x y)
      (transform-position (climi::sheet-delta-transformation
                           sheet (climi::get-top-level-sheet sheet))
                          20 10)
    (gui-log:note "PLACE-~A (~D ~D)" name (round x) (round y))))

(defmethod drei:handle-gesture :around ((pane drei:drei-gadget-pane) gesture)
  (declare (ignore gesture))
  (multiple-value-prog1 (call-next-method)
    (when (find-if-not (lambda (character)
                         (or (graphic-char-p character) (char= character #\Newline)))
                       (gadget-value pane))
      (gui-log:note "CONTROL"))
    (gui-log:note "LINE ~D."
                  (drei-buffer::line-number (drei::point (drei::view pane))))))

(defmethod run-frame-top-level :before ((frame key-names) &key)
  (let ((editor (find-pane-named frame 'editor)))
    (setf (gadget-value editor) (format nil "~{line ~D~%~}" (loop for i below 100 collect i))
          (drei-buffer::offset (drei::point (drei::view editor))) 0)))

(defmethod note-frame-enabled :after (manager (frame key-names))
  (declare (ignore manager))
  (dolist (name '(stream field editor quit))
    (note-place (find-pane-named frame name) name)))

(run-frame-top-level (make-application-frame 'key-names))
