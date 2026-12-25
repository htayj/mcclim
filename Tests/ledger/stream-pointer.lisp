(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.stream-pointer
  :in :mcclim.ledger)

(defclass ledger-pointer (standard-pointer)
  ((moves :initform 0 :accessor pointer-moves)))

(clim-sys:defmethod* (setf pointer-position) (x y (pointer ledger-pointer))
  (incf (pointer-moves pointer))
  (values x y))

(test ledger.stream-pointer
  "A stream takes its pointer from :POINTER and moves the pointer it is told to."
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((pane (find-pane-named frame 'plain))
           (port (port pane))
           (mine (make-instance 'ledger-pointer :port port))
           (other (make-instance 'ledger-pointer :port port))
           (stream (make-instance 'clim-stream-pane :port port :pointer mine)))
      (is (eq mine (climi::stream-primary-pointer stream)))
      (is (eq (port-pointer port) (climi::stream-primary-pointer pane)))
      (climi::letf (((port-pointer port) mine))
        (setf (stream-pointer-position pane) (values 3 4))
        (is (= 1 (pointer-moves mine)))
        (setf (stream-pointer-position pane :pointer other) (values 5 6))
        (is (= 1 (pointer-moves mine)))
        (is (= 1 (pointer-moves other)))))))

(test ledger.stream-set-pointer-position
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((pane (find-pane-named frame 'plain))
           (port (port pane))
           (mine (make-instance 'ledger-pointer :port port))
           (other (make-instance 'ledger-pointer :port port)))
      (climi::letf (((port-pointer port) mine))
        (is (eq mine (clim:stream-primary-pointer pane)))
        (clim:stream-set-pointer-position pane 3 4)
        (is (equal '(1 0) (list (pointer-moves mine) (pointer-moves other))))
        (clim:stream-set-pointer-position pane 3 4 :pointer other)
        (is (equal '(1 1) (list (pointer-moves mine) (pointer-moves other))))))))
