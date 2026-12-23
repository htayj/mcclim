(defvar *probe-answer* nil)
(defvar *probe-function* nil)
(defvar *probe-package* *package*)
(defvar *unanswered* 0)

(defun wait-until (function seconds)
  (dotimes (i (* 10 seconds) nil)
    (when (funcall function) (return t))
    (sleep 1/10)))

(defun probe-process ()
  (with-quiet-streams
    (let ((*package* *probe-package*)
          (*read-default-float-format* 'single-float))
      (setq *probe-answer* (list (portable-answer *probe-function*))))))

(defun run-guest-probe (function)
  (setq *probe-answer* nil *probe-function* function)
  (let ((process (process:process-run-function "Parity probe" #'probe-process)))
    (cond ((wait-until #'(lambda () *probe-answer*) 3)
           (first *probe-answer*))
          (t (incf *unanswered*)
             (process:kill process)
             '(:error :no-answer)))))

(progn (setq *probe-runner* #'run-guest-probe)
       (funcall *probe-runner* #'(lambda () (+ 40 2))))
