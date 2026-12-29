;;;; mcclim-dot tests without graphviz
;;;;
;;;; This file is part of the mcclim-dot extension. See
;;;; Extensions/dot/README.md and Extensions/dot/LICENSE for more information.

(cl:defpackage #:mcclim-dot.test-core
  (:use #:cl #:fiveam)
  (:export #:run-tests))

(cl:in-package #:mcclim-dot.test-core)

(def-suite* :mcclim-dot-core)

(defun run-tests ()
  (run! :mcclim-dot-core))

(defclass noting-arc-drawer (mcclim-dot:dot-arc-drawer)
  ((arcs :initform '() :accessor noted-arcs))
  (:metaclass c2mop:funcallable-standard-class))

(defmethod mcclim-dot:draw-dot-arc :before
    ((drawer noting-arc-drawer) stream from to from-x from-y to-x to-y &key &allow-other-keys)
  (declare (ignore stream from-x from-y to-x to-y))
  (push (list from to) (noted-arcs drawer)))

(def-test arc-drawer-gets-the-records (:suite :mcclim-dot-core)
  (let ((drawer (make-instance 'noting-arc-drawer)))
    (clim-extensions:with-output-to-drawing-stream (stream :raster :pattern)
      (clim:format-graph-from-roots
       '(a) (lambda (node stream) (princ node stream)) (lambda (node) (when (eq node 'a) '(b)))
       :stream stream :arc-drawer drawer)
      (is (= 1 (length (noted-arcs drawer))))
      (destructuring-bind (from to) (first (noted-arcs drawer))
        (is (eq 'a (clim:graph-node-object from)))
        (is (eq 'b (clim:graph-node-object to)))
        (signals error (funcall drawer stream 'a 'b 0 0 10 10))
        (finishes (mcclim-dot:draw-dot-arc drawer stream from to 0 0 10 10))
        (is (equal (list from to) (first (noted-arcs drawer))))))))
