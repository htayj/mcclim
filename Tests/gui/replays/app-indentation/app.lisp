(load (merge-pathnames "../app-clouseau/overlap.lisp" *load-truename*))
(in-package "CLIM-DEMO")

(defmethod read-frame-command :before ((frame indentation) &key &allow-other-keys)
  (app-overlap:report-overlaps (frame-standard-output frame))
  (loop until (characterp (stream-read-gesture (frame-standard-output frame))))
  (frame-exit frame))

(run-frame-top-level (make-application-frame 'indentation))
