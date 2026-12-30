(cl:in-package #:clim-tests)

(def-suite* :mcclim.degraft-toolkit
  :in :mcclim)

(define-application-frame degraft-frame ()
  ((activations :initform 0 :accessor activations)
   (feedback-log :initform '() :accessor feedback-log))
  (:panes (field :text-field
                 :activate-callback (lambda (gadget)
                                      (declare (ignore gadget))
                                      (incf (activations *application-frame*))))
          (near :application)
          (far :application)
          (queries climi::accept-values-pane
                   :display-function
                   '(climi::accept-values-pane-displayer
                     :displayer display-degraft-queries)))
  (:layouts (default (vertically () field near far queries))))

;;; The null port has no SET-MIRROR-NAME, which ACCEPTING-VALUES needs.
(defmethod (setf frame-pretty-name) :around (name (frame degraft-frame))
  name)

(defun display-degraft-queries (frame stream)
  (declare (ignore frame))
  (accept 'integer :stream stream :prompt "First" :default 1)
  (accept 'integer :stream stream :prompt "Second" :default 2))

(defun log-feedback (frame presentation stream initial-x initial-y x y state)
  (declare (ignore presentation initial-x initial-y x y))
  (push (list :feedback state stream (sheet-grafted-p stream))
        (feedback-log frame)))

(defun log-highlighting (frame presentation stream state)
  (declare (ignore presentation))
  (push (list :highlighting state stream (sheet-grafted-p stream))
        (feedback-log frame)))

(define-drag-and-drop-translator drag-integer
    (integer string string degraft-frame
     :multiple-window t
     :finish-on-release t
     :feedback log-feedback
     :highlighting log-highlighting)
    (object destination-object)
  (list object destination-object))

(defun call-with-degraft-frame (continuation)
  (let* ((port (find-port :server-path '(:null)))
         (manager (find-frame-manager :port port))
         (frame (make-application-frame 'degraft-frame :frame-manager manager))
         (*application-frame* frame))
    (unwind-protect
         (progn
           (enable-frame frame)
           (funcall continuation frame))
      (destroy-frame frame)
      (destroy-port port))))

(defmacro with-degraft-frame ((frame &rest panes) &body body)
  `(call-with-degraft-frame
    (lambda (,frame)
      (let ,(loop for pane in panes
                  collect `(,pane (find-pane-named ,frame ',pane)))
        ,@body))))

(defun degraft (sheet)
  (sheet-disown-child (sheet-parent sheet) sheet)
  (assert (not (sheet-grafted-p sheet))))

(defun queue-thunk (sheet thunk)
  (queue-event sheet (make-instance 'climi::lambda-event :sheet sheet :thunk thunk)))

(defun queue-pointer (sheet class x y &rest initargs)
  (multiple-value-bind (native-x native-y)
      (transform-position (climi::sheet-native-transformation sheet) x y)
    (queue-event sheet (apply #'make-instance class
                              :sheet sheet :pointer (port-pointer (port sheet))
                              :x native-x :y native-y initargs))))

(defun present-box (object type stream)
  (with-output-as-presentation (stream object type)
    (draw-rectangle* stream 0 0 20 20)))

(defun queue-activation (sheet)
  (queue-event sheet (make-instance 'key-press-event
                                    :sheet sheet
                                    :key-name :return
                                    :key-character #\return)))

(defun handle-queued-events (sheet)
  (loop for event = (event-read-no-hang sheet)
        while event do (handle-event (event-sheet event) event)))

;;; Dialogs handle SERIOUS-CONDITION, which includes SB-EXT:TIMEOUT.
(defun call-within-seconds (seconds continuation)
  (let* ((tag (list nil))
         (timer (sb-ext:make-timer (lambda () (throw tag :timeout))
                                   :thread sb-thread:*current-thread*)))
    (catch tag
      (sb-ext:schedule-timer timer seconds)
      (unwind-protect (funcall continuation)
        (sb-ext:unschedule-timer timer)))))

(defmacro within-seconds ((seconds) &body body)
  `(call-within-seconds ,seconds (lambda () ,@body)))

(defclass keyboard-test-port (clim-null:null-port) ())

(defmethod port-keyboard-input-focus ((port keyboard-test-port))
  (climi::port-focused-sheet port))

(defun handle-focus-and-collect-keys (window)
  (loop for event = (event-read-no-hang window) while event
        when (typep event 'key-press-event) collect (event-sheet event)
        else when (typep event '(or climb:window-manager-focus-event
                                    climb:window-manager-unfocus-event))
               do (handle-event (event-sheet event) event)))

(defclass keyboard-test-field (climi::text-field-pane)
  ((painted-focus :initform nil :accessor painted-focus)))

(defmethod handle-repaint :before ((field keyboard-test-field) region)
  (declare (ignore region))
  (setf (painted-focus field) (eq field (port-keyboard-input-focus (port field)))))

(define-application-frame keyboard-test-frame () ()
  (:menu-bar nil)
  (:panes (field (make-pane 'keyboard-test-field))
          (other :application))
  (:layouts (default (vertically () field other)) (alternate other)))

(defun open-keyboard-test-dialog (frame)
  (let* ((*application-frame* frame)
         (pane (find-pane-named frame 'field))
         (stream (find-pane-named frame 'other)))
    (queue-thunk pane #'climi::av-macro-submit)
    (within-seconds (3)
      (accepting-values (stream :own-window t :frame-manager (frame-manager frame))
        (write-string "A dialog" stream))
      :returned)))

(test keyboard-between-frames
  "The port receives focus and keys in order, but each frame reads its own queue."
  (let* ((port (make-instance 'keyboard-test-port :server-path '(:null)))
         (manager (find-frame-manager :port port)))
    (unwind-protect
         (let* ((a (make-application-frame 'keyboard-test-frame :frame-manager manager :enable t))
                (b (make-application-frame 'keyboard-test-frame :frame-manager manager :enable t))
                (first (frame-top-level-sheet a))
                (second (frame-top-level-sheet b))
                (here (find-pane-named a 'field))
                (there (find-pane-named b 'field)))
           (flet ((send (class window &rest args)
                    (distribute-event port (apply #'make-instance class :sheet window args))))
             (setf (port-keyboard-input-focus port) there
                   (port-keyboard-input-focus port) here)
             (is (eq here (port-keyboard-input-focus port)))
             (send 'climb:window-manager-focus-event second)
             (dispatch-repaint there (sheet-region there))
             (send 'climb:window-manager-focus-event first)
             (handle-focus-and-collect-keys first)
             (handle-focus-and-collect-keys second)
             (is (not (painted-focus there)))
             (is (eq here (port-keyboard-input-focus port)))
             (send 'climb:window-manager-unfocus-event first)
             (handle-focus-and-collect-keys first)
             (is (climi::port-keyboard-away-p port))
             (send 'climb:window-manager-focus-event first)
             (send 'climb:window-manager-unfocus-event first)
             (send 'climb:window-manager-focus-event second)
             (handle-focus-and-collect-keys first)
             (is (climi::port-keyboard-away-p port))
             (handle-focus-and-collect-keys second)
             (is (not (climi::port-keyboard-away-p port)))
             (is (eq there (port-keyboard-input-focus port)))
             (setf (port-keyboard-input-focus port) here)
             (send 'climb:window-manager-focus-event first)
             (send 'climb:window-manager-focus-event second)
             (send 'key-press-event second :key-character #\x)
             (is (equal (list there) (handle-focus-and-collect-keys second)))
             (is (null (handle-focus-and-collect-keys first)))
             (is (eq there (port-keyboard-input-focus port)))
             (is (painted-focus there))
             (is (not (painted-focus here)))
             (setf (port-keyboard-input-focus port) there)
             (send 'climb:window-manager-unfocus-event second)
             (handle-focus-and-collect-keys second)
             (send 'key-press-event first :key-character #\y)
             (is (equal (list here) (handle-focus-and-collect-keys first)))
             (is (null (handle-focus-and-collect-keys second)))
             (is (eq here (port-keyboard-input-focus port)))
             (setf (port-keyboard-input-focus port) (find-pane-named a 'other))
             (send 'climb:window-manager-focus-event second)
             (handle-event here (make-instance 'climb:window-manager-focus-event :sheet here))
             (is (eq here (port-keyboard-input-focus port)))
             (send 'key-press-event second :key-character #\a)
             (is (equal (list there) (handle-focus-and-collect-keys second)))
             (is (eq there (port-keyboard-input-focus port)))
             (handle-focus-and-collect-keys first)
             (setf (port-keyboard-input-focus port) here)
             (send 'climb:window-manager-focus-event second)
             (is (eq :returned (open-keyboard-test-dialog a)))
             (send 'key-press-event second :key-character #\b)
             (is (equal (list there) (handle-focus-and-collect-keys second)))
             (is (eq there (port-keyboard-input-focus port)))
             (setf (port-keyboard-input-focus port) here)
             (send 'climb:window-manager-focus-event second)
             (setf (frame-current-layout b) 'alternate)
             (is (not (sheet-grafted-p there)))
             (send 'key-press-event second :key-character #\c)
             (is (equal (list second) (handle-focus-and-collect-keys second)))
             (is (eq second (port-keyboard-input-focus port)))
             (setf (frame-current-layout b) 'default)
             (setf (port-keyboard-input-focus port) there)
             (send 'climb:window-manager-focus-event first)
             (send 'climb:window-manager-focus-event second)
             (destroy-frame b)
             (handle-focus-and-collect-keys second)
             (is (not (eq there (port-keyboard-input-focus port))))
             (handle-focus-and-collect-keys first)
             (is (eq here (port-keyboard-input-focus port)))
             (send 'key-press-event first :key-character #\z)
             (is (equal (list here) (handle-focus-and-collect-keys first)))))
      (destroy-port port))))

;;; Text gadgets

(test degraft-toolkit.text-field.grafted
  "An activation key runs the activate callback of a grafted text field."
  (with-degraft-frame (frame field)
    (queue-activation field)
    (handle-queued-events field)
    (is (= 1 (activations frame)))))

(test degraft-toolkit.text-field.degrafted
  "A queued activation key is ignored once the text field is degrafted."
  (with-degraft-frame (frame field)
    (queue-activation field)
    (degraft field)
    (handle-queued-events field)
    (is (= 0 (activations frame)))))

;;; Drag and drop

;;; The first event makes the tracking loop synthesize a motion, because the null
;;; port has no modifier state. It is not a motion event, because the queue keeps
;;; only the last motion of each sheet.
(defun drag-integer-over (frame near far &key degraft)
  (let ((source (present-box 42 'integer near)))
    (present-box "destination" 'string far)
    (queue-pointer near 'pointer-enter-event 200 200)
    (queue-pointer far 'pointer-motion-event 5 5)
    (when degraft
      (queue-thunk near (lambda () (degraft far))))
    (queue-pointer near 'pointer-motion-event 200 200)
    (queue-pointer near 'pointer-button-release-event 200 200
                   :button +pointer-left-button+)
    (within-seconds (10)
      (climi::invoke-drag-and-drop 'drag-integer 'degraft-frame source 'string
                                   frame nil t near 5 5))
    (reverse (feedback-log frame))))

(test degraft-toolkit.drag-and-drop.grafted
  "Feedback and highlighting are erased on the window the pointer left."
  (with-degraft-frame (frame near far)
    (let ((log (drag-integer-over frame near far)))
      (is (member (list :highlighting :highlight far t) log :test #'equal))
      (is (member (list :feedback :unhighlight far t) log :test #'equal))
      (is (member (list :highlighting :unhighlight far t) log :test #'equal))
      (is (member (list :feedback :unhighlight near t) log :test #'equal)))))

(test degraft-toolkit.drag-and-drop.degrafted
  "Feedback is not erased on a window that was degrafted during the drag."
  (with-degraft-frame (frame near far)
    (let ((log (drag-integer-over frame near far :degraft t)))
      (is (member (list :highlighting :highlight far t) log :test #'equal))
      (is (null (remove t log :key #'fourth)))
      (is (member (list :feedback :unhighlight near t) log :test #'equal)))))

;;; Input buffer

(defun read-with-buffered-press (near far &key degraft peek)
  (present-box 42 'integer far)
  (queue-pointer far 'pointer-button-press-event 5 5 :button +pointer-left-button+)
  (handle-queued-events far)
  (when degraft (degraft far))
  (with-input-context ('integer)
      (object)
      (stream-read-gesture near :timeout 0 :peek-p peek)
    (integer (list :presentation object))))

(test degraft-toolkit.input-buffer.grafted
  "A buffered press selects a presentation on a grafted window."
  (with-degraft-frame (frame near far)
    (is (equal '(:presentation 42) (read-with-buffered-press near far)))))

(test degraft-toolkit.input-buffer.peeked
  "A press selects a presentation for a program that only peeks."
  (with-degraft-frame (frame near far)
    (is (equal '(:presentation 42) (read-with-buffered-press near far :peek t)))
    (is (null (stream-read-gesture near :timeout 0)))))

(test degraft-toolkit.peek.offers-a-press-once
  "A press that is peeked at and then read is offered once, and once more to a new input context."
  (with-degraft-frame (frame near)
    (let ((offered 0))
      (flet ((offer (stream event)
               (declare (ignore stream event))
               (incf offered))
             (read-press (peek-p)
               (typep (read-gesture :stream near :timeout 0 :peek-p peek-p)
                      'pointer-button-press-event)))
        (queue-pointer near 'pointer-button-press-event 5 5 :button +pointer-left-button+)
        (let ((*pointer-button-press-handler* #'offer))
          (is (read-press t))
          (is (read-press t))
          (is (= 1 offered))
          (let ((climi::*input-context* (list* :another climi::*input-context*)))
            (is (read-press t)))
          (is (= 2 offered))
          (is (read-press nil))
          (is (= 2 offered))
          (is (not (read-press nil))))))))

(test degraft-toolkit.peek.click-behind-an-accept
  "A click that comes behind the end of an ACCEPT does not take the place of its value."
  (with-degraft-frame (frame near)
    (present-box 42 'integer near)
    (map nil (lambda (character) (climi::stream-append-gesture near character)) "7")
    (climi::stream-append-gesture near #\Return)
    (queue-pointer near 'pointer-button-press-event 5 5 :button +pointer-left-button+)
    (is (eql 7 (with-input-context ('integer) (object)
                   (within-seconds (10) (accept 'integer :stream near :prompt nil))
                 (integer (list :presentation object)))))
    (is (typep (stream-read-gesture near :timeout 0 :pointer-button-press-handler nil)
               'pointer-button-press-event))))

(defun elapsed-seconds (function)
  (let ((start (get-internal-real-time)))
    (funcall function)
    (/ (- (get-internal-real-time) start) internal-time-units-per-second)))

(test degraft-toolkit.peek.timeout
  "Peeking waits for the time that it is given."
  (with-degraft-frame (frame near)
    (let ((result nil))
      (is (<= 1/5 (elapsed-seconds
                   (lambda ()
                     (setf result (multiple-value-list
                                   (read-gesture :stream near :peek-p t :timeout 1/4)))))))
      (is (equal '(nil :timeout) result)))))

(test degraft-toolkit.peek.waits
  "Peeking without a time waits for a gesture, and leaves it."
  (when (member :clim-mp *features*)
    (with-degraft-frame (frame near)
      (let ((process (clim-sys:make-process
                      (lambda () (sleep 1/4) (queue-activation near)))))
        (declare (ignorable process))
        (is (<= 1/5 (elapsed-seconds
                     (lambda ()
                       (is (eql #\Return (within-seconds (10)
                                           (read-gesture :stream near :peek-p t))))))))
        (is (eql #\Return (read-gesture :stream near :timeout 0)))))))

(test degraft-toolkit.input-buffer.degrafted
  "A buffered press is dropped once its window is degrafted."
  (with-degraft-frame (frame near far)
    (is (null (read-with-buffered-press near far :degraft t)))))

(test degraft-toolkit.input-buffer.available
  "A dropped press is not reported as available input."
  (with-degraft-frame (frame near far)
    (queue-pointer far 'pointer-button-press-event 5 5 :button +pointer-left-button+)
    (handle-queued-events far)
    (climi::stream-append-gesture near #\a)
    (degraft far)
    (is (eql #\a (stream-read-gesture near :peek-p t)))
    (is (eql #\a (stream-read-gesture near :timeout 0)))
    (is (null (stream-read-gesture near :peek-p t :timeout 0)))))

;;; Accepting values

(defun first-query (pane)
  (climi::find-av-query "First" pane))

(test degraft-toolkit.accept-query.grafted
  "Accepting a query wakes up the reader of a grafted pane."
  (with-degraft-frame (frame queries)
    (redisplay-frame-pane frame queries :force-p t)
    (handle-queued-events queries)
    (climi::av-accept-query (first-query queries))
    (is (typep (event-read-no-hang queries) 'pointer-motion-event))))

(test degraft-toolkit.accept-query.degrafted
  "Accepting a query tells its editor on a degrafted pane, but signals no accelerator."
  (with-degraft-frame (frame queries)
    (redisplay-frame-pane frame queries :force-p t)
    (degraft queries)
    (let ((signalled '()))
      (handler-bind ((climi::editor-gesture (lambda (condition)
                                              (declare (ignore condition))
                                              (push :editor signalled)))
                     (accelerator-gesture (lambda (condition)
                                            (declare (ignore condition))
                                            (push :accelerator signalled))))
        (finishes (climi::av-accept-query (first-query queries))))
      (is (equal '(:editor) signalled)))))

(test degraft-toolkit.resynchronize.degrafted
  "A degrafted pane with a selected query can be resynchronized."
  (with-degraft-frame (frame queries)
    (redisplay-frame-pane frame queries :force-p t)
    (setf (climi::selected-query queries) (first-query queries))
    (degraft queries)
    (finishes (climi::accept-values-resynchronize queries))))

(test degraft-toolkit.select-query.degrafted
  "Selecting a query of a degrafted pane does not redisplay it."
  (with-degraft-frame (frame queries)
    (redisplay-frame-pane frame queries :force-p t)
    (degraft queries)
    (finishes (climi::av-select-query (first-query queries)))
    (is (eq (first-query queries) (climi::selected-query queries)))))

(defun run-dialog (stream &key cancel)
  (let ((dialog nil))
    (when cancel
      (queue-thunk stream (lambda () (invoke-restart 'climi::cancel))))
    (let ((result (restart-case
                      (within-seconds (2)
                        (accepting-values (stream :initially-select-query-identifier 'query)
                          (setf dialog stream)
                          (accept 'integer :stream stream :prompt "Number" :default 1
                                           :query-identifier 'query)))
                    (abort () :aborted))))
      (values dialog result))))

(test degraft-toolkit.initial-query.open
  "The initial query of an open dialog is selected."
  (with-degraft-frame (frame near)
    (multiple-value-bind (dialog result) (run-dialog near)
      (is (eq :timeout result))
      (is-true (climi::selected-query dialog)))))

(test degraft-toolkit.initial-query.closed
  "The initial query is not started after an earlier event closed the dialog."
  (with-degraft-frame (frame near)
    (multiple-value-bind (dialog result) (run-dialog near :cancel t)
      (is (eq :aborted result))
      (is (null (climi::selected-query dialog)))
      (is (not (eq :timeout (within-seconds (2) (handle-queued-events near)))))
      (is (null (climi::selected-query dialog))))))
