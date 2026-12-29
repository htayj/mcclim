(cl:in-package #:clim-properties)

;;; Commands that arrive while the user types a command name, against a model.

(defvar *line-steps* '())
(defvar *line-notes* '())
(defvar *line-timer* nil)

(define-application-frame line-frame () ()
  (:menu-bar nil)
  (:command-table (line-frame :inherit-from ()))
  (:panes (talk :interactor :scroll-bars nil))
  (:layouts (default talk)))

(define-line-frame-command (com-line-typed :name "Note") ((number 'integer))
  (push number *line-notes*))

(define-line-frame-command (com-line-arrived) ((kind 'symbol))
  (push kind *line-notes*))

(defun line-press (frame event)
  (climi::stream-append-gesture (find-pane-named frame 'talk) event))

(defun line-queue-next-step (frame)
  (let ((sheet (frame-top-level-sheet frame)))
    (queue-event sheet (make-instance 'climi::lambda-event
                                      :sheet sheet
                                      :thunk (lambda () (line-perform frame))))))

(defun line-perform (frame)
  "Perform the next step. One that only queues a command does so before the step after it."
  (let ((step (pop *line-steps*))
        (talk (find-pane-named frame 'talk)))
    (case step
      (:own (execute-frame-command frame '(com-line-arrived :own)))
      (:sent (sb-thread:join-thread
              (sb-thread:make-thread
               (lambda () (execute-command-in-frame frame '(com-line-arrived :sent)))))))
    (when step
      (line-queue-next-step frame))
    (etypecase step
      (null (frame-exit frame))
      (character (line-press frame (input-character-event talk step)))
      ((member :own :sent))
      ((member :erase :clear :activate) (line-press frame (input-command-event talk step)))
      ((eql :tick) (handle-event (frame-top-level-sheet frame)
                                 (climi::timer-firing *line-timer*))))))

(defparameter *line-text* "Note 1")

(defun line-model (steps)
  "What runs, and the steps that make sense, with a character of *LINE-TEXT* for each :LETTER. While
the argument is typed, no command breaks the line."
  (let ((typed 0) (waiting '()) (notes '()) (script '()))
    (labels ((end-line ()
               (setf typed 0)
               (dolist (kind (shiftf waiting '()))
                 (push kind notes)))
             (arrive (kind)
               (setf waiting (append waiting (list kind)))
               (when (or (zerop typed)
                         (and (<= typed 4) (member :own waiting)))
                 (end-line)))
             (possible-p (step)
               (case step
                 (:letter (< typed (length *line-text*)))
                 (:erase (<= typed 4))
                 (:activate (member typed (list 0 (length *line-text*))))
                 (t t))))
      (dolist (step steps (values (reverse notes) (reverse script)))
        (when (possible-p step)
          (push (if (eq step :letter) (char *line-text* typed) step) script)
          (ecase step
            (:letter (incf typed))
            (:erase (setf typed (max 0 (1- typed)))
             (when (zerop typed)
               (end-line)))
            (:clear (end-line))
            (:activate (when (plusp typed)
                         (push 1 notes)
                         (end-line)))
            (:tick (unless (member :tick waiting)
                     (arrive :tick)))
            ((:sent :own) (arrive step))))))))

(defproperty robust.timer.typed-line-equals-the-model
    ((steps (list (gen-member :letter :letter :letter :letter :letter :letter :erase :clear
                              :activate :activate :tick :tick :sent :own)
                  :max-length 30)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (multiple-value-bind (expected script) (line-model steps)
       (let* ((frame (make-application-frame 'line-frame
                                             :frame-manager (find-frame-manager :port port)))
              (*line-steps* script)
              (*line-notes* '())
              (*line-timer* (clime:make-command-timer frame '(com-line-arrived :tick)
                                                      :delay 3600 :interval 3600)))
         (line-queue-next-step frame)
         (run-frame-top-level frame)
         (classify (if (member 1 expected) :typed :only-arrived))
         (holds (equal expected (reverse *line-notes*)) "~S" (reverse *line-notes*)))))))

(define-regression robust.timer.typed-line-equals-the-model.tick
  robust.timer.typed-line-equals-the-model
  (:letter :letter :tick :letter :tick :letter :letter :letter :activate))

(define-regression robust.timer.typed-line-equals-the-model.sent
  robust.timer.typed-line-equals-the-model
  (:letter :sent :letter :sent :tick :letter :letter :letter :letter :activate :sent))

(define-regression robust.timer.typed-line-equals-the-model.line-emptied
  robust.timer.typed-line-equals-the-model
  (:letter :letter :tick :erase :erase :letter :clear))

(define-regression robust.timer.typed-line-equals-the-model.line-emptied-in-the-argument
  robust.timer.typed-line-equals-the-model
  (:letter :letter :letter :letter :letter :letter :tick :clear))

(define-regression robust.timer.typed-line-equals-the-model.own-command
  robust.timer.typed-line-equals-the-model
  (:letter :tick :own :letter :letter))

(define-regression robust.timer.typed-line-equals-the-model.own-command-in-the-argument
  robust.timer.typed-line-equals-the-model
  (:letter :letter :letter :letter :letter :letter :tick :own :activate))

(define-planted-defect robust.timer.command-breaks-the-line
    (:suite :mcclim.properties.robust
     :method (climi::waits-for-typed-line-p (climi::command-timer-event)))
  (lambda (event)
    (declare (ignore event))
    nil))

(define-planted-defect robust.timer.sent-command-breaks-the-line
    (:suite :mcclim.properties.robust :function climi::sent-by-another-process-p)
  (lambda (frame)
    (declare (ignore frame))
    nil))

(define-planted-defect robust.timer.own-command-waits
    (:suite :mcclim.properties.robust :function climi::sent-by-another-process-p)
  (lambda (frame)
    (declare (ignore frame))
    t))

(define-planted-defect robust.timer.command-waits-after-the-line-is-empty
    (:suite :mcclim.properties.robust :function climi::note-typed-line-empty)
  (lambda (frame)
    (declare (ignore frame))
    nil))
