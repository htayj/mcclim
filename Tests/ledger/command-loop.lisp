(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.command-loop
  :in :mcclim.ledger)

(defvar *loop-notes* '())
(defvar *loop-script* '()
  "What the frame does next: a command, :READ for the usual way to read one, or a function of
the frame.")
(defvar *loop-other* nil)

(defun loop-note (note)
  (push note *loop-notes*)
  nil)

(defvar *loop-displays* 0)

(defun loop-paint (frame pane)
  (declare (ignore frame))
  (incf *loop-displays*)
  (write-line "painted" pane)
  (when (eq (first *loop-script*) :fail-in-display)
    (pop *loop-script*)
    (warn "Fault in the display")))

(defclass loop-pane (application-pane) ())

(defmethod handle-repaint :after ((pane loop-pane) region)
  (declare (ignore region))
  (when (eq (first *loop-script*) :fail-in-repaint)
    (pop *loop-script*)
    (warn "Fault in the repaint")))

(defun fill-partial-command (command-table stream command position)
  (declare (ignore command-table stream position))
  (loop-note (list :asked (first command)
                   (climi::frame-reading-command-p *application-frame*)))
  (substitute 5 *unsupplied-argument-marker* command))

(define-application-frame loop-test ()
  ()
  (:menu-bar nil)
  (:panes (one (make-pane 'loop-pane :name 'one :display-function 'loop-paint))
          (two :application :scroll-bars nil)
          (talk :interactor :scroll-bars nil))
  (:layouts (first-layout (vertically () one talk))
            (second-layout (vertically () two talk)))
  (:top-level (default-frame-top-level :partial-command-parser #'fill-partial-command)))

(define-application-frame loop-test-without-output ()
  ()
  (:menu-bar nil)
  (:panes (button :push-button :label "Nothing"))
  (:layouts (default button)))

(defmethod frame-error-output ((frame loop-test-without-output))
  nil)

(defmethod read-frame-command ((frame loop-test) &key stream)
  (declare (ignore stream))
  (let ((step (pop *loop-script*)))
    (cond ((null step) (frame-exit frame))
          ((eq step :read) (call-next-method))
          ((functionp step) (funcall step frame) nil)
          (t step))))

(defmethod read-frame-command ((frame loop-test-without-output) &key stream)
  (declare (ignore stream))
  (or (pop *loop-script*) (frame-exit frame)))

(define-command (com-loop-number :command-table loop-test :name t) ((number 'integer))
  (loop-note number))

(define-command (com-loop-layout :command-table loop-test :name t) ()
  (loop-note :before)
  (setf (frame-current-layout (or *loop-other* *application-frame*)) 'second-layout)
  (loop-note :after))

(define-command (com-loop-call :command-table loop-test :name t) ((function 't))
  (funcall function *application-frame*))

(defun run-loop-test (frame script)
  (let ((*loop-notes* '())
        (*loop-script* script))
    (handler-case (sb-ext:with-timeout 5 (run-frame-top-level frame))
      (sb-ext:timeout () (loop-note :timeout)))
    (reverse *loop-notes*)))

(defmacro with-loop-frames ((&rest names) &body body)
  (if names
      `(with-ledger-frame (,(first names) 'loop-test)
         (with-loop-frames ,(rest names) ,@body))
      `(progn ,@body)))

(test ledger.command-changes-own-layout
  "The rest of the command is not executed, because its panes may be gone."
  (with-loop-frames (frame)
    (is (equal '(:before 1) (run-loop-test frame '((com-loop-layout) (com-loop-number 1)))))
    (is (eq 'second-layout (frame-current-layout frame)))))

(test ledger.command-changes-other-layout
  (with-loop-frames (frame other)
    (let ((*loop-other* other))
      (is (equal '(:before :after 1)
                 (run-loop-test frame '((com-loop-layout) (com-loop-number 1)))))
      (is (eq 'second-layout (frame-current-layout other)))
      (is (eq 'first-layout (frame-current-layout frame))))))

(test ledger.command-changes-layout-of-caller
  "Neither the frame that was called nor the command that waits for it is abandoned."
  (with-loop-frames (frame called)
    (flet ((call (frame)
             (loop-note :calls)
             (let ((*loop-other* frame)
                   (*loop-script* '((com-loop-layout) (com-loop-number 1))))
               (run-frame-top-level called))
             (loop-note :returned)))
      (is (equal '(:calls :before :after 1 :returned 2)
                 (run-loop-test frame `((com-loop-call ,#'call) (com-loop-number 2)))))
      (is (eq 'second-layout (frame-current-layout frame))))))

(test ledger.destroy-frame-again
  (let ((frame (make-application-frame 'loop-test)))
    (finishes (destroy-frame frame))
    (is (eq :disowned (frame-state frame))))
  (with-loop-frames (frame)
    (dotimes (i 2)
      (finishes (destroy-frame frame))
      (is (eq :disowned (frame-state frame))))))

(test ledger.partial-command-in-queue
  "It asks for what is missing when its turn comes. Measured on Genera for a frame that waits
for a command."
  (with-loop-frames (frame)
    (flet ((send (frame)
             (dolist (command `((com-loop-number ,*unsupplied-argument-marker*)
                                (com-loop-number 6)))
               (climi::deliver-command (frame-top-level-sheet frame) frame command 'command))
             (loop-note :sent)))
      (is (equal '(:sent (:asked com-loop-number t) 5 6 7)
                 (run-loop-test frame `((com-loop-call ,#'send) (com-loop-number 7))))))))

(test ledger.command-arrives-while-reading
  "Measured on Genera, for the partial command and for the disabled one."
  (with-loop-frames (frame)
    (flet ((send (argument)
             (lambda (frame)
               (execute-command-in-frame frame `(com-loop-number ,argument)))))
      (dolist (enabled '(t nil))
        (setf (command-enabled 'com-loop-number frame) enabled)
        (is (eq enabled (command-enabled 'com-loop-number frame)))
        (is (equal '(7) (run-loop-test frame (list (send 7) :read))))
        (is (equal '((:asked com-loop-number t) 5)
                   (run-loop-test frame (list (send *unsupplied-argument-marker*) :read))))))))

(test ledger.disabled-command-in-queue
  (with-loop-frames (frame)
    (setf (command-enabled 'com-loop-number frame) nil)
    (climi::deliver-command (frame-top-level-sheet frame) frame '(com-loop-number 7) 'command)
    (is (equal '(7) (run-loop-test frame '())))))

;;; Turns without a command

(defun displays-in-loop (frame script)
  "How often the command loop displays a pane, and the notes."
  (let* ((*loop-displays* 0)
         (notes (run-loop-test frame script)))
    (values *loop-displays* notes)))

(defun queue-input (frame count)
  "Let the user move the pointer and press keys that no command has, COUNT times each."
  (let ((pane (find-pane-named frame 'one)))
    (dotimes (i count)
      (queue-event pane (make-instance 'pointer-motion-event
                                       :sheet pane :pointer (port-pointer (port pane))
                                       :x i :y i :modifier-state 0))
      (queue-event pane (make-instance 'key-press-event
                                       :sheet pane :key-name :f7 :key-character nil
                                       :modifier-state 0)))))

(test ledger.turn-without-command
  "Each turn displays the panes, as in Franz CLIM, also if READ-FRAME-COMMAND returned NIL."
  (with-loop-frames (frame)
    (let ((commands (displays-in-loop frame (loop repeat 3 collect '(com-loop-number 1))))
          (nothing (displays-in-loop frame (loop repeat 3 collect (constantly nil)))))
      (is (<= 3 commands))
      (is (= commands nothing)))))

(test ledger.input-is-no-turn
  "Motions and keys do not end the reading of a command, so they display nothing."
  (with-loop-frames (frame)
    (flet ((send (count)
             (lambda (frame)
               (queue-input frame count)
               (execute-command-in-frame frame '(com-loop-number 7)))))
      (let ((quiet (multiple-value-list (displays-in-loop frame (list (send 0) :read)))))
        (is (equal '(7) (second quiet)))
        (is (equal quiet
                   (multiple-value-list (displays-in-loop frame (list (send 20) :read)))))))))

(test ledger.empty-line-is-a-turn
  "Return on an empty line gives no command, and one turn."
  (with-loop-frames (frame)
    (flet ((press-return (frame)
             (climi::stream-append-gesture (find-pane-named frame 'talk) #\Return)))
      (is (equal (multiple-value-list (displays-in-loop frame (list (constantly nil) (constantly nil))))
                 (multiple-value-list (displays-in-loop frame (list #'press-return :read))))))))

;;; *ERROR-OUTPUT*

(defun pane-text (pane)
  (stream-close-text-output-record pane)
  (with-output-to-string (string)
    (map-over-output-records-overlapping-region
     (lambda (record)
       (labels ((visit (record)
                  (if (typep record 'text-displayed-output-record)
                      (write-string (text-displayed-output-record-string record) string)
                      (map-over-output-records #'visit record))))
         (visit record)))
     (stream-output-history pane) +everywhere+)))

(defun loop-text-outside (frame script)
  "What reaches the stream that was *ERROR-OUTPUT* outside, and the notes."
  (let* ((notes '())
         (text (with-output-to-string (*error-output*)
                 (setf notes (run-loop-test frame script)))))
    (values text notes)))

(test ledger.error-output-in-command
  "Measured on Genera."
  (with-loop-frames (frame)
    (flet ((complain (frame)
             (loop-note (and (frame-error-output frame)
                             (eq *error-output* (frame-error-output frame))))
             (warn "Said by a command")
             (loop-note (and (search "Said by a command"
                                     (pane-text (find-pane-named frame 'one)))
                             t))))
      (multiple-value-bind (outside notes)
          (loop-text-outside frame `((com-loop-call ,#'complain)))
        (is (equal '(t t) notes))
        (is (equal "" outside))))))

(define-application-frame loop-test-with-own-output ()
  ()
  (:menu-bar nil)
  (:panes (first-pane :application :scroll-bars nil)
          (talk :interactor :scroll-bars nil))
  (:layouts (default (vertically () first-pane talk))))

(defmethod frame-standard-output ((frame loop-test-with-own-output))
  (find-pane-named frame 'talk))

(test ledger.error-output-is-standard-output
  "The specification says so for a frame that gives only its own standard output."
  (with-ledger-frame (frame 'loop-test-with-own-output)
    (is (eq (find-pane-named frame 'talk) (frame-error-output frame)))
    (setf (frame-error-output frame) (find-pane-named frame 'first-pane))
    (is (eq (find-pane-named frame 'first-pane) (frame-error-output frame)))
    (is (eq (find-pane-named frame 'talk) (frame-standard-output frame)))))

(test ledger.error-output-without-pane
  (with-ledger-frame (frame 'loop-test-without-output)
    (flet ((complain (frame)
             (declare (ignore frame))
             (warn "Said by a command")))
      (is (search "Said by a command"
                  (loop-text-outside frame `((com-loop-call ,#'complain))))))))

(test ledger.error-output-while-painting
  "What is said while the pane is displayed or painted goes elsewhere."
  (with-loop-frames (frame)
    (let ((pane (find-pane-named frame 'one)))
      (is (search "Fault in the display"
                  (loop-text-outside
                   frame (list (lambda (frame)
                                 (setf *loop-script* (list :fail-in-display))
                                 (redisplay-frame-pane frame pane :force-p t))))))
      (is (search "Fault in the repaint"
                  (loop-text-outside
                   frame (list (lambda (frame)
                                 (declare (ignore frame))
                                 (setf *loop-script* (list :fail-in-repaint))
                                 (handle-repaint pane +everywhere+))))))
      (is (not (search "Fault" (pane-text pane)))))))

(define-condition loop-fault (error) ()
  (:report "Fault."))

(test ledger.debugger-writes-outside
  "The debugger writes its message where it did before, also from a frame that a command calls."
  (with-loop-frames (frame called)
    (let ((said '()))
      (flet ((break-off (frame)
               (declare (ignore frame))
               (invoke-debugger (make-condition 'loop-fault)))
             (call (frame)
               (declare (ignore frame))
               (let ((*loop-script* `((com-loop-call ,(lambda (frame)
                                                        (declare (ignore frame))
                                                        (invoke-debugger (make-condition 'loop-fault)))))))
                 (run-frame-top-level called))))
        (let* ((sb-ext:*invoke-debugger-hook*
                 (lambda (condition hook)
                   (declare (ignore hook))
                   (push (extended-output-stream-p *error-output*) said)
                   (format *error-output* "Debugger: ~A " condition)
                   (abort)))
               (outside (loop-text-outside frame `((com-loop-call ,#'break-off)
                                                   (com-loop-call ,#'call)
                                                   (com-loop-number 1)))))
          (is (equal "Debugger: Fault. Debugger: Fault. " outside))
          (is (equal '(nil nil) said)))))))

(test ledger.lost-port-reported-outside
  "The panes of a frame cannot show the report that their port is gone, also not what a handler
writes before the debugger, as the handler of LOAD does."
  (with-loop-frames (frame called)
    (flet ((lose-port (frame)
             (handler-bind ((climi::frame-port-terminated
                              (lambda (condition)
                                (format *error-output* "Handler. ")
                                (invoke-restart (find-restart 'abort condition)))))
               (climi::frame-terminated frame "no reason"))))
      (is (equal "Handler. "
                 (loop-text-outside frame `((com-loop-call ,#'lose-port)))))
      (is (equal "Handler. "
                 (loop-text-outside
                  frame
                  `((com-loop-call
                     ,(lambda (frame)
                        (declare (ignore frame))
                        (let ((*loop-script* `((com-loop-call ,#'lose-port))))
                          (run-frame-top-level called)))))))))))

(test ledger.command-installs-debugger
  "A debugger that a command installs is there after the command, as before."
  (with-loop-frames (frame)
    (let ((sb-ext:*invoke-debugger-hook* 'first-debugger))
      (flet ((install (frame)
               (declare (ignore frame))
               (setf sb-ext:*invoke-debugger-hook* 'second-debugger)))
        (run-loop-test frame '((com-loop-number 1)))
        (is (eq 'first-debugger sb-ext:*invoke-debugger-hook*))
        (run-loop-test frame `((com-loop-call ,#'install) (com-loop-number 1)))
        (is (eq 'second-debugger sb-ext:*invoke-debugger-hook*))))))
