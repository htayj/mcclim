(defun dialog-texts (pane)
  (let ((texts '())
        (to-graft (clim:sheet-delta-transformation pane (clim:graft pane))))
    (labels ((visit (record)
               (when (and (typep record 'standard-object)
                          (slot-exists-p record 'clim-internals::string)
                          (slot-boundp record 'clim-internals::string)
                          (stringp (slot-value record 'clim-internals::string)))
                 (multiple-value-bind (left top right bottom)
                     (clim:bounding-rectangle* record)
                   (multiple-value-bind (dx dy)
                       (clim-internals::convert-from-relative-to-absolute-coordinates
                        pane (clim:output-record-parent record))
                     (multiple-value-bind (x y)
                         (clim:transform-position to-graft
                                                  (+ dx (/ (+ left right) 2))
                                                  (+ dy (/ (+ top bottom) 2)))
                       (push (list (copy-seq (slot-value record 'clim-internals::string))
                                   (round x) (round y))
                             texts)))))
               (when (clim:output-record-p record)
                 (clim:map-over-output-records #'visit record))))
      (visit (clim:stream-output-history pane)))
    (reverse texts)))

(progn
  (sleep 1)
  (list :condition *dialog-condition*
        :log (reverse *dialog-log*)
        :presented *dialog-presented*
        :dialog (and *dialog-stream* (handler-case (dialog-texts *dialog-stream*)
                                       (error (c) (princ-to-string c))))))
