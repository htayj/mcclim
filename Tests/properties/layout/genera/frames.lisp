(defclass lay-leaf (clim-silica::space-requirement-mixin sheet-permanently-enabled-mixin
                    basic-pane)
  ())

(define-application-frame lay-frame ()
  ()
  (:panes (a (make-pane 'lay-leaf :min-width 10 :width 100 :max-width 1000
                                  :min-height 10 :height 80 :max-height 1000))
          (b (make-pane 'lay-leaf :min-width 10 :width 200 :max-width 1000
                                  :min-height 10 :height 160 :max-height 1000)))
  (:menu-bar nil)
  (:layouts (first-layout a) (second-layout b)))

(defmacro lay-steps (&rest forms)
  `(list ,@(loop for form in forms
                 collect `(handler-case ,form
                            (error (condition)
                              (list :error (type-of condition)
                                    (princ-to-string condition)))))))

(defun lay-size (frame)
  (let ((sheet (frame-top-level-sheet frame)))
    (and sheet (multiple-value-list (bounding-rectangle-size sheet)))))

(defun lay-count (frame)
  (count frame (frame-manager-frames (find-frame-manager))))

(list
 (list "19 layouts"
       (let ((frame (make-application-frame 'lay-frame)))
         (lay-steps (frame-state frame) (frame-all-layouts frame) (lay-count frame)
                    (lay-size frame)
                    (progn (disown-frame (frame-manager frame) frame) (frame-state frame))
                    (frame-all-layouts frame) (lay-count frame) (frame-manager frame)
                    (progn (adopt-frame (find-frame-manager) frame) (frame-state frame))
                    (frame-all-layouts frame) (lay-count frame)
                    (progn (disown-frame (frame-manager frame) frame) nil))))
 (list "18 disowned frame"
       (let ((frame (make-application-frame 'lay-frame)))
         (disown-frame (frame-manager frame) frame)
         (lay-steps (frame-state frame)
                    (progn (disable-frame frame) :returned) (frame-state frame)
                    (progn (enable-frame frame) :returned) (frame-state frame)
                    (progn (shrink-frame frame) :returned) (frame-state frame))))
 (list "20 adopted twice"
       (let ((frame (make-application-frame 'lay-frame)))
         (prog1 (lay-steps (lay-count frame)
                           (progn (adopt-frame (find-frame-manager) frame) :returned)
                           (lay-count frame) (frame-state frame))
           (ignore-errors (disown-frame (frame-manager frame) frame)))))
 (list "4 5 layout change"
       (let ((frame (make-application-frame 'lay-frame)))
         (prog1 (lay-steps (progn (layout-frame frame) (lay-size frame))
                           (progn (setf (frame-current-layout frame) 'second-layout) (lay-size frame))
                           (progn (layout-frame frame) (lay-size frame))
                           (progn (layout-frame frame 50 40) (lay-size frame))
                           (progn (setf (frame-current-layout frame) 'first-layout) (lay-size frame)))
           (ignore-errors (disown-frame (frame-manager frame) frame)))))
 (list "5 layout change of a frame that has a size"
       (let ((frame (make-application-frame 'lay-frame)))
         (prog1 (lay-steps (progn (layout-frame frame 50 40) (lay-size frame))
                           (progn (setf (frame-current-layout frame) 'second-layout) (lay-size frame))
                           (progn (layout-frame frame) (lay-size frame)))
           (ignore-errors (disown-frame (frame-manager frame) frame)))))
 (list "17 new manager"
       (list (and (fboundp '(setf frame-manager)) t)
             (let ((frame (make-application-frame 'lay-frame)))
               (prog1 (lay-steps (frame-state frame)
                                 (progn (setf (frame-manager frame) nil) (frame-state frame))
                                 (lay-count frame))
                 (ignore-errors (disown-frame (find-frame-manager) frame)))))))
