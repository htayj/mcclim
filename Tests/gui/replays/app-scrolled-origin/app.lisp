(load (merge-pathnames "../app-resize/close.lisp" *load-truename*))
(in-package "CLIM-DEMO")

(defun report-origin (frame name)
  (let ((pane (find-pane-named frame name)))
    (with-bounding-rectangle* (left top) (stream-output-history pane)
      (with-bounding-rectangle* (x y) (climi::sheet-visible-region pane)
        (format *trace-output* "~&~:[BAD~;GOOD~] ~A shows its contents from ~D ~D, they start at ~D ~D~%"
                (and (<= x left) (<= y top)) name (round x) (round y) (round left) (round top))
        (finish-output *trace-output*)))))

(defmethod read-frame-command :before ((frame scroll-test-2) &key &allow-other-keys)
  (report-origin frame 'bam))

(run-frame-top-level (make-application-frame 'scroll-test-2))
