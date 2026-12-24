(in-package "CLOUSEAU")

(defvar *log* *trace-output*)
(defvar *commands* 0)

(defun presentation-position (pane name)
  "The position in the window of the presentation in PANE that prints as NAME."
  (labels ((visit (record)
             (if (and (presentationp record)
                      (typep (presentation-object record) 'inspected-object)
                      (string-equal name (princ-to-string
                                          (object (presentation-object record)))))
                 (with-bounding-rectangle* (left top right bottom) record
                   (multiple-value-bind (x y)
                       (transform-position (climi::sheet-delta-transformation
                                            pane (frame-top-level-sheet (pane-frame pane)))
                                           (/ (+ left right) 2) (/ (+ top bottom) 2))
                     (return-from presentation-position
                       (list (round x) (round y)))))
                 (map-over-output-records #'visit record))))
    (visit (stream-output-history pane))))

(defmethod clim:read-frame-command :before ((frame inspector) &key &allow-other-keys)
  (let ((root (value (root-place frame)))
        (history (history (find-pane-named frame 'history))))
    (format *log* "~&ROOT ~D ~A history ~D next ~S~%" (incf *commands*)
            (if (consp root) (first root) root)
            (length (elements history))
            (and (consp root)
                 (presentation-position (find-pane-named frame 'inspector)
                                        (princ-to-string (second root)))))
    (finish-output *log*)))

(clouseau:inspect '(outer (middle (inner))))
