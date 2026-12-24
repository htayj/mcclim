(defun robust-strings (record)
  (let ((strings '()))
    (labels ((visit (record)
               (when (and (typep record 'standard-object)
                          (slot-exists-p record 'clim-internals::string)
                          (slot-boundp record 'clim-internals::string)
                          (stringp (slot-value record 'clim-internals::string)))
                 (push (copy-seq (slot-value record 'clim-internals::string)) strings))
               (when (clim:output-record-p record)
                 (clim:map-over-output-records #'visit record))))
      (clim:map-over-output-records #'visit record))
    (reverse strings)))

(progn
  (sleep 2)
  (list :presented *robust-presented*
        :condition *robust-condition*
        :strings (robust-strings (clim:stream-output-history
                                  (clim:get-frame-pane *robust-frame* 'canvas)))))
