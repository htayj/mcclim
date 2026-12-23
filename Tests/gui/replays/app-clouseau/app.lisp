(load (merge-pathnames "overlap.lisp" *load-truename*))
(in-package "CLOUSEAU")

(defmethod clim:read-frame-command :before ((frame inspector) &key &allow-other-keys)
  (app-overlap:report-overlaps (clim:find-pane-named frame 'inspector)))

(clouseau:inspect (find-class 'clim:standard-application-frame))
