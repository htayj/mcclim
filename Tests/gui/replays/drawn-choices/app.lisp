(in-package "CLIM-USER")

(defparameter *inks* (list :red +red+ :green +green+ :blue +blue+))

(define-application-frame drawn-choices () ()
  (:panes (interactor :interactor)
          (inactive :toggle-button :active nil :background +white+
                                   :label (make-pattern (make-array '(30 80) :initial-element 0)
                                                        (list +red+))))
  (:layouts (default (vertically () (+fill+ interactor) inactive)))
  (:geometry :width 500 :height 400))

(defun note-inactive-button (button)
  (with-bounding-rectangle* (x1 y1 x2 y2) (sheet-region button)
    (declare (ignore x2))
    (multiple-value-bind (x y)
        (transform-position (climi::sheet-delta-transformation
                             button (frame-top-level-sheet (pane-frame button)))
                            (+ x1 50) (/ (+ y1 y2) 2))
      (gui-log:note "INACTIVE ~D ~D" (round x) (round y)))))

(defun note-buttons (pane)
  "Log a place in the picture of each button in PANE, in the order of the window from above."
  (let ((top (frame-top-level-sheet (pane-frame pane)))
        (places '()))
    (map-over-sheets
     (lambda (sheet)
       (when (typep sheet 'toggle-button)
         (with-bounding-rectangle* (x1 y1 x2 y2) (sheet-region sheet)
           (declare (ignore x2))
           (multiple-value-bind (x y)
               (transform-position (climi::sheet-delta-transformation sheet top)
                                   (+ x1 50) (/ (+ y1 y2) 2))
             (push (list (round y) (round x) (gadget-id sheet)) places)))))
     pane)
    (map-over-sheets
     (lambda (sheet)
       (when (typep sheet 'climi::generic-list-pane)
         (loop with height = (climi::generic-list-pane-item-height sheet)
               for item across (coerce (climi::list-pane-items sheet) 'vector)
               for middle from (/ height 2) by height
               do (multiple-value-bind (x y)
                      (transform-position (climi::sheet-delta-transformation sheet top) 50 middle)
                    (push (list (round y) (round x) item) places)))))
     pane)
    (loop for (y x id) in (sort places #'< :key #'first)
          do (gui-log:note "BUTTON ~A ~D ~D" id x y))
    (note-inactive-button (find-pane-named (pane-frame pane) 'inactive))
    (gui-log:note "SHOWN")))

(defun ask-color (stream type view default)
  (let ((passes 0) (value default))
    (restart-case
        (gui-log:note
         "RETURNED ~S"
         (accepting-values (stream)
           (incf passes)
           (setf value (accept `((,type (:red :green :blue))
                                 :name-key identity
                                 :printer ,(lambda (name stream)
                                             (draw-rectangle* stream 0 0 (+ 60 (min passes 1)) 30
                                                              :ink (getf *inks* name))))
                               :stream stream :prompt "Color" :view view :default value))
           (when (listp value)
             (setf value (remove-if-not (lambda (name) (member name value)) '(:red :green :blue))))
           (gui-log:note "VALUE ~S" value)
           value))
      (abort () (gui-log:note "CANCELLED")))))

(define-drawn-choices-command (com-one :name t) ()
  (window-clear *standard-input*)
  (ask-color *standard-input* 'completion '(radio-box-view :orientation :vertical) :red))

(define-drawn-choices-command (com-some :name t) ()
  (window-clear *standard-input*)
  (ask-color *standard-input* 'subset-completion '(check-box-view :orientation :vertical) '(:red)))

(define-drawn-choices-command (com-list :name t) ()
  (window-clear *standard-input*)
  (ask-color *standard-input* 'completion '(list-pane-view) :red))

(define-drawn-choices-command (com-many :name t) ()
  (window-clear *standard-input*)
  (ask-color *standard-input* 'subset-completion '(list-pane-view) '(:red)))

(define-drawn-choices-command (com-option :name t) ()
  (window-clear *standard-input*)
  (ask-color *standard-input* 'completion '(option-pane-view) :red))

(defun note-option (option)
  "Log the middle of the label of OPTION, the middle of the first choice below it and its height."
  (with-bounding-rectangle* (x1 y1 x2 y2) (sheet-region option)
    (multiple-value-bind (x y)
        (transform-position (climi::sheet-delta-transformation
                             option (frame-top-level-sheet (pane-frame option)))
                            (/ (+ x1 (- x2 (- y2 y1))) 2) (/ (+ y1 y2) 2))
      (gui-log:note "OPTION ~D ~D ~D" (round x) (round y) (round (- y2 y1))))))

(define-drawn-choices-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(let ((frame (make-application-frame 'drawn-choices)))
  (clim-sys:make-process
   (lambda ()
     (loop with last = nil
           for pane = (find-pane-named frame 'interactor nil)
           for buttons = (ignore-errors
                          (let ((buttons '()))
                            (map-over-sheets (lambda (sheet)
                                               (when (typep sheet '(or toggle-button
                                                                    climi::meta-list-pane))
                                                 (push sheet buttons)))
                                             pane)
                            buttons))
           do (when (and buttons (not (equal buttons last)))
                (setf last buttons)
                (sleep .3)
                (ignore-errors
                 (if (typep (first buttons) 'climi::generic-option-pane)
                     (note-option (first buttons))
                     (note-buttons pane))))
              (sleep .05))))
  (run-frame-top-level frame))
