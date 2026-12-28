;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2019-2021 Jan Moringen <jmoringe@techfak.uni-bielefeld.de>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Smoke test for inspecting lists.

(cl:in-package #:clouseau.test)

(def-suite* :clouseau.objects.list
  :in :clouseau)

(test list.object-state-class.smoke
  "Test `object-state-class' for list-related objects."

  (object-state-class-cases
   ;; Not necessarily a list
   '(()                      clouseau::inspected-symbol)

   ;; Small lists
   '((1 . 2)                 clouseau:inspected-improper-list)
   '((1 2)                   clouseau:inspected-proper-list)
   '((1 2 . 3)               clouseau:inspected-improper-list)
   '((1 2 3)                 clouseau:inspected-proper-list)

   ;; Plist
   '((:foo 1)                clouseau:inspected-plist)
   '((:foo 1 :bar 2)         clouseau:inspected-plist)

   ;; Alist
   '(((:foo . 1))            clouseau:inspected-proper-list)
   '(((:foo . 1) (:bar . 2)) clouseau:inspected-alist)))

(test list.graph.arcs
  "A list shown as a graph has an arc to each cons in its cars and cdrs."
  (clime:with-output-to-drawing-stream (stream :raster :pattern :width 400 :height 400)
    (let ((state (make-instance 'clouseau::inspector-state
                                :root-object (list (list 1) (list 2 3)) :handle-errors nil))
          (edges 0))
      (labels ((draw () (clouseau::present-inspected-object-graph state stream))
               (visit (record)
                 (when (typep record 'climi::standard-edge-output-record)
                   (incf edges))
                 (when (clim:output-record-p record)
                   (clim:map-over-output-records #'visit record))))
        (draw)
        (setf (clouseau::cell-style (clouseau::state (clouseau::root-place state))) :graph)
        (visit (clim:with-output-to-output-record (stream) (draw)))
        (is (= 4 edges))))))
