(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.stream-pointer
  :in :mcclim.ledger)

(defclass ledger-pointer (standard-pointer)
  ((moves :initform 0 :accessor pointer-moves)))

(clim-sys:defmethod* (setf climb:pointer-screen-position) (x y (pointer ledger-pointer))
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

(defclass placed-pointer (standard-pointer)
  ((place :initform '(0 0) :accessor pointer-place)))
(defmethod climb:pointer-screen-position ((pointer placed-pointer))
  (values-list (pointer-place pointer)))
(clim-sys:defmethod* (setf climb:pointer-screen-position) (x y (pointer placed-pointer))
  (setf (pointer-place pointer) (list (round x) (round y)))
  (values x y))

(test ledger.pointer-native-position
  "Native positions are those in the window under the pointer, others those in the
sheet under it."
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let* ((top (frame-top-level-sheet frame))
           (pointer (make-instance 'placed-pointer :port (port top))))
      (move-sheet top 200 100)
      (clim:pointer-set-position pointer 250 160)
      (is (equal '(250 160) (pointer-place pointer)))
      (is (equalp '(250 160) (multiple-value-list (clim:pointer-native-position pointer))))
      (setf (pointer-sheet pointer) top)
      (is (equalp '(50 60) (multiple-value-list (pointer-position pointer))))
      (clim:pointer-set-position pointer 30 40)
      (is (equal '(230 140) (pointer-place pointer)))
      (clim:pointer-set-position pointer 50 60)
      (setf (pointer-sheet pointer) (find-pane-named frame 'scrolled))
      (is (equalp '(50 60) (multiple-value-list (clim:pointer-native-position pointer))))
      (clim:pointer-set-native-position pointer 70 80)
      (is (equal '(270 180) (pointer-place pointer)))
      (clim:pointer-set-native-position pointer 1 1 t)
      (clim:pointer-set-position pointer 1 1 t)
      (is (equal '(270 180) (pointer-place pointer))))))

(defclass cursor-port (clim-null::null-port)
  ((shown :initform '() :accessor cursors-shown)))
(defmethod climi::set-sheet-pointer-cursor ((port cursor-port) sheet cursor)
  (push (list sheet cursor) (cursors-shown port)))

(test ledger.port-set-pointer-cursor
  "The cursor is shown in the window under the pointer, which keeps its own."
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let* ((port (make-instance 'cursor-port))
           (pointer (make-instance 'standard-pointer :port port))
           (top (frame-top-level-sheet frame)))
      (is (eq :busy (clim:port-set-pointer-cursor port pointer :busy)))
      (is (null (cursors-shown port)))
      (setf (pointer-sheet pointer) (find-pane-named frame 'scrolled))
      (is (eq :busy (clim:port-set-pointer-cursor port pointer :busy)))
      (is (equal (list (list top :busy)) (cursors-shown port)))
      (is (eq :default (pointer-cursor pointer))))))
