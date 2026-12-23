(defun screen-rectangle (sheet)
  (multiple-value-list
    (clim:bounding-rectangle*
      (clim:transform-region
        (clim:sheet-delta-transformation sheet (clim:graft sheet))
        (clim:sheet-region sheet)))))

(defun record-tree (record)
  (let ((children '()))
    (clim:map-over-output-records #'(lambda (child) (push (record-tree child) children)) record)
    (list (class-name (class-of record))
          (multiple-value-list (clim:bounding-rectangle* record))
          (reverse children))))

(let ((canvas (clim:get-frame-pane *probe-frame* 'canvas))
      (interactor (clim:get-frame-pane *probe-frame* 'interactor)))
  (list :state (clim:frame-state *probe-frame*)
        :frame (screen-rectangle (clim:frame-top-level-sheet *probe-frame*))
        :canvas (screen-rectangle canvas)
        :interactor (screen-rectangle interactor)
        :records (record-tree (clim:stream-output-history canvas))))
