(in-package "CLIM-INTERNALS")

;;; C Encapsulating Streams
(define-protocol-class encapsulating-stream ()) ; initargs (:stream)
(pledge :class standard-encapsulating-stream (encapsulating-stream))
(defgeneric encapsulating-stream-stream (encapsulating-stream)
  (:documentation "The stream encapsulated by an encapsulating stream"))

;;; Input buffer extensions
(defgeneric mark-attached-p (mark))
(defgeneric mark-visibility (mark))
(defgeneric attach-mark (mark target))
(defgeneric detach-mark (mark))
