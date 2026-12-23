(cl:defpackage #:clim-robustness
  (:use #:clim-lisp #:clim #:clime #:clim-properties)
  (:shadowing-import-from #:clim-properties #:replay)
  (:export #:run-robustness))

(cl:in-package #:clim-robustness)

(5am:def-suite :mcclim.robustness)
(5am:def-suite :mcclim.robustness.fuzz :in :mcclim.robustness)
(5am:def-suite :mcclim.robustness.faults :in :mcclim.robustness)
(5am:def-suite :mcclim.robustness.threads :in :mcclim.robustness)

(defun run-robustness (&rest arguments &key budget seed)
  (declare (ignore budget seed))
  (apply #'run-properties :suite :mcclim.robustness arguments))
