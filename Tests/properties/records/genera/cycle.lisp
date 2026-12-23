;;; This request does not return.
(let ((record (make-instance 'clim:standard-sequence-output-record)))
  (clim:add-output-record record record))
