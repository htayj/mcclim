(in-package #:clim-user)

(defvar *inside* (sb-thread:make-semaphore))
(defvar *gate* (sb-thread:make-semaphore))
(defvar *painter* nil "The process whose repaint waits for the gate.")

(defclass slow-pane (climi::basic-pane) ())

(defun draw-much (pane)
  (loop for i below 100
        do (draw-rectangle* pane i i (+ i 50) (+ i 20) :ink (make-gray-color (/ i 100)))
           (draw-text* pane "Some text" i i)
           (draw-line* pane 0 i 200 i :line-dashes t)))

(defmethod handle-repaint ((pane slow-pane) region)
  (declare (ignore region))
  (draw-much pane)
  (when (eq *painter* (clim-sys:current-process))
    (sb-thread:signal-semaphore *inside*)
    (sb-thread:wait-on-semaphore *gate* :timeout 120)
    (draw-much pane)))

(define-application-frame held () ()
  (:menu-bar nil)
  (:pane (make-pane 'slow-pane :width 200 :height 150)))

(defun check (correct what)
  (gui-log:note "~:[WRONG~;RIGHT~] ~A" correct what))

(defun wait-for (test)
  (loop repeat 3000
        thereis (funcall test)
        do (sleep 1/100)))

(defun wait-for-file (name)
  (wait-for (lambda ()
              (probe-file (format nil "~A/~A.txt" (uiop:getenv "GUI_OUTPUT") name)))))

(defun open-frame (name)
  "Return a frame that runs, its process, and a process that is inside a repaint of its window."
  (let* ((frame (make-application-frame 'held))
         (runner (clim-sys:make-process (lambda () (run-frame-top-level frame) :returned))))
    (wait-for (lambda () (eq (frame-state frame) :enabled)))
    (gui-log:note "OPEN ~A" name)
    (wait-for-file name)
    (let ((painter (sb-thread:make-thread
                    (lambda ()
                      (setf *painter* (clim-sys:current-process))
                      (repaint-sheet (frame-top-level-sheet frame) +everywhere+)
                      :painted))))
      (check (sb-thread:wait-on-semaphore *inside* :timeout 30) "a repaint is under way")
      (values frame runner painter))))

(defun check-time (what least most function)
  (let ((start (get-internal-real-time)))
    (funcall function)
    (let ((seconds (/ (- (get-internal-real-time) start) internal-time-units-per-second)))
      (check (<= least seconds most) (format nil "~A took ~,1F s" what seconds)))))

(defun check-painter (painter)
  (sb-thread:signal-semaphore *gate*)
  (check (eq :painted (sb-thread:join-thread painter :timeout 30 :default nil))
         "the painter came to its end"))

(multiple-value-bind (frame runner painter) (open-frame "first")
  (check-time "the end of the frame" 3/2 8
              (lambda ()
                (frame-exit frame)
                (sb-thread:join-thread runner :timeout 30 :default nil)))
  (gui-log:note "ENDED")
  (wait-for-file "hidden")
  (check-painter painter)
  (gui-log:note "PAINTED")
  (wait-for-file "gone"))

(multiple-value-bind (frame runner painter) (open-frame "second")
  (check-time "the end of the port" 0 10 (lambda () (destroy-port (port frame))))
  (check (sb-thread:join-thread runner :timeout 30 :default nil) "the frame returned")
  (check-painter painter))

(open-frame "third")
(gui-log:note "LEAVING")
