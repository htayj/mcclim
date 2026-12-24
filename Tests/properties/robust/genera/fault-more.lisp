(defvar *fault-translated* nil)

(clim:define-presentation-type fault-row ())

(clim:define-presentation-method clim:present
    (object (type fault-row) stream (view clim:textual-view) &key)
  (format stream "row ~A" object))

(define-fault-probe-command (com-fault-pick :name "Pick") ((row 'fault-row))
  (fault-note :picked row))

(clim:define-presentation-to-command-translator fault-pick
    (fault-row com-fault-pick fault-probe :gesture :select)
    (object)
  (setq *fault-translated* t)
  (fault-point :translator)
  (list object))

(define-fault-probe-command (com-fault-leave :name "Leave") ()
  (clim:accepting-values (*query-io* :own-window t)
    (clim:accept 'integer :stream *query-io* :prompt "Number" :default 1)
    (fault-note :leaving)
    (clim:frame-exit *fault-frame*))
  (fault-note :dialog-returned))

(define-fault-probe-command (com-fault-clear :name "Clear") ()
  (clim:window-clear (clim:get-frame-pane clim:*application-frame* 'canvas)))

(define-fault-probe-command (com-fault-shift :name "Shift") ()
  (let ((stream (clim:get-frame-pane clim:*application-frame* 'interactor)))
    (flet ((bounds ()
             (multiple-value-list
              (clim:bounding-rectangle*
               (clim:with-new-output-record (stream)
                 (write-string "part" stream))))))
      (fault-note :bounds (bounds)
                  :translated (clim:with-translation (stream 7 5) (bounds))))))

(defun fault-display (frame stream)
  (declare (ignore frame))
  (dotimes (line 3)
    (clim:updating-output (stream :unique-id line
                                  :cache-value (floor (+ line (fault-answers *fault-frame*)) 2))
      (format stream "line ~D ~D" line
              (floor (+ line (fault-answers *fault-frame*)) 2))
      (when (= line 1) (fault-point :display))
      (terpri stream)))
  (clim:present 7 'fault-row :stream stream))

(defun fault-texts ()
  (let* ((pane (clim:get-frame-pane *fault-frame* 'canvas))
         (texts '())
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

(setq *fault-log* '() *fault-armed* nil)
