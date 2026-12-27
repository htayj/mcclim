(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.fonts
  :in :mcclim.ledger)

(test ledger.font-listing
  "Each listed TrueType face can be drawn with, in any size."
  (let* ((port (find-port :server-path '(:raster)))
         (families (clime:port-all-font-families port)))
    (is (plusp (length families)))
    (clime:with-output-to-drawing-stream (stream :raster :pattern)
      (dolist (family families)
        (dolist (face (clime:font-family-all-faces family))
          (is (eq t (clime:font-face-scalable-p face)))
          (is (plusp (text-size stream "Text"
                                :text-style (clime:font-face-text-style face 17.5)))))))))
