(cl:in-package #:clim-properties)

;;; Faults in a running frame. The frame below calls FAULT-POINT in each kind of
;;; function that an application gives to the toolkit. A trial arms one of these
;;; places, makes the program reach it, takes a restart or leaves in another way, and
;;; compares the state of the frame and the port with what it was before.

(define-condition fault-injected (error)
  ((site :initarg :site :reader fault-injected-site))
  (:report (lambda (condition stream)
             (format stream "Injected at ~S" (fault-injected-site condition)))))

(defvar *fault-site* nil
  "The place that fails when the program reaches it next.")

(defvar *fault-action* nil
  "What happens there: a function of the place.")

(defun fault-point (site)
  (when (eq site *fault-site*)
    (setf *fault-site* nil)
    (funcall *fault-action* site)))

(defun fault-signal (site)
  (error 'fault-injected :site site))

;;; The frame

(eval-when (:compile-toplevel :load-toplevel :execute)
  (define-presentation-type fault-row ()))

(define-presentation-method present (row (type fault-row) stream (view textual-view) &key)
  (write-string "row " stream)
  (fault-point :present)
  (format stream "~D" row))

(define-presentation-method accept ((type fault-row) stream (view textual-view) &key)
  (let ((token (read-token stream)))
    (fault-point :accept)
    (or (parse-integer token :junk-allowed t)
        (simple-parse-error "~S is not a row" token))))

(define-presentation-method highlight-presentation ((type fault-row) record stream state)
  (declare (ignore record stream state))
  (fault-point :highlight)
  (call-next-method))

(defclass fault-canvas (basic-pane) ())

(defmethod compose-space ((pane fault-canvas) &key width height)
  (declare (ignore width height))
  (fault-point :compose)
  (make-space-requirement :width 60 :height 24))

(defmethod handle-repaint ((pane fault-canvas) region)
  (declare (ignore region))
  (with-bounding-rectangle* (x1 y1 x2 y2) pane
    (draw-rectangle* pane x1 y1 x2 y2 :ink +white+)
    (with-drawing-options (pane :ink +red+ :line-thickness 3)
      (fault-point :repaint)
      (draw-line* pane x1 y1 x2 y2)))
  (fault-point :repainted))

(defvar *fault-canvas-events* 0
  "The number of button events that the canvas got.")

(defmethod handle-event ((pane fault-canvas) (event pointer-button-press-event))
  (incf *fault-canvas-events*)
  (fault-point :event))

(defmethod handle-event ((pane fault-canvas) (event pointer-button-release-event))
  (incf *fault-canvas-events*))

(defparameter *fault-nestings*
  '(:plain :text :presentation :table :item-list :graph :border :updating :buffered
    :unrecorded :undrawn :options :clipping :transformation :margins :filling :record
    :detached-record :space-requirements :text-style)
  "What a display function or a command may be inside of when it fails.")

(defun fault-call-nested (nesting stream function)
  (ecase nesting
    (:plain (funcall function))
    (:text (write-string "part" stream) (funcall function))
    (:presentation (with-output-as-presentation (stream 1 'fault-row)
                     (write-string "part" stream)
                     (funcall function)))
    (:table (formatting-table (stream)
              (formatting-row (stream)
                (formatting-cell (stream)
                  (write-string "part" stream)
                  (funcall function)))))
    (:item-list (formatting-item-list (stream)
                  (formatting-cell (stream)
                    (write-string "part" stream)
                    (funcall function))))
    (:graph (format-graph-from-roots '(1)
                                     (lambda (node stream)
                                       (format stream "~D" node)
                                       (funcall function))
                                     (constantly '())
                                     :stream stream))
    (:border (surrounding-output-with-border (stream)
               (write-string "part" stream)
               (funcall function)))
    (:updating (updating-output (stream :unique-id :nested)
                 (write-string "part" stream)
                 (funcall function)))
    (:buffered (with-output-buffered (stream)
                 (write-string "part" stream)
                 (funcall function)))
    (:unrecorded (with-output-recording-options (stream :record nil :draw t)
                   (funcall function)))
    (:undrawn (with-output-recording-options (stream :record t :draw nil)
                (write-string "part" stream)
                (funcall function)))
    (:options (with-drawing-options (stream :ink +red+ :line-thickness 4)
                (write-string "part" stream)
                (funcall function)))
    (:clipping (with-drawing-options (stream :clipping-region (make-rectangle* 0 0 9 9))
                 (funcall function)))
    (:transformation (with-translation (stream 7 5)
                       (write-string "part" stream)
                       (funcall function)))
    (:margins (with-temporary-margins (stream :left '(:absolute 20))
                (write-string "part" stream)
                (funcall function)))
    (:filling (filling-output (stream :fill-width '(8 :character))
                (write-string "some part" stream)
                (funcall function)))
    (:record (with-new-output-record (stream)
               (write-string "part" stream)
               (funcall function)))
    (:detached-record (with-output-to-output-record (stream)
                        (write-string "part" stream)
                        (funcall function)))
    (:space-requirements (changing-space-requirements ()
                           (funcall function)))
    (:text-style (with-text-face (stream :bold)
                   (with-text-size (stream :large)
                     (write-string "part" stream)
                     (funcall function))))))

(define-application-frame robust-fault ()
  ((changes :initform 0 :accessor fault-changes)
   (nesting :initform :plain :accessor fault-nesting)
   (answers :initform 0 :accessor fault-answers))
  (:menu-bar t)
  (:pointer-documentation t)
  (:top-level (default-frame-top-level :command-parser 'fault-parse-command
                                       :partial-command-parser 'fault-complete-command))
  (:panes
   (document :application :display-function 'fault-display-document
                          :display-time :command-loop :scroll-bars nil
                          :end-of-line-action :allow :end-of-page-action :allow)
   (outline :application :display-function 'fault-display-outline
                         :incremental-redisplay t :scroll-bars nil
                         :end-of-line-action :allow :end-of-page-action :allow)
   (canvas (make-pane 'fault-canvas))
   (button :push-button :label "Push"
                        :activate-callback (lambda (gadget)
                                             (declare (ignore gadget))
                                             (fault-point :activate)))
   (toggle :toggle-button :label "Toggle" :value nil
                          :value-changed-callback (lambda (gadget value)
                                                    (declare (ignore gadget value))
                                                    (fault-point :value-changed)))
   (option :option-pane :items '("One" "Two") :value "One")
   (interactor :interactor :scroll-bars nil))
  (:layouts (default (vertically (:width 360 :height 420)
                       (+fill+ document)
                       (80 outline)
                       (horizontally () button toggle option (horizontally () canvas))
                       (80 interactor)))))

(defmethod frame-standard-output :around ((frame robust-fault))
  (fault-point :standard-output)
  (call-next-method))

(defun fault-parse-command (command-table stream)
  (fault-point :parser)
  (multiple-value-prog1 (command-line-command-parser command-table stream)
    (fault-point :parsed)))

(defun fault-complete-command (command-table stream command start &rest arguments)
  (fault-point :partial-parser)
  (apply #'command-line-read-remaining-arguments-for-partial-command
         command-table stream command start arguments))

(defun fault-display-document (frame stream)
  (format stream "Changes: ~D~%" (fault-changes frame))
  (dolist (row '(1 2 3))
    (present row 'fault-row :stream stream :single-box t)
    (terpri stream))
  (when (eq *fault-site* :display)
    (fault-call-nested (fault-nesting frame) stream (lambda () (fault-point :display)))))

(defun fault-display-outline (frame stream)
  (dotimes (line 3)
    (updating-output (stream :unique-id line
                             :cache-value (floor (+ line (fault-changes frame)) 2))
      (format stream "Line ~D: ~D" line (floor (+ line (fault-changes frame)) 2))
      (when (= line 1)
        (fault-point :outline))
      (terpri stream))))

(define-robust-fault-command (com-fault-answer :name "Answer") ()
  (incf (fault-answers *application-frame*)))

(define-robust-fault-command (com-fault-change :name "Change" :menu t) ()
  (incf (fault-changes *application-frame*)))

(make-command-table 'fault-submenu :menu '(("Change again" :command com-fault-change))
                                   :errorp nil)

(add-menu-item-to-command-table 'robust-fault "More" :menu 'fault-submenu
                                :after :end :errorp nil)

(define-robust-fault-command (com-fault-body :name "Body") ()
  (let ((stream (find-pane-named *application-frame* 'interactor)))
    (fault-call-nested (fault-nesting *application-frame*) stream
                       (lambda () (fault-point :command)))
    (fresh-line stream)))

(define-robust-fault-command (com-fault-compose :name "Compose") ()
  (change-space-requirements (find-pane-named *application-frame* 'canvas)))

(define-robust-fault-command (com-fault-pick :name "Pick") ((row 'fault-row))
  (declare (ignore row)))

(define-robust-fault-command (com-fault-join :name "Join")
    ((from 'fault-row) (to 'fault-row))
  (declare (ignore from to)))

(define-presentation-to-command-translator fault-pick
    (fault-row com-fault-pick robust-fault
     :gesture :select
     :tester ((object) (declare (ignore object)) (fault-point :tester) t)
     :pointer-documentation ((object stream)
                             (format stream "Pick ~D" object)
                             (fault-point :documentation)))
    (object)
  (fault-point :translator)
  (list object))

(defun fault-drag-feedback (frame presentation stream x0 y0 x1 y1 state)
  (when (eq state :highlight)
    (fault-point :drag-feedback))
  (frame-drag-and-drop-feedback frame presentation stream x0 y0 x1 y1 state))

(define-drag-and-drop-translator fault-drag
    (fault-row command fault-row robust-fault
     :gesture :describe
     :destination-tester ((object) (declare (ignore object)) (fault-point :drag-tester) t)
     :feedback fault-drag-feedback)
    (object destination-object)
  (fault-point :drag-body)
  `(com-fault-join ,object ,destination-object))

;;; Commands that wait for input inside of something that must be undone. Each can be
;;; left with a throw.

(defun fault-dialog (own-window)
  (let ((stream (find-pane-named *application-frame* 'interactor)) (number 1))
    (flet ((ask (stream)
             (setf number (accept 'integer :stream stream :prompt "Number"
                                           :query-identifier 'number :default number))
             (terpri stream)
             (accept-values-command-button (stream :query-identifier 'button) "Do"
               (fault-point :dialog-button))
             (fault-point (if own-window :own-dialog :dialog))))
      (if own-window
          (accepting-values (stream :own-window t :label "Fault") (ask stream))
          (accepting-values (stream) (ask stream))))))

(defvar *fault-chosen* nil
  "What the menu returned.")

(defun fault-menu ()
  (menu-choose '(1 2 3) :printer (lambda (item stream)
                                   (format stream "Item ~D" item)
                                   (when (eql item 2)
                                     (fault-point :menu)))))

(defun fault-track (multiple-window)
  (let ((stream (find-pane-named *application-frame* 'document)))
    (tracking-pointer (stream :multiple-window multiple-window)
      (:pointer-motion () (fault-point :track))
      (:pointer-button-press () (return-from fault-track nil)))))

(defun fault-track-presentations ()
  (let ((stream (find-pane-named *application-frame* 'document)))
    (tracking-pointer (stream :highlight t :context-type 'fault-row)
      (:presentation () (fault-point :track-presentation))
      (:pointer-motion () nil)
      (:pointer-button-press () (return-from fault-track-presentations nil)))))

(defun fault-dragging ()
  (let ((stream (find-pane-named *application-frame* 'document)))
    (dragging-output (stream)
      (draw-rectangle* stream 5 5 25 25 :ink +red+))))

(defun fault-accept ()
  (let ((stream (find-pane-named *application-frame* 'interactor)))
    (accept 'fault-row :stream stream :prompt "Row")))

(defparameter *fault-contexts*
  '(:dialog :own-window :menu :track :track-windows :track-presentations :dragging :accept
    :buffered))

(define-robust-fault-command (com-fault-wait :name "Wait") ((context 'symbol))
  (catch 'fault-exit
    (ecase context
      (:dialog (fault-dialog nil))
      (:own-window (fault-dialog t))
      (:menu (setf *fault-chosen* (fault-menu)))
      (:track (fault-track nil))
      (:track-windows (fault-track t))
      (:track-presentations (fault-track-presentations))
      (:dragging (fault-dragging))
      (:accept (fault-accept))
      (:buffered (with-output-buffered ((find-pane-named *application-frame* 'document))
                   (fault-accept))))))

;;; A second frame on the port

(define-application-frame robust-neighbour ()
  ((answers :initform 0 :accessor fault-answers))
  (:menu-bar nil)
  (:panes (output :application :display-function 'fault-display-neighbour
                               :scroll-bars nil))
  (:layouts (default (vertically (:width 120 :height 80) output)))
  (:geometry :left 600 :top 20))

(defun fault-display-neighbour (frame stream)
  (format stream "Answers: ~D" (fault-answers frame)))

(define-robust-neighbour-command (com-neighbour-answer :name t) ()
  (incf (fault-answers *application-frame*)))

;;; Input

(defun fault-pane (session name)
  (flet ((menu-bar-items ()
           (sheet-children (climi::frame-menu-bar-pane (robust-frame session)))))
    (case name
      (menu-bar (first (menu-bar-items)))
      (submenu (find-if (lambda (item) (typep item 'climi::menu-button-submenu-pane))
                        (menu-bar-items)))
      (t (find-pane-named (robust-frame session) name)))))

(defun fault-move-to (session sheet x y)
  (multiple-value-bind (x y) (transform-position (sheet-native-transformation sheet) x y)
    (multiple-value-bind (origin-x origin-y) (sheets-window-origin (sheet-mirror sheet))
      (sheets-server-move-pointer (robust-port session)
                                  (floor (+ origin-x x)) (floor (+ origin-y y))))))

(defun fault-center (region)
  (with-bounding-rectangle* (x1 y1 x2 y2) region
    (values (/ (+ x1 x2) 2) (/ (+ y1 y2) 2))))

(defun fault-move-to-pane (session name)
  (let ((pane (fault-pane session name)))
    (multiple-value-call #'fault-move-to session pane (fault-center pane))))

(defun fault-find-presentation (stream predicate)
  (labels ((search-record (record)
             (if (and (presentationp record) (funcall predicate record))
                 (return-from fault-find-presentation record)
                 (map-over-output-records #'search-record record))))
    (search-record (stream-output-history stream))
    nil))

(defun fault-move-to-presentation (session pane predicate)
  (let* ((pane (fault-pane session pane))
         (record (fault-find-presentation pane predicate)))
    (holds record "there is no such presentation")
    (multiple-value-call #'fault-move-to session pane (fault-center record))))

(defun fault-move-to-row (session row)
  (fault-move-to-presentation session 'document
                              (lambda (record) (eql (presentation-object record) row))))

(defun fault-queue-event (session class &rest arguments)
  (let ((sheet (frame-top-level-sheet (robust-frame session))))
    (queue-event sheet (apply #'make-instance class :sheet sheet arguments))))

(defun fault-send-command (session command)
  (fault-queue-event session 'climi::execute-command-event
                     :frame (robust-frame session) :command command))

(defun fault-perform (session operation)
  (let ((port (robust-port session))
        (window (robust-frame-window session)))
    (destructuring-bind (kind &rest arguments) operation
      (ecase kind
        (:command (fault-send-command session arguments))
        (:row (fault-move-to-row session (first arguments)))
        (:pane (fault-move-to-pane session (first arguments)))
        (:dialog-button
         (fault-move-to-presentation
          session 'interactor
          (lambda (record)
            (let ((type (presentation-type record)))
              (eq (if (consp type) (first (alexandria:ensure-list (first type))) type)
                  'climi::accept-values-command-button)))))
        (:press (sheets-server-press port (getf *robust-buttons* (first arguments))))
        (:release (let ((button (getf *robust-buttons* (first arguments))))
                    (when (logtest button (sheets-port-held-buttons port))
                      (sheets-server-release port button))))
        (:key (robust-send-key port window (first arguments)))
        (:type (loop for character across (first arguments)
                     do (robust-send-character port window character)))
        (:expose (robust-server-expose port window 0 0
                                       (floor (sheets-window-width window))
                                       (floor (sheets-window-height window))))
        (:delete (sheets-send-server-event port :delete window))
        (:end-from-outside
         (fault-end-from-outside (robust-frame session) (first arguments)))
        (:key-without-character
         (robust-press-key port window (first arguments) nil 0))
        (:call (funcall (first arguments) session))
        (:do (fault-queue-event session 'climi::lambda-event :thunk (first arguments)))))))

;;; What must be the same after a fault

(defun fault-stream-state (stream)
  (let ((medium (sheet-medium stream)))
    (list :buffering (and (climi::stream-buffering-output-p stream) t)
          :pending (and (climi::stream-output-pending-p stream) t)
          :recording (stream-recording-p stream)
          :drawing (stream-drawing-p stream)
          :in-history (eq (stream-current-output-record stream)
                          (stream-output-history stream))
          :redisplaying (and (climi::stream-redisplaying-p stream) t)
          :locked (climi::output-history-lock-owner (stream-output-history stream))
          :end-of-line (stream-end-of-line-action stream)
          :end-of-page (stream-end-of-page-action stream)
          :view (stream-default-view stream)
          :text-style (medium-text-style medium)
          :ink (medium-ink medium)
          :line-style (medium-line-style medium)
          :clipped (not (region-equal (medium-clipping-region medium) +everywhere+))
          :transformed (not (identity-transformation-p (medium-transformation medium)))
          :margins (climi::stream-text-margins stream)
          :cursor (let ((cursor (stream-text-cursor stream)))
                    (and cursor (cursor-visibility cursor))))))

(defun fault-frame-state (frame)
  (append
   (list :state (frame-state frame)
         :command-table (frame-command-table frame)
         :name (frame-pretty-name frame)
         :highlighted (climi::frame-highlited-presentation frame)
         :input (frame-standard-input frame)
         :output (frame-standard-output frame))
   (let ((documentation (frame-pointer-documentation-output frame)))
     (when documentation
       (list :documentation
             (zerop (output-record-count (stream-output-history documentation))))))
   (let ((states '()))
     (climi::map-over-sheets (lambda (sheet)
                               (when (typep sheet 'clim-stream-pane)
                                 (push (fault-stream-state sheet) states)
                                 (push (pane-name sheet) states)))
                             (frame-top-level-sheet frame))
     states)))

(defun fault-dynamic-state ()
  "The variables of the application at the place where it waits for input."
  (list :application-frame *application-frame*
        :input-contexts (length *input-context*)
        :abort-gestures *abort-gestures*
        :standard-output *standard-output*
        :query-io *query-io*
        :pointer-documentation *pointer-documentation-output*
        :dialog climi::*accepting-values-stream*
        :dragged climi::*dragged-presentation*
        :changing-stream climi::*changing-stream*))

(defun fault-port-state (port)
  (list :grab (climi::port-grabbed-sheet port)
        :pressed (climi::port-pressed-sheet port)
        :focus (port-keyboard-input-focus port)
        :windows (length (sheets-port-live-windows port))
        :frames (loop for manager in (climi::frame-managers port)
                      append (copy-list (frame-manager-frames manager)))
        :processes (length (clim-sys:all-processes))
        :faults (sheets-port-faults port)))

(defun fault-state (session neighbour)
  (list :port (fault-port-state (robust-port session))
        :dynamic (fault-dynamic-state)
        :frame (fault-frame-state (robust-frame session))
        :neighbour (fault-frame-state neighbour)))

(defun fault-state-changes (before after &optional path)
  "The places where two states differ, as lists of a path, the old and the new value."
  (loop for (key old) on before by #'cddr
        for new = (getf after key '#:missing)
        for here = (append path (list key))
        append (cond ((and (consp old) (consp new) (symbolp (first old)) (first old)
                           (evenp (length old)) (evenp (length new)))
                      (fault-state-changes old new here))
                     ((not (equalp old new)) (list (list here old new))))))

;;; Running one fault

(defstruct (fault-report (:copier nil))
  (debugged '())
  (outcome nil))

(defun fault-debugger (report restarts outside limit)
  "A debugger hook that takes the first of RESTARTS that the program offers, at most
LIMIT times."
  (lambda (condition hook)
    (declare (ignore hook))
    (let ((offered (remove-if (lambda (restart) (member restart outside))
                              (compute-restarts condition))))
      (push condition (fault-report-debugged report))
      (holds (<= (length (fault-report-debugged report)) limit)
             "the debugger is entered again with: ~A" condition)
      (let ((restart (loop for name in restarts
                           thereis (find name offered :key #'restart-name))))
        (holds restart "none of the restarts ~S is offered" restarts)
        (classify (restart-name restart))
        (invoke-restart restart)))))

(defun fault-paced (function)
  (list :paced function))

(defun fault-script (session neighbour site action operations restores finish)
  "Check that the application is idle, arm SITE, perform OPERATIONS and, if RESTORES
is true, check that nothing is left of the fault.
FINISH is called with the session at the end, after one more command."
  (let ((before nil) (port (robust-port session)) (frame (robust-frame session)))
    (flet ((leave ()
             (dolist (button '(:left :middle))
               (fault-perform session (list :release button)))
             (sheets-server-move-pointer port 900 900)))
      (append
       (list (fault-paced #'leave)
             (fault-paced (lambda ()
                            (setf before (fault-state session neighbour)
                                  *fault-site* site
                                  *fault-action* action)
                            (fault-perform session (first operations)))))
       (unless restores
         (list (lambda () (fault-notice-orphan frame))))
       (loop for operation in (rest operations)
             collect (let ((operation operation))
                       (fault-paced (lambda () (fault-perform session operation)))))
       (when restores
         (list (fault-paced (lambda ()
                              (holds (null *fault-site*) "the place is not reached")
                              (leave)))
               (fault-paced (lambda ()
                              (robust-ask session)
                              (fault-perform session '(:command com-fault-answer))))
               (fault-paced (lambda ()
                              (holds (robust-answered session)
                                     "the application does not handle events")
                              (holds (= (fault-answers frame) 1)
                                     "the application does not run commands")
                              (let ((changes (fault-state-changes
                                              before (fault-state session neighbour))))
                                (when (assoc :press operations)
                                  (setf changes (remove '(:port :focus) changes
                                                        :key #'first :test #'equal)))
                                (holds (null changes)))
                              (holds (sheet-ancestor-p (port-keyboard-input-focus port)
                                                       (frame-top-level-sheet frame)))
                              (funcall (robust-checker session) session)
                              (fault-perform session '(:command com-fault-change))))
               (fault-paced (lambda () (funcall finish session)))))))))

(defun fault-run-neighbour (port neighbour)
  "The other frame takes a command after the first one has ended."
  (disable-frame neighbour)
  (setf (sheets-port-script port)
        (list (fault-paced
               (lambda ()
                 (let ((sheet (frame-top-level-sheet neighbour)))
                   (queue-event sheet (make-instance 'climi::execute-command-event
                                                     :sheet sheet :frame neighbour
                                                     :command '(com-neighbour-answer))))))
              (fault-paced (lambda ()
                             (holds (= (fault-answers neighbour) 1)
                                    "the other frame does not run commands")))))
  (catch 'sheets-script-exhausted
    (run-frame-top-level neighbour)))

(defun fault-run (server-path site operations
                  &key (action #'fault-signal) (restarts '(abort)) (nesting :plain)
                    (check (constantly nil)) (debugged 1) (outcome :exhausted)
                    (first-site nil) (finish (constantly nil)))
  "Run the frame and a neighbour. Return the report after all checks."
  (robust-call-with-port
   server-path
   (lambda (port)
     (let* ((*fault-site* first-site)
            (*fault-action* action)
            (manager (find-frame-manager :port port))
            (neighbour (make-application-frame 'robust-neighbour :frame-manager manager
                                                                 :enable t))
            (windows (length (sheets-port-live-windows port)))
            (frame (make-application-frame 'robust-fault :frame-manager manager))
            (session (make-robust-session :port port :frame frame :checker check))
            (report (make-fault-report))
            (sb-ext:*invoke-debugger-hook* (fault-debugger report restarts (compute-restarts)
                                                             (max debugged 1))))
       (setf (fault-nesting frame) nesting
             (sheets-port-script port)
             (fault-script session neighbour site action operations
                           (eq outcome :exhausted) finish)
             (fault-report-outcome report)
             (catch 'sheets-script-exhausted
               (handler-bind (((or fault-injected climi::frame-port-terminated)
                                #'invoke-debugger))
                 (run-frame-top-level frame))
               :exited))
       (holds (null *fault-site*) "the place is not reached")
       (holds (= (length (fault-report-debugged report)) debugged)
              "the condition does not reach the debugger")
       (holds (eq (fault-report-outcome report) outcome))
       (unless (eq (frame-state frame) :disowned)
         (destroy-frame frame))
       (holds (null (climi::port-grabbed-sheet port)))
       (holds (= (length (sheets-port-live-windows port)) windows)
              "windows are left after the frame")
       (holds (null (sheets-port-faults port)))
       (fault-run-neighbour port neighbour)
       report))))

;;; Conditions in application code

(defparameter *fault-sites*
  '((:display (:command com-fault-change))
    (:present (:command com-fault-change))
    (:outline (:command com-fault-change))
    (:command (:command com-fault-body))
    (:accept (:command com-fault-wait :accept) (:type "1") (:key :return))
    (:highlight (:row 2))
    (:tester (:row 2))
    (:documentation (:row 2))
    (:translator (:row 2) (:press :left))
    (:activate (:pane button) (:press :left) (:release :left))
    (:value-changed (:pane toggle) (:press :left) (:release :left))
    (:compose (:command com-fault-compose))
    (:parser (:command com-fault-body))
    (:parsed (:type "Body") (:key :return))
    (:partial-parser (:type "Pick") (:key :return))
    (:repaint (:expose))
    (:repainted (:expose))
    (:event (:pane canvas) (:press :left))
    (:drag-feedback (:row 1) (:press :middle) (:row 2) (:release :middle))
    (:drag-tester (:row 1) (:press :middle) (:row 2) (:release :middle))
    (:drag-body (:row 1) (:press :middle) (:row 2) (:release :middle))
    (:dialog (:command com-fault-wait :dialog))
    (:own-dialog (:command com-fault-wait :own-window))
    (:dialog-button (:command com-fault-wait :dialog) (:dialog-button) (:press :left)
     (:release :left))
    (:menu (:command com-fault-wait :menu))
    (:track (:command com-fault-wait :track) (:pane document))
    (:track-presentation (:command com-fault-wait :track-presentations) (:row 2)))
  "For each place the input that makes the program reach it.")

(defparameter *fault-display-sites* '(:display :present :outline))

(defun gen-fault-site (&optional (sites (mapcar #'first *fault-sites*)))
  (apply #'gen-member sites))

(defparameter *fault-frame-sites* '((:standard-output (:command com-fault-body)))
  "The same for places outside of the command level, which offer no restart to return to it.")

(defun gen-fault-nesting ()
  (apply #'gen-member *fault-nestings*))

(defparameter *fault-gestures*
  '((:drag (:row 1) (:press :middle) (:row 2))
    (:option (:pane option) (:press :left) (:release :left))
    (:menu-bar (:pane menu-bar) (:press :left) (:pane canvas)))
  "Contexts that a gesture opens instead of a command.")

(defun gen-fault-context ()
  (apply #'gen-member (append *fault-contexts* (mapcar #'first *fault-gestures*))))

(defun fault-enter (context)
  "The input that makes the frame wait in CONTEXT."
  (or (rest (assoc context *fault-gestures*))
      `((:command com-fault-wait ,context) (:pane document) (:row 2))))

(defun fault-signal-at (server-path site nesting &rest arguments)
  (classify site)
  (apply #'fault-run server-path site
         (rest (assoc site (append *fault-sites* *fault-frame-sites*)))
         :nesting nesting
         arguments))

(defproperty robust.null.abort-restores-frame
    ((site (gen-fault-site)) (nesting (gen-fault-nesting)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-signal-at '(:robust-null) site nesting :restarts '(abort climi::skip-redisplay)))

;;; Leaving a place that waits for input

(defun fault-leave (exit)
  (ecase exit
    (:throw (lambda (&rest site) (declare (ignore site)) (throw 'fault-exit nil)))
    (:abort (lambda (&rest site) (declare (ignore site)) (abort)))
    (:error (lambda (&rest site) (declare (ignore site)) (fault-signal :event)))))

(defproperty robust.null.leaving-input-restores-frame
    ((context (gen-fault-context)) (exit (gen-member :throw :abort :error)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (classify context)
  (when (and (eq exit :throw) (assoc context *fault-gestures*))
    (discard))
  (fault-run '(:robust-null) nil
             `(,@(fault-enter context) (:do ,(fault-leave exit)))
             :debugged (if (eq exit :error) 1 0)))

;;; Ending the frame while it waits for input

(defun fault-notice-orphan (frame)
  "Fail if an event loop still reads the queue of FRAME after FRAME is gone. Such a
queue has no port, and only a scheduled event can reach it."
  (let ((sheet (frame-top-level-sheet frame)))
    (schedule-event sheet
                    (make-instance 'climi::lambda-event
                                   :sheet sheet
                                   :thunk (lambda ()
                                            (holds (not (eq (frame-state frame) :disowned))
                                                   "the program waits after its frame is gone")))
                    0.1)))

(defun fault-map-frames (function)
  (map-over-frames (lambda (frame)
                     (when (typep frame 'robust-fault)
                       (funcall function frame)))
                   :port (port *application-frame*)))

(defun fault-end (exit)
  (ecase exit
    (:delete '(:delete))
    (:exit `(:do ,(lambda () (fault-map-frames #'frame-exit))))
    (:exit-from-outside '(:end-from-outside :exit))
    (:destroy `(:do ,(lambda () (fault-map-frames #'destroy-frame))))
    (:destroy-from-outside '(:end-from-outside :destroy))
    (:disown `(:do ,(lambda ()
                      (fault-map-frames
                       (lambda (frame) (disown-frame (frame-manager frame) frame))))))))

(defproperty robust.null.ending-frame-leaves-nothing
    ((context (gen-fault-context)) (exit (gen-member :delete :exit)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (classify context)
  (when (eq context :own-window)
    (discard))
  (fault-end-in context exit))

(defun fault-end-in (context exit)
  (fault-run '(:robust-null) nil
             `(,@(fault-enter context) ,(fault-end exit))
             :debugged 0 :outcome :exited))

;;; Faults of the port. A request is refused once, or the connection is lost and
;;; every later request fails.

(define-condition fault-connection-lost (error) ()
  (:report "The connection to the window server is lost"))

(defvar *fault-connection-lost-p* nil)

(defun fault-lose-connection (&rest site)
  (declare (ignore site))
  (setf *fault-connection-lost-p* t))

(defun fault-port-request (site)
  (fault-point site)
  (when *fault-connection-lost-p*
    (error 'fault-connection-lost)))

(defmethod climi::port-connection-lost-p ((port robust-port-mixin)
                                          (condition fault-connection-lost))
  t)

(defmethod process-next-event :before ((port robust-port-mixin) &key wait-function timeout)
  (declare (ignore wait-function timeout))
  (fault-port-request :events))

(defmethod realize-mirror :before ((port robust-port-mixin) (sheet mirrored-sheet-mixin))
  (fault-port-request :realize))

(defmethod destroy-mirror :before ((port robust-port-mixin) (sheet mirrored-sheet-mixin))
  (fault-port-request :destroy))

(defmethod climb:enable-mirror :before ((port robust-port-mixin) (sheet mirrored-sheet-mixin))
  (fault-port-request :enable))

(defmethod climb:disable-mirror :before ((port robust-port-mixin) (sheet mirrored-sheet-mixin))
  (fault-port-request :disable))

(defmethod climb:set-mirror-geometry :before ((port robust-port-mixin)
                                              (sheet mirrored-sheet-mixin) region)
  (declare (ignore region))
  (fault-port-request :geometry))

(defmethod climi::port-grab-pointer :before ((port robust-port-mixin) pointer sheet
                                             &key multiple-window)
  (declare (ignore pointer sheet multiple-window))
  (fault-port-request :grab))

(defmethod climi::port-ungrab-pointer :before ((port robust-port-mixin) pointer sheet)
  (declare (ignore pointer sheet))
  (fault-port-request :ungrab))

(defmethod medium-draw-text* :before ((medium sheets-medium) string x y start end
                                      align-x align-y toward-x toward-y transform-glyphs)
  (declare (ignore string x y start end align-x align-y toward-x toward-y transform-glyphs))
  (when (typep (port medium) 'robust-port-mixin)
    (fault-port-request :draw)))

(defmethod medium-finish-output :before ((medium sheets-medium))
  (when (typep (port medium) 'robust-port-mixin)
    (fault-port-request :flush)))

(defmethod medium-force-output :before ((medium sheets-medium))
  (when (typep (port medium) 'robust-port-mixin)
    (fault-port-request :flush)))

(define-robust-fault-command (com-fault-resize :name "Resize") ()
  (layout-frame *application-frame* 340 400)
  (layout-frame *application-frame* 360 420))

(defparameter *fault-requests*
  '((:events (:expose))
    (:draw (:expose))
    (:realize (:command com-fault-wait :menu))
    (:enable (:command com-fault-wait :menu))
    (:geometry (:command com-fault-resize))
    (:grab (:command com-fault-wait :track)))
  "For each request to the server the input that leads to it.")

(defun gen-fault-request ()
  (gen-fault-site (mapcar #'first *fault-requests*)))

(defproperty robust.null.refused-request-restores-frame ((request (gen-fault-request)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (classify request)
  (fault-run '(:robust-null) request (rest (assoc request *fault-requests*))))

(defvar *fault-grab-is-refused* nil)

(defmethod climi::port-grab-pointer ((port robust-port-mixin) pointer sheet
                                     &key multiple-window)
  (declare (ignore pointer sheet multiple-window))
  (and (not *fault-grab-is-refused*) (call-next-method)))

(defproperty robust.null.missing-grab-is-told-outside
    ((reason (gen-member :nested :refused)) (multiple-window (gen-boolean)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (robust-run
   '(:robust-null) :document '()
   :finish
   (lambda (session)
     (let* ((pane (find-pane-named (robust-frame session) 'document))
            (port (robust-port session))
            (climi::*outer-error-output* (make-string-output-stream))
            (*error-output* pane)
            (calls 0))
       (flet ((text ()
                (with-output-to-string (stream)
                  (copy-textual-output-history pane stream)))
              (grab ()
                (climb:with-pointer-grabbed (pane :multiple-window multiple-window)
                  (incf calls))))
         (let ((text (text)))
           (ecase reason
             (:nested (climb:with-pointer-grabbed (pane)
                        (grab)
                        (holds (eq (climi::port-grabbed-sheet port) pane))))
             (:refused (let ((*fault-grab-is-refused* t)) (grab))))
           (holds (= calls 1))
           (holds (null (climi::port-grabbed-sheet port)))
           (holds (equal (text) text)))
         (holds (eq (plusp (length (get-output-stream-string climi::*outer-error-output*)))
                    (eq reason :refused))))))))

;;; Restarts

(defproperty robust.null.display-offers-abort
    ((site (gen-fault-site *fault-display-sites*)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-signal-at '(:robust-null) site :plain :restarts '(abort)))

(defun gen-fault-frame-site ()
  (gen-fault-site (remove :own-dialog (mapcar #'first (append *fault-sites*
                                                              *fault-frame-sites*)))))

(defproperty robust.null.top-level-restart-restores-frame ((site (gen-fault-frame-site)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-signal-at '(:robust-null) site :plain :restarts '(climi::return-to-top-level)))

(defproperty robust.null.exit-restart-ends-frame ((site (gen-fault-frame-site)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-signal-at '(:robust-null) site :plain
                   :restarts '(climi::exit-frame) :outcome :exited))

(defproperty robust.null.debugger-offers-exit ((site (gen-member :command :display)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (let ((outside (compute-restarts))
        (reports '()))
    (flet ((note (site)
             (declare (ignore site))
             (dolist (restart (compute-restarts))
               (unless (member restart outside)
                 (push (princ-to-string restart) reports)))))
      (fault-signal-at '(:robust-null) site :plain :debugged 0 :action #'note))
    (holds (find-if (lambda (report) (alexandria:starts-with-subseq "Exit " report))
                    reports)
           "the restarts are ~S" reports)))

(defproperty robust.null.translator-error-reaches-debugger
    ((site (gen-member :translator :drag-body)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-signal-at '(:robust-null) site :plain))

;;; The same input without a fault

(defparameter *fault-finished-sites*
  '(:display :present :outline :command :accept :highlight :tester :documentation
    :translator :activate :value-changed :repaint :event :drag-feedback :drag-tester
    :drag-body :compose :parser :parsed))

(defproperty robust.null.finished-input-leaves-nothing
    ((site (gen-fault-site *fault-finished-sites*)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-signal-at '(:robust-null) site :plain :action (constantly nil) :debugged 0))

;;; Closing a menu by key

(defparameter *fault-menus*
  '((:choose (:command com-fault-wait :menu))
    (:presentation (:row 2) (:press :right) (:release :right))
    (:menu-bar (:pane submenu) (:press :left) (:release :left)))
  "For each kind of menu the input that opens it.")

(defparameter *fault-closing-keys*
  '((:escape (:key :escape))
    (:escape-without-character (:key-without-character :escape))
    (:abort (:key :control-c))))

(defun fault-mapped-windows (session)
  (remove-if-not #'sheets-window-mapped (sheets-port-live-windows (robust-port session))))

(defun fault-check-cursors (session)
  "Only sheets that still have a window have a pointer cursor."
  (loop for sheet being the hash-keys of (climi::port-cursors (robust-port session))
        do (holds (sheet-direct-mirror sheet) "~A keeps its pointer cursor" sheet)))

(defproperty robust.null.closed-menu-leaves-nothing
    ((menu (gen-member :choose :presentation :menu-bar))
     (key (gen-member :escape :escape-without-character :abort)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (when (and (eq menu :menu-bar) (eq key :abort))
    (discard))
  (classify menu)
  (let ((before nil))
    (flet ((note (session)
             (setf before (fault-mapped-windows session)))
           (enter-menu (session)
             (let ((opened (set-difference (fault-mapped-windows session) before)))
               (holds opened "the menu does not open")
               (multiple-value-bind (x y) (sheets-window-origin (first opened))
                 (sheets-server-move-pointer (robust-port session)
                                             (floor (+ x 4)) (floor (+ y 4))))))
           (check-closed (session)
             (holds (null (set-exclusive-or before (fault-mapped-windows session)))
                    "the menu does not close")
             (holds (null (climi::port-grabbed-sheet (robust-port session))))
             (fault-check-cursors session)))
      (fault-run '(:robust-null) nil
                 `((:call ,#'note) ,@(rest (assoc menu *fault-menus*))
                   (:call ,#'enter-menu)
                   ,@(rest (assoc key *fault-closing-keys*))
                   (:call ,#'check-closed))
                 :debugged 0))))

(defun fault-observed-state (session)
  "What a press on a pane of the frame can change."
  (let ((port (robust-port session)))
    (list :toggle (gadget-value (fault-pane session 'toggle))
          :option (gadget-value (fault-pane session 'option))
          :canvas *fault-canvas-events*
          :changes (fault-changes (robust-frame session))
          :focus (port-keyboard-input-focus port)
          :windows (fault-mapped-windows session)
          :grab (climi::port-grabbed-sheet port)
          :pressed (climi::port-pressed-sheet port))))

(defproperty robust.null.press-beside-menu-only-closes-it
    ((menu (gen-member :choose :presentation))
     (pane (gen-member 'toggle 'option 'canvas 'outline 'interactor 'menu-bar))
     (button (gen-member :left :middle :right))
     (active (gen-boolean)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (classify pane)
  (let ((before nil) (*fault-canvas-events* 0))
    (flet ((note (session)
             (setf before (fault-observed-state session)))
           (check-open (session)
             (holds (set-difference (fault-mapped-windows session) (getf before :windows))
                    "the menu does not open")
             (when (eq menu :presentation)
               (setf (getf before :focus) (fault-pane session 'document))))
           (deactivate (session)
             (unless active
               (dolist (name '(toggle option))
                 (deactivate-gadget (fault-pane session name)))))
           (check-same (session)
             (holds (null (fault-state-changes before (fault-observed-state session)))
                    "the press changed ~S"
                    (fault-state-changes before (fault-observed-state session))))
           (check-toggled (session)
             (holds (eq active (not (eq (getf before :toggle)
                                        (gadget-value (fault-pane session 'toggle)))))
                    "the next click on the toggle button is not like any other")))
      (fault-run '(:robust-null) nil
                 `((:call ,#'deactivate)
                   (:call ,#'note)
                   ,@(rest (assoc menu *fault-menus*))
                   (:call ,#'check-open)
                   (:pane ,pane) (:press ,button) (:release ,button)
                   (:call ,#'check-same)
                   (:pane toggle) (:press :left) (:release :left)
                   (:call ,#'check-toggled))
                 :debugged 0))))

(defun fault-move-to-menu-item (session item)
  (dolist (manager (climi::frame-managers (robust-port session)))
    (dolist (frame (frame-manager-frames manager))
      (when (typep frame 'climi::menu-frame)
        (climi::map-over-sheets
         (lambda (sheet)
           (when (typep sheet 'climi::menu-pane)
             (let ((record (fault-find-presentation
                            sheet (lambda (record) (eql (presentation-object record) item)))))
               (holds record "the menu does not show ~S" item)
               (multiple-value-call #'fault-move-to session sheet (fault-center record))
               (return-from fault-move-to-menu-item))))
         (frame-top-level-sheet frame)))))
  (holds nil "there is no menu"))

(defproperty robust.null.menu-returns-the-chosen-item
    ((item (gen-integer-in 1 3)) (again (gen-integer-in 1 3)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (let ((*fault-chosen* nil))
    (flet ((choose (item)
             `((:command com-fault-wait :menu)
               (:call ,(lambda (session) (fault-move-to-menu-item session item)))
               (:press :left) (:release :left)
               (:call ,(lambda (session)
                         (declare (ignore session))
                         (holds (eql item *fault-chosen*)
                                "~S was chosen instead of ~S" *fault-chosen* item))))))
      (fault-run '(:robust-null) nil (append (choose item) (choose again))
                 :debugged 0))))

(defun fault-check-pressed (pane)
  "A check that the port waits for the release of a press in the pane named PANE, or in none."
  (list :call (lambda (session)
                (holds (eq (climi::port-pressed-sheet (robust-port session))
                           (and pane (find-pane-named (robust-frame session) pane)))))))

(defproperty robust.null.release-ends-press
    ((gesture (gen-member :drag :aborted-drag :option)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-run '(:robust-null) nil
             (ecase gesture
               (:drag '((:row 1) (:press :middle) (:row 2) (:release :middle)))
               (:aborted-drag `((:row 1) (:press :middle) (:row 2)
                                (:do ,(fault-leave :abort))
                                ,(fault-check-pressed 'document)
                                (:release :middle)
                                ,(fault-check-pressed nil)))
               (:option '((:pane option) (:press :left) (:release :left)
                          (:pane document) (:press :left) (:release :left))))
             :debugged 0))

;;; An error that does not end the tracking

(defun fault-grab-after (action &rest arguments)
  "The sheet that holds the grab after ACTION at a motion event."
  (let ((grabbed nil))
    (apply #'fault-run '(:robust-null) :track
           '((:command com-fault-wait :track) (:pane document)
             (:press :left) (:release :left))
           :action (lambda (site)
                     (funcall action site)
                     (setf grabbed (climi::port-grabbed-sheet (port *application-frame*))))
           arguments)
    grabbed))

(defproperty robust.null.handled-error-keeps-grab ()
    (:suite :mcclim.properties.robust :cost :stateful)
  (holds (fault-grab-after (lambda (site) (ignore-errors (fault-signal site)))
                           :debugged 0)))

(defproperty robust.null.continued-error-keeps-grab ()
    (:suite :mcclim.properties.robust :cost :stateful)
  (holds (fault-grab-after (lambda (site) (cerror "Continue" 'fault-injected :site site))
                           :restarts '(continue))))

;;; Pixels

(defun fault-check-fresh-display (session)
  "The panes show what displaying them from scratch shows."
  (robust-check-pixels session)
  (let ((window (robust-frame-window session)) (frame (robust-frame session)))
    (dolist (name '(document outline))
      (robust-check-differences
       window
       (robust-differences window
                           (lambda ()
                             (redisplay-frame-pane frame (find-pane-named frame name)
                                                   :force-p t)
                             (climi::force-frame-output frame)))))))

(defun fault-repaint-at (site nesting restart &key (finish #'fault-check-fresh-display))
  (fault-signal-at '(:robust-raster) site nesting
                   :restarts (list restart 'abort)
                   :check #'robust-check-pixels :finish finish))

(defproperty robust.raster.abort-repaints-frame
    ((site (gen-fault-site)) (nesting (gen-fault-nesting)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (when (member site '(:repaint :repainted))
    (discard))
  (fault-repaint-at site nesting 'climi::skip-redisplay))

(defproperty robust.raster.redisplay-restarts-repaint-frame
    ((site (gen-member :display :present)) (nesting (gen-fault-nesting))
     (restart (gen-member :clear-pane :clear-pane-try-again :skip-redisplay)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (fault-repaint-at site nesting (find-symbol (string restart) '#:climi)))

(defproperty robust.raster.failed-incremental-display-is-completed ()
    (:suite :mcclim.properties.robust :cost :heavy)
  (fault-repaint-at :outline :plain 'climi::skip-redisplay))

(defproperty robust.raster.cleared-pane-is-redisplayed
    ((pane (gen-member 'document 'outline)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (fault-run '(:robust-raster) nil
             `((:do ,(lambda ()
                       (window-clear (find-pane-named *application-frame* pane)))))
             :debugged 0
             :check #'robust-check-pixels :finish #'fault-check-fresh-display))

(defun fault-output-at-once (nesting)
  "What a command draws is on the screen without a repaint."
  (fault-signal-at '(:robust-raster) :command nesting
                   :action (constantly nil) :debugged 0 :check #'robust-check-pixels))

(defproperty robust.raster.command-output-is-drawn-at-once ((nesting (gen-fault-nesting)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (fault-output-at-once nesting))

(defproperty robust.raster.graph-is-drawn-at-once ()
    (:suite :mcclim.properties.robust :cost :heavy)
  (fault-output-at-once :graph))

(defproperty robust.raster.translated-text-is-drawn-at-once ()
    (:suite :mcclim.properties.robust :cost :heavy)
  (fault-output-at-once :transformation))

(defproperty robust.raster.failed-repaint-is-repeated ()
    (:suite :mcclim.properties.robust :cost :heavy)
  (fault-repaint-at :repaint :plain 'abort))

(defproperty robust.null.broken-repaint-is-given-up ()
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-run '(:robust-null) :repaint
             `((:expose) (:do ,(lambda () (setf *fault-site* nil))))
             :action (lambda (site)
                       (setf *fault-site* site)
                       (fault-signal site))
             :debugged 2))

;;; Handlers that remove the sheet of their event

(defun fault-remove-sheet (victim)
  (lambda (site)
    (let* ((canvas (find-pane-named *application-frame* 'canvas))
           (sheet (ecase victim (:sheet canvas) (:parent (sheet-parent canvas)))))
      (sheet-disown-child (sheet-parent sheet) sheet)
      (when (eq site :track)
        (throw 'fault-exit nil)))))

(defproperty robust.null.handler-may-remove-sheet
    ((site (gen-member :event :track)) (victim (gen-member :sheet :parent)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-signal-at '(:robust-null) site :plain
                   :action (fault-remove-sheet victim) :debugged 0))

(defproperty robust.null.repaint-may-remove-sheet
    ((victim (gen-member :sheet :parent)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-signal-at '(:robust-null) :repainted :plain
                   :action (fault-remove-sheet victim) :debugged 0))

;;; A lost connection

(defun fault-lose (request &optional abort)
  "Lose the connection at REQUEST. Each time the debugger is entered, the user leaves
the program, or takes the innermost abort restart if ABORT is true. Return the types of
the conditions that were reported."
  (let ((*fault-connection-lost-p* nil)
        (*fault-site* nil)
        (reported '()))
    (robust-call-with-port
     '(:robust-null)
     (lambda (port)
       (let* ((*fault-action* #'fault-lose-connection)
              (manager (find-frame-manager :port port))
              (frame (make-application-frame 'robust-fault :frame-manager manager))
              (session (make-robust-session :port port :frame frame))
              (outside (compute-restarts)))
         (setf (sheets-port-script port)
               (cons (fault-paced (lambda () (setf *fault-site* request)))
                     (loop for operation in (append (rest (assoc request *fault-requests*))
                                                    '((:expose)))
                           collect (let ((operation operation))
                                     (fault-paced
                                      (lambda () (fault-perform session operation)))))))
         (holds (eq (catch 'fault-leave
                      (let ((sb-ext:*invoke-debugger-hook*
                              (lambda (condition hook)
                                (declare (ignore hook))
                                (push (type-of condition) reported)
                                (holds (<= (length reported) 20)
                                       "the program cannot be left")
                                (let ((restart (find 'abort
                                                     (remove-if (lambda (restart)
                                                                  (member restart outside))
                                                                (compute-restarts condition))
                                                     :key #'restart-name)))
                                  (if (and abort restart)
                                      (invoke-restart restart)
                                      (throw 'fault-leave :left))))))
                        (handler-bind (((or fault-connection-lost climi::port-is-terminated
                                            climi::frame-port-terminated)
                                         #'invoke-debugger))
                          (catch 'sheets-script-exhausted
                            (run-frame-top-level frame)
                            (throw 'fault-leave :ended))
                          :exhausted)))
                    (if abort :ended :left)))
         (setf *fault-site* nil)
         (destroy-port port)
         (holds (null climi::*all-ports*)))))
    reported))

(defproperty robust.null.lost-connection-can-be-left ((request (gen-fault-request)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (classify request)
  (fault-lose request)
  (fault-signal-at '(:robust-null) :command :plain))

(defproperty robust.null.lost-connection-is-reported-once ((request (gen-fault-request)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (holds (= (length (fault-lose request)) 1)))

(defproperty robust.null.lost-connection-ends-frame ((request (gen-fault-request)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (let ((reported (fault-lose request t)))
    (holds (= (count 'climi::frame-port-terminated reported) 1))
    (holds (not (member 'climi::port-is-terminated reported)))))

(defproperty robust.null.destroyed-port-is-forgotten ()
    (:suite :mcclim.properties.robust)
  (robust-call-with-port '(:robust-null)
                         (lambda (port)
                           (holds (equal climi::*all-ports* (list port)))
                           (destroy-port port)
                           (holds (null climi::*all-ports*)))))

;;; Dialogs in their own window

(defproperty robust.null.ending-caller-ends-dialog ((exit (gen-member :delete :exit)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-end-in :own-window exit))

;;; The frame has to end in its own process, not in the one that asks for it.

(defun fault-end-from-outside (frame exit)
  (call-in-own-process (lambda ()
                         (ecase exit
                           (:exit (frame-exit frame))
                           (:destroy (destroy-frame frame))))))

(defproperty robust.null.exit-reaches-other-process ((context (gen-fault-context)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (classify context)
  (fault-end-in context :exit-from-outside))

(defproperty robust.null.refused-window-leaves-no-dialog
    ((request (gen-member :enable :realize)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-run '(:robust-null) request '((:command com-fault-wait :own-window))))

(defproperty robust.null.first-display-may-fail ((site (gen-fault-site *fault-display-sites*)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-run '(:robust-null) nil '((:expose))
             :first-site site :restarts '(climi::skip-redisplay)))

(defproperty robust.null.destroyed-frame-ends ((context (gen-fault-context)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (classify context)
  (fault-end-in context :destroy))

(defproperty robust.null.frame-destroyed-from-outside-ends ((context (gen-fault-context)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (classify context)
  (fault-end-in context :destroy-from-outside))

(defproperty robust.null.disowned-frame-ends
    ((context (gen-member :dialog :own-window :menu :track :track-windows
                          :track-presentations :dragging)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (classify context)
  (fault-end-in context :disown))

(defproperty robust.null.closed-window-stream-ends-its-loop ()
    (:suite :mcclim.properties.robust :cost :stateful)
  (let ((climi::*all-ports* '())
        (climi::*default-frame-manager* nil))
    (let* ((port (find-port :server-path '(:null)))
           (before (clim-sys:all-processes))
           (clim-sys:*multiprocessing-p* t)
           (window (open-window-stream :port port))
           (loops (set-difference (clim-sys:all-processes) before)))
      (holds (= (length loops) 1))
      (close window)
      (holds (not (eq (sb-thread:join-thread (first loops) :timeout 5 :default :timeout)
                      :timeout))
             "the event loop of the window waits")
      (destroy-port port))))

(defproperty robust.null.frame-may-destroy-itself
    ((site (gen-member :command :event :activate :value-changed)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (fault-signal-at '(:robust-null) site :plain
                   :action (lambda (site)
                             (declare (ignore site))
                             (destroy-frame *application-frame*))
                   :debugged 0 :outcome :exited))

;;; The port reports to a frame that it has died. The frame ends, whatever restart is
;;; taken and whatever the frame waits for.

(defproperty robust.null.terminated-frame-ends
    ((context (gen-fault-context))
     (restart (gen-member :abort :return-to-top-level :exit-frame)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (classify context)
  (fault-run '(:robust-null) nil
             `(,@(fault-enter context)
               (:do ,(lambda ()
                       (fault-map-frames
                        (lambda (frame) (climi::frame-terminated frame "no reason"))))))
             :restarts (list (if (eq restart :abort)
                                 'abort
                                 (find-symbol (string restart) '#:climi)))
             :outcome :exited))

;;; Frames that run in several processes share the frame manager.

(defun frames-come-and-go-at-once ()
  (let ((manager (make-instance 'climi::headless-frame-manager))
        (frames (loop repeat 4 collect (make-instance 'climi::standard-application-frame)))
        (start (sb-thread:make-semaphore)))
    (let ((threads
            (loop for frame in frames
                  collect (let ((frame frame))
                            (start-own-process
                             (lambda ()
                               (sb-thread:wait-on-semaphore start)
                               (flet ((count-frame ()
                                        (count frame (frame-manager-frames manager))))
                                 (loop repeat 2000
                                       do (adopt-frame manager frame)
                                       count (/= (count-frame) 1)
                                       do (disown-frame manager frame)
                                       count (/= (count-frame) 0)))))))))
      (sb-thread:signal-semaphore start (length threads))
      (holds (every #'zerop (mapcar #'join-own-process threads))
             "a frame is missing after it was adopted, or listed after it was disowned"))
    (holds (null (frame-manager-frames manager)))))

(defparameter *race-seconds* 20
  "The time after which a law about a race begins no further round.")

(defproperty robust.null.frames-come-and-go-at-once ((rounds (gen-integer-in 1 2)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (loop with end = (+ (get-internal-real-time)
                      (* *race-seconds* internal-time-units-per-second))
        repeat rounds
        do (frames-come-and-go-at-once)
        while (< (get-internal-real-time) end)))

;;; A second fault while the first is handled

(defun fault-twice (second)
  "What a place does that fails a second time at SECOND."
  (ecase second
    (:handler (lambda (site)
                (handler-bind ((fault-injected (lambda (condition)
                                                 (declare (ignore condition))
                                                 (fault-signal :handler))))
                  (fault-signal site))))
    (:cleanup (lambda (site)
                (unwind-protect (fault-signal site)
                  (fault-signal :cleanup))))
    ((:display :parser) (lambda (site)
                          (setf *fault-site* second
                                *fault-action* #'fault-signal)
                          (fault-signal site)))))

(defproperty robust.null.second-fault-restores-frame
    ((site (gen-fault-site)) (second (gen-member :handler :cleanup :display :parser)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (classify second)
  (when (and (member second '(:display :parser))
             (or (eq site second)
                 (member site '(:display :present :outline :repaint :repainted))))
    (discard))
  (fault-signal-at '(:robust-null) site :plain
                   :action (fault-twice second)
                   :debugged (if (eq second :handler) 1 2)))

(defproperty robust.null.second-fault-keeps-grab ()
    (:suite :mcclim.properties.robust :cost :stateful)
  (holds (fault-grab-after (lambda (site)
                             (restart-case
                                 (handler-bind ((fault-injected
                                                  (lambda (condition)
                                                    (declare (ignore condition))
                                                    (cerror "Continue" 'fault-injected
                                                            :site :handler))))
                                   (cerror "Continue" 'fault-injected :site site))
                               (use-value () nil)))
                           :restarts '(continue) :debugged 2)))

;;; What a command did before it failed

(define-robust-fault-command (com-fault-change-and-fail :name "Change And Fail") ()
  (incf (fault-changes *application-frame*))
  (fault-point :changed))

(defproperty robust.raster.failed-command-is-displayed ()
    (:suite :mcclim.properties.robust :cost :heavy)
  (fault-run '(:robust-raster) :changed
             `((:command com-fault-change-and-fail)
               (:call ,#'fault-check-fresh-display))))

;;; Space requirements

(defun fault-pane-extents (frame)
  (let ((extents '()))
    (climi::map-over-sheets
     (lambda (sheet)
       (push (multiple-value-list (bounding-rectangle* sheet)) extents)
       (push (type-of sheet) extents))
     (frame-top-level-sheet frame))
    extents))

(define-robust-fault-command (com-fault-shrink-contents :name "Shrink Contents") ()
  (changing-space-requirements ()
    (change-space-requirements (find-pane-named *application-frame* 'canvas))
    (layout-frame *application-frame* 300 380)))

(defproperty robust.null.layout-after-a-failed-one-is-complete ()
    (:suite :mcclim.properties.robust :cost :stateful)
  (let ((extents '()))
    (dolist (action (list #'fault-signal (constantly nil)))
      (fault-run '(:robust-null) :compose
                 `((:command com-fault-shrink-contents)
                   (:command com-fault-shrink-contents)
                   (:call ,(lambda (session)
                             (push (fault-pane-extents (robust-frame session)) extents)))
                   (:do ,(lambda () (layout-frame *application-frame* 360 420))))
                 :action action :debugged (if (eq action #'fault-signal) 1 0)))
    (holds (apply #'equal extents))))

(defproperty robust.null.frame-without-space-is-not-adopted ()
    (:suite :mcclim.properties.robust :cost :stateful)
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (let ((manager (find-frame-manager :port port))
           (*fault-site* :compose)
           (*fault-action* #'fault-signal))
       (flet ((make-frame ()
                (make-application-frame 'robust-fault :frame-manager manager)))
         (holds (eq (handler-case (make-frame)
                      (fault-injected () :refused))
                    :refused))
         (holds (null (frame-manager-frames manager)))
         (holds (null (sheets-port-live-windows port)))
         (let ((frame (make-frame)))
           (holds (equal (frame-manager-frames manager) (list frame)))
           (destroy-frame frame)))))))

;;; A window that is hidden while the program fails

(defmethod climb:shrink-mirror ((port robust-port-mixin) (sheet mirrored-sheet-mixin))
  (fault-port-request :shrink)
  (robust-server-map port (sheet-direct-mirror sheet) nil))

(defun fault-hide (way)
  (lambda ()
    (ecase way
      (:shrink (shrink-frame *application-frame*))
      (:disable (disable-frame *application-frame*)))))

(defun fault-show ()
  (enable-frame *application-frame*))

(defparameter *fault-hidden-sites*
  '(:display :present :outline :command :compose :parser))

(defproperty robust.raster.fault-in-hidden-window-is-repaired
    ((way (gen-member :shrink :disable)) (site (gen-fault-site *fault-hidden-sites*)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (classify way)
  (fault-run '(:robust-raster) site
             `((:do ,(fault-hide way))
               (:call ,(lambda (session)
                         (holds (not (sheets-window-mapped (robust-frame-window session))))))
               ,@(rest (assoc site *fault-sites*))
               (:do ,#'fault-show))
             :restarts '(climi::skip-redisplay abort)
             :check #'robust-check-pixels :finish #'fault-check-fresh-display))

(defproperty robust.null.refused-change-of-state-can-be-repeated
    ((request (gen-member :enable :disable :shrink)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (classify request)
  (flet ((shown (expected)
           `(:call ,(lambda (session)
                      (holds (eq (and (sheets-window-mapped (robust-frame-window session)) t)
                                 expected)
                             "the window is ~:[shown~;hidden~]" expected)))))
    (let ((hide `(:do ,(fault-hide (if (eq request :shrink) :shrink :disable))))
          (show `(:do ,#'fault-show)))
      (fault-run '(:robust-null) request
                 (if (eq request :enable)
                     `(,hide ,(shown nil) ,show ,(shown nil) ,show ,(shown t))
                     `(,hide ,(shown t) ,hide ,(shown nil) ,show ,(shown t)))))))
