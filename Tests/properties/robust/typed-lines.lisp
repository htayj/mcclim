(cl:in-package #:clim-properties)

;;; Commands that arrive while the user types a command name, against a model.

(defvar *line-steps* '())
(defvar *line-notes* '())
(defvar *line-timer* nil)

(define-application-frame line-frame () ()
  (:menu-bar nil)
  (:panes (talk :interactor :scroll-bars nil))
  (:layouts (default talk)))

(define-line-frame-command (com-line-typed :name "Note") ((number 'integer))
  (push number *line-notes*))

(define-line-frame-command (com-line-arrived) ((kind 'symbol))
  (push kind *line-notes*))

(define-line-frame-command (com-line-menu :menu "Menu") ()
  (push :menu *line-notes*))

(define-line-frame-command (com-line-key :keystroke (:f5)) ()
  (push :key *line-notes*))

(define-line-frame-command (com-line-editor-key :keystroke (#\e :control)) ()
  "The key moves the cursor in a line."
  (push :editor-key *line-notes*))

(define-line-frame-command (com-line-letter :keystroke (#\o)) ()
  "The key is a letter of *LINE-TEXT*."
  (push :letter *line-notes*))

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
      (:button (execute-frame-command frame '(com-line-arrived :button)))
      (:sent (join-own-process
              (start-own-process
               (lambda () (execute-command-in-frame frame '(com-line-arrived :sent)))))))
    (when step
      (line-queue-next-step frame))
    (etypecase step
      (null (frame-exit frame))
      (character (line-press frame (input-character-event talk step)))
      ((member :button :sent))
      ((eql :menu) (climi::choose-menu-bar-item
                    (find-menu-item "Menu" (frame-command-table frame)) frame))
      ((eql :key) (line-press frame (input-press talk :f5 nil 0)))
      ((eql :editor-key) (line-press frame (input-command-event talk :eol)))
      ((member :erase :clear :activate) (line-press frame (input-command-event talk step)))
      ((eql :tick) (handle-event (frame-top-level-sheet frame)
                                 (climi::timer-firing *line-timer*))))))

(defparameter *line-text* "Note 1")

(defun line-model (steps)
  "What runs, and the steps that make sense, with a character of *LINE-TEXT* for each :LETTER. While
the argument is typed, no command breaks the line. In the name a button, the menu item and a key that
the editor does not know do."
  (let ((typed 0) (waiting '()) (notes '()) (script '()))
    (labels ((end-line ()
               (setf typed 0)
               (dolist (kind (shiftf waiting '()))
                 (push kind notes)))
             (arrive (kind)
               (setf waiting (append waiting (list kind)))
               (when (zerop typed)
                 (end-line)))
             (act (kind)
               (cond ((<= typed 4)
                      (push kind notes)
                      (end-line))
                     (t (arrive kind))))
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
            (:sent (arrive step))
            ((:button :menu :key) (act step))
            (:editor-key (when (zerop typed)
                           (act step)))))))))

(defproperty robust.timer.typed-line-equals-the-model
    ((steps (list (gen-member :letter :letter :letter :letter :letter :letter :erase :clear
                              :activate :activate :tick :tick :sent :button :menu :key :editor-key)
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

(define-regression robust.timer.typed-line-equals-the-model.button
  robust.timer.typed-line-equals-the-model
  (:letter :tick :button :letter :letter))

(define-regression robust.timer.typed-line-equals-the-model.button-in-the-argument
  robust.timer.typed-line-equals-the-model
  (:letter :letter :letter :letter :letter :letter :tick :button :activate))

(define-regression robust.timer.typed-line-equals-the-model.menu-item
  robust.timer.typed-line-equals-the-model (:letter :tick :menu :letter :letter))

(define-regression robust.timer.typed-line-equals-the-model.menu-item-in-the-argument
  robust.timer.typed-line-equals-the-model
  (:letter :letter :letter :letter :letter :menu :letter :menu :activate))

(define-regression robust.timer.typed-line-equals-the-model.key
  robust.timer.typed-line-equals-the-model (:key :letter :tick :key :letter :letter))

(define-regression robust.timer.typed-line-equals-the-model.key-in-the-argument
  robust.timer.typed-line-equals-the-model
  (:letter :letter :letter :letter :letter :key :letter :key :activate))

(define-regression robust.timer.typed-line-equals-the-model.key-of-the-editor
  robust.timer.typed-line-equals-the-model
  (:editor-key :letter :editor-key :letter :letter :letter :letter :letter :editor-key :activate))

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

(define-planted-defect robust.timer.menu-item-is-lost-in-the-argument
    (:suite :mcclim.properties.robust :function climi::typing-argument-p)
  (lambda (frame)
    (declare (ignore frame))
    nil))

(define-planted-defect robust.timer.key-is-taken-from-the-line
    (:suite :mcclim.properties.robust :function climi::typed-line-takes-p)
  (lambda (frame gesture)
    (declare (ignore frame gesture))
    nil))

(define-planted-defect robust.timer.key-is-lost-in-the-line
    (:suite :mcclim.properties.robust :function climi::typed-line-takes-p)
  (lambda (frame gesture)
    (declare (ignore gesture))
    (not (climi::typed-line-empty-p frame))))
