(in-package "FORK-SCRIPTS")

;;; The place of the code and of the stack in memory changes the times of the same instructions
;;; by several percent. With MCCLIM_SPEED_LAYOUT, a number, each process gets places of its own.

(defvar *layout*
  (let ((seed (uiop:getenvp "MCCLIM_SPEED_LAYOUT")))
    (when seed
      (sb-ext:seed-random-state (parse-integer seed)))))

(defvar *pads* '())

(defun add-pad ()
  "Keep a function of random size that nobody calls, so that the next code lies elsewhere."
  (let ((places (loop for index to (random 60 *layout*)
                      collect `(setf (svref vector ,index) (list vector ,index)))))
    (push (compile nil `(lambda (vector) ,@places)) *pads*)))

(defmethod asdf:perform :before ((operation asdf:load-op) (file asdf:cl-source-file))
  (when *layout*
    (add-pad)))

(declaim (notinline call-above))
(defun call-above (space function)
  (declare (ignore space))
  (funcall function))

(defun call-in-layout (function)
  "Call FUNCTION with the stack at a random place. SBCL puts the array there only if the type
of its length has a limit, and only if another function gets it."
  (let ((length (if *layout* (* 16 (random 256 *layout*)) 0)))
    (declare (type (integer 0 4096) length))
    (let ((space (make-array length :element-type '(unsigned-byte 8))))
      (declare (dynamic-extent space))
      (values (call-above space function)))))
