(load (merge-pathnames "close.lisp" *load-truename*))
(defpackage "APP-RESIZE"
  (:use "CLIM-LISP" "CLIM"))
(in-package "APP-RESIZE")

(defvar *log* *trace-output*)

(defun report (control &rest arguments)
  (format *log* "~&~?~%" control arguments)
  (finish-output *log*))

;;; The panes that touch the right or the bottom edge of the window, or are
;;; followed only by panes of a fixed size.
(defparameter *applications*
  '((clim-demo.borders-and-outlines:frame clim-demo.borders-and-outlines::app)
    (clim-demo.concurrent-draw:concurrent-draw clim-demo.concurrent-draw::outputs)
    (clim-demo.hierarchy:hierarchy clim-demo.hierarchy::app clim-demo.hierarchy::interactor)
    (clim-demo.misc:misc-tests clim-demo.misc::output clim-demo.misc::description)
    (clim-demo.town-example:town-example clim-demo.town-example::interactor)
    (clim-demo.stopwatch:stopwatch clim-demo.stopwatch::commands)
    (clim-demo.tabdemo:tabdemo clim-demo.tabdemo::io)
    (clim-demo.seos-baseline:seos-baseline clim-demo.seos-baseline::app)
    (clim-demo.timer-gestures:le-dot clim-demo.timer-gestures::app)
    (clim-demo::list-test clim-demo::interactor)
    (clim-demo::method-browser clim-demo::output-pane)
    (clim-demo::puzzle clim-demo::display)
    (clim-demo::render-image-tests clim-demo::description)
    (esa::example esa::minibuffer)))

(defun margins (frame)
  "The distances of the panes from the right and the bottom edge of the window."
  (let ((top (frame-top-level-sheet frame)))
    (with-bounding-rectangle* (:width width :height height) (sheet-region top)
      (loop for name in (rest (assoc (frame-name frame) *applications*))
            for pane = (find-pane-named frame name)
            for outer = (or (climi::pane-scroller pane) pane)
            collect (with-bounding-rectangle* (left top right bottom)
                        (transform-region (climi::sheet-delta-transformation outer top)
                                          (sheet-region outer))
                      (declare (ignore left top))
                      (list (round (- width right)) (round (- height bottom))))))))

(defmethod allocate-space :after ((top climi::top-level-sheet-pane) width height)
  (let ((frame (pane-frame top)))
    (when (assoc (frame-name frame) *applications*)
      (report "LAYOUT ~D ~D ~S" (round width) (round height) (margins frame)))))

(loop for (name) in *applications*
      do (report "OPEN ~A" name)
         (run-frame-top-level (make-application-frame name)))
(report "ALL CLOSED")
