(load (merge-pathnames "../app-resize/close.lisp" *load-truename*))
(defpackage "APP-DEFAULT-LAYOUT"
  (:use "CLIM-LISP" "CLIM"))
(in-package "APP-DEFAULT-LAYOUT")

(defvar *log* *trace-output*)

(defun report (passed control &rest arguments)
  (format *log* "~&~:[BAD~;GOOD~] ~?~%" passed control arguments)
  (finish-output *log*))

(defun check-visible-size (frame name min-width min-height)
  (with-bounding-rectangle* (:width width :height height)
      (climi::sheet-visible-region (find-pane-named frame name))
    (report (and (>= width min-width) (>= height min-height))
            "~A ~A shows ~D by ~D, at least ~D by ~D expected"
            (frame-name frame) name (round width) (round height) min-width min-height)))

(defun region-in-parent (sheet)
  (transform-region (sheet-transformation sheet) (sheet-region sheet)))

(defun check-gadgets-apart (frame name)
  (loop with overlaps = 0
        for (sheet . others) on (sheet-children (find-pane-named frame name))
        do (incf overlaps (count-if (lambda (other)
                                      (region-intersects-region-p (region-in-parent sheet)
                                                                  (region-in-parent other)))
                                    others))
        finally (report (zerop overlaps) "~A has ~D overlapping gadgets"
                        (frame-name frame) overlaps)))

(defmacro define-check (class &body body)
  `(defmethod read-frame-command :before ((frame ,class) &key &allow-other-keys)
     ,@body))

(define-check clim-demo.accepting-values:av-test
  (check-visible-size frame 'clim-demo.accepting-values::interactor 900 500))

(define-check clim-demo.modifier-demo:modifier-demo
  (check-visible-size frame 'clim-demo.modifier-demo::interactor 500 80))

(define-check clim-demo.pixmaps::pixmaps
  (check-visible-size frame 'clim-demo.pixmaps::desc 500 330))

(define-check clim-demo.sheet-geometry::frame
  (check-visible-size frame 'clim-demo.sheet-geometry::bboard 400 500))

(define-check clim-demo.draw-text-test:draw-text-test
  (check-gadgets-apart frame (pane-name (frame-standard-output frame))))

(dolist (name '(clim-demo.accepting-values:av-test
                clim-demo.modifier-demo:modifier-demo
                clim-demo.pixmaps::pixmaps
                clim-demo.sheet-geometry::frame
                clim-demo.draw-text-test:draw-text-test))
  (run-frame-top-level (make-application-frame name)))
(format *log* "~&ALL CLOSED~%")
(finish-output *log*)
