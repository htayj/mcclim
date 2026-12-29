;;; Dialogs inside a pane

(in-package #:clim-properties)

(define-application-frame inline-dialog-frame () ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (out :application :width 300 :height 240 :scroll-bars nil))
  (:layouts (default out)))

(defun call-with-inline-dialog-pane (function)
  "Call FUNCTION with the pane and the window of a new frame."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((frame (make-application-frame 'inline-dialog-frame
                                           :frame-manager (find-frame-manager :port port)))
            (*application-frame* frame))
       (unwind-protect
            (progn
              (enable-frame frame)
              (funcall function (find-pane-named frame 'out)
                       (sheet-mirror (frame-top-level-sheet frame))))
         (layout-disown frame))))))

(defun queue-in-pane (pane function)
  (queue-event pane (make-instance 'climi::lambda-event :sheet pane :thunk function)))

(defmacro ending-dialog (&body body)
  "The list of the values of BODY, or how it was left."
  `(handler-case (sb-ext:with-timeout 20
                   (restart-case (multiple-value-list (progn ,@body))
                     (abort () :aborted)))
     (sb-ext:timeout () :timeout)
     (client-failure () :error)))

(defun history-shape (record)
  (cons (type-of record)
        (if (typep record 'climi::compound-output-record)
            (let ((children '()))
              (map-over-output-records (lambda (child) (push (history-shape child) children))
                                       record)
              (reverse children))
            (mapcar #'round (multiple-value-list (bounding-rectangle* record))))))

;;; A dialog leaves nothing behind

(defun run-inline-dialog (pane view end)
  "Run a dialog in PANE that ends in the way END."
  (let ((passes 0))
    (case end
      (:exit (queue-in-pane pane #'climi::av-macro-submit))
      (:cancel (queue-in-pane pane #'climi::av-macro-cancel)))
    (ending-dialog
      (accepting-values (pane :view view :label (when (eq end :cancel) "Label"))
        (incf passes)
        (write-string "Heading" pane)
        (terpri pane)
        (accept 'integer :stream pane :prompt "Number" :default 1)
        (write-string "tail" pane)
        (when (or (eq end :error-at-once)
                  (and (eq end :error-later) (= passes 2)))
          (error 'client-failure))))))

(defproperty robust.raster.dialog-leaves-the-pane-as-it-was
    ((before (gen-member "" "a line~%" "part" "a line~%and part"))
     (below (gen-boolean)) (gadgets (gen-boolean))
     (ends (list (gen-member :exit :cancel :error-at-once :error-later)
                 :min-length 1 :max-length 2)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "The pane looks and goes on as if there had been no dialog."
  (flet ((look (ends)
           (call-with-inline-dialog-pane
            (lambda (pane window)
              (when below
                (draw-rectangle* pane 10 40 90 60 :ink +blue+)
                (draw-rectangle* pane 10 180 90 200 :ink +red+))
              (format pane before)
              (finish-output pane)
              (climi::stream-close-text-output-record pane)
              (let ((shape (history-shape (stream-output-history pane)))
                    (position (multiple-value-list (stream-cursor-position pane))))
                (dolist (end ends)
                  (holds (eq (run-inline-dialog-outcome end)
                             (let ((outcome (run-inline-dialog
                                             pane (if gadgets
                                                      +gadget-dialog-view+
                                                      +textual-dialog-view+)
                                             end)))
                               (if (listp outcome) :returned outcome))))
                  (holds (equal shape (history-shape (stream-output-history pane))))
                  (holds (equalp position
                                 (multiple-value-list (stream-cursor-position pane))))))
              (write-string "after" pane)
              (terpri pane)
              (finish-output pane)
              (robust-check-differences window (robust-repaint-differences window))
              (list (multiple-value-list (stream-cursor-position pane))
                    (history-shape (stream-output-history pane))
                    (robust-window-pixels window))))))
    (holds (equalp (look '()) (look ends)))))

(defun run-inline-dialog-outcome (end)
  (ecase end
    (:exit :returned)
    (:cancel :aborted)
    ((:error-at-once :error-later) :error)))

;;; What opens a frame of its own leaves no frame behind

(defclass answering-frame-manager (standard-frame-manager)
  ((answer :initform nil :accessor dialog-answer)))

(defmethod note-frame-enabled :after ((manager answering-frame-manager) frame)
  (let ((answer (shiftf (dialog-answer manager) nil)))
    (when answer
      (queue-in-pane (frame-top-level-sheet frame) (lambda () (funcall answer frame))))))

(defun answer-dialog (frame end)
  (cond ((eq end :error) (error 'client-failure))
        ((not (typep frame 'climi::accept-values)) (frame-exit frame))
        ((eq end :exit) (climi::av-macro-submit))
        (t (climi::av-macro-cancel))))

(defun end-body (end)
  (ecase end
    (:exit)
    (:cancel (abort))
    (:error (error 'client-failure))))

(defun run-owned-menu (pane end)
  (let ((asked nil))
    (menu-choose '(1 2) :associated-window pane
                        :printer (lambda (item stream)
                                   (unless asked
                                     (setf asked t)
                                     (queue-in-pane stream
                                                    (lambda ()
                                                      (end-body end)
                                                      (funcall climi::*press-beside-menu*))))
                                   (princ item stream)))))

(defun run-owned-window-stream (port end)
  (let ((stream (open-window-stream :port port :width 100 :height 100)))
    (unwind-protect (progn (write-string "text" stream)
                           (end-body end))
      (close stream))))

(defparameter *frame-owners* '(:notify :file :window :window-of-manager :pane :pane-of-manager
                               :menu :menu-stream :window-stream))

(defun run-owned-dialog (kind frame end)
  "Run a dialog of KIND for FRAME that ends in the way END."
  (let ((manager (frame-manager frame)) (pane (find-pane-named frame 'out)))
    (flet ((ask (&rest options)
             (apply #'climi::invoke-accepting-values pane
                    (lambda (stream) (accept 'integer :stream stream :default 1))
                    options)))
      (case kind
        ((:pane :pane-of-manager)
         (queue-in-pane pane (lambda () (answer-dialog climi::*accepting-values-stream* end))))
        ((:notify :file :window :window-of-manager)
         (setf (dialog-answer manager) (lambda (dialog) (answer-dialog dialog end)))))
      (ending-dialog
        (ecase kind
          (:notify (notify-user frame "message"))
          (:file (climi::frame-manager-select-file manager :frame frame :default #p"a.text"))
          (:window (ask :own-window t))
          (:window-of-manager (ask :own-window t :frame-manager manager))
          (:pane (ask))
          (:pane-of-manager (ask :frame-manager manager))
          (:menu (run-owned-menu pane end))
          (:menu-stream (with-menu (menu pane)
                          (write-string "text" menu)
                          (end-body end)))
          (:window-stream (run-owned-window-stream (port frame) end)))))))

(defproperty robust.dialogs-leave-no-frame
    ((kind (apply #'gen-member *frame-owners*))
     (end (gen-member :exit :cancel :error)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "The frame manager and the screen have the same frames and windows as before."
  (classify kind)
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (make-instance 'answering-frame-manager :port port))
            (climi::*default-frame-manager* manager)
            (frame (make-application-frame 'inline-dialog-frame :frame-manager manager))
            (*application-frame* frame))
       (unwind-protect
            (progn
              (enable-frame frame)
              (let* ((graft (graft (frame-top-level-sheet frame)))
                     (windows (copy-list (sheet-children graft)))
                     (outcome (run-owned-dialog kind frame end)))
                (holds (eq (ecase end
                             (:exit :returned)
                             (:cancel (if (eq kind :notify) :returned :aborted))
                             (:error :error))
                           (if (listp outcome) :returned outcome))
                       "the dialog ended with ~S" outcome)
                (holds (equal (list frame) (frame-manager-frames manager)))
                (holds (equal windows (sheet-children graft)))
                (holds (eq :enabled (frame-state frame)))))
         (layout-disown frame))))))

;;; Actions that come while a field is edited are done in their order

(define-generator gen-dialog-action () (constantly t)
  (frequency
   (2 (tuple :change (gen-member 'a 'b) (gen-integer-in 3 9)))
   (3 (tuple (gen-member :delete :select :invoke) (gen-member 'a 'b)))))

(defun without-opening-changed-fields (actions)
  "ACTIONS, but no field is opened after a change: its text is still that of the old value."
  (loop with changed = '()
        for action in actions
        for (kind field) = action
        do (case kind
             (:change (pushnew field changed))
             (:delete (setf changed (remove field changed))))
        unless (and (eq kind :invoke) (member field changed))
          collect action))

(defun expected-dialog-values (actions)
  (let ((values (list 'a 1 'b 2)))
    (loop for (kind field value) in actions
          do (case kind
               (:change (setf (getf values field) value))
               (:delete (setf (getf values field) (if (eq field 'a) 1 2)))))
    (list (getf values 'a) (getf values 'b))))

(defun run-dialog-actions (pane view actions end)
  (let ((dialog nil))
    (flet ((query (field)
             (climi::find-av-query field dialog)))
      (loop for (kind field value) in actions
            do (let ((kind kind) (field field) (value value))
                 (queue-in-pane pane
                                (lambda ()
                                  (ecase kind
                                    (:change (climi::av-change-query (query field) value))
                                    (:delete (climi::av-delete-query (query field)))
                                    (:select (climi::av-select-query (query field)))
                                    (:invoke (climi::av-invoke-query (query field))))))))
      (queue-in-pane pane
                     (lambda ()
                       (climi::av-execute-action dialog
                                                 (ecase end
                                                   (:exit #'climi::av-macro-submit)
                                                   (:cancel #'climi::av-macro-cancel))
                                                 t)))
      (ending-dialog
        (accepting-values (pane :view view)
          (setf dialog pane)
          (values (nth-value 0 (accept 'integer :stream pane :prompt "A" :default 1
                                                :query-identifier 'a))
                  (nth-value 0 (accept 'integer :stream pane :prompt "B" :default 2
                                                :query-identifier 'b))))))))

(defproperty robust.raster.dialog-actions-come-in-order
    ((actions (map #'without-opening-changed-fields
                   (list (gen-dialog-action) :max-length 5)))
     (end (gen-member :exit :cancel)) (gadgets (gen-boolean)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "Every change before Exit arrives, and nothing of a dialog reaches the next one."
  (call-with-inline-dialog-pane
   (lambda (pane window)
     (declare (ignore window))
     (let ((view (if gadgets +gadget-dialog-view+ +textual-dialog-view+)))
       (holds (equal (if (eq end :exit) (expected-dialog-values actions) :aborted)
                     (run-dialog-actions pane view actions end)))
       (holds (equal '(1 2) (run-dialog-actions pane view '() :exit)))))))

(define-regression robust.raster.dialog-leaves-the-pane-as-it-was.exit
  robust.raster.dialog-leaves-the-pane-as-it-was "" nil nil (:exit))

(define-regression robust.raster.dialog-leaves-the-pane-as-it-was.part-of-a-line
  robust.raster.dialog-leaves-the-pane-as-it-was "a line~%and part" t nil (:exit :cancel))

(define-regression robust.raster.dialog-leaves-the-pane-as-it-was.error-at-once
  robust.raster.dialog-leaves-the-pane-as-it-was "part" t nil (:error-at-once))

(define-regression robust.raster.dialog-actions-come-in-order.change
  robust.raster.dialog-actions-come-in-order ((:invoke a) (:change b 9)) :exit nil)

(define-regression robust.raster.dialog-actions-come-in-order.waiting-field-changes
  robust.raster.dialog-actions-come-in-order ((:invoke a) (:invoke b) (:change b 9)) :exit nil)

(define-regression robust.raster.dialog-actions-come-in-order.same-field
  robust.raster.dialog-actions-come-in-order
  ((:invoke a) (:change a 5) (:change b 6) (:invoke a)) :exit nil)

(define-planted-defect robust.last-dialog-action-replaces-the-others
    (:suite :mcclim.properties.robust :function climi::do-queued-av-actions)
  (lambda ()
    (setf climi::*av-queued-actions* (last climi::*av-queued-actions*))
    (call-original)))

(define-planted-defect robust.failed-first-pass-leaves-the-cursor
    (:suite :mcclim.properties.robust :function climi::erase-inline-dialog)
  (lambda (dialog stream position sheets focus)
    (when (climi::av-record dialog)
      (call-original dialog stream position sheets focus))))

(define-planted-defect robust.end-of-a-dialog-is-recorded
    (:suite :mcclim.properties.robust :function climi::accept-values-pane-displayer)
  (lambda (frame stream &rest options)
    (apply #'call-original frame stream options)
    (terpri stream)))

;;; Dialogs that the buttons of other dialogs open

(defun press-dialog-button (dialog identifier)
  (let ((button (climi::find-av-button identifier dialog)))
    (climi::av-execute-action dialog (climi::av-command-button-action button)
                              (climi::av-command-button-resynchronize button))))

(defun run-nested-dialogs (pane kinds end changes)
  "Run a dialog for each of KINDS, each opened by a button of the one before. The last one ends in
the way END, the others with Exit. If CHANGES, the field of a dialog changes while it waits.
Return what each dialog returned, the outermost first."
  (let ((results '()))
    (labels ((ask (kinds waiting)
               (let ((opened nil) (kind (first kinds)) (inner (rest kinds)))
                 (flet ((show (dialog)
                          (unless opened
                            (setf opened t)
                            (queue-in-pane (if (eq kind :own-window)
                                               (frame-standard-output dialog)
                                               pane)
                                           (lambda ()
                                             (when (and changes waiting)
                                               (climi::av-change-query
                                                (climi::find-av-query 'a waiting) 9))
                                             (when inner
                                               (press-dialog-button dialog 'more))
                                             (press-dialog-button
                                              dialog
                                              `(climi::av ,(if inner :exit end))))))
                          (accept-values-command-button (dialog :query-identifier 'more) "More"
                            (when inner (ask inner dialog)))
                          (nth-value 0 (accept 'integer :stream dialog :prompt "A" :default 1
                                                        :query-identifier 'a))))
                   (push (ending-dialog
                           (climi::invoke-accepting-values pane #'show
                                                           :own-window (eq kind :own-window)))
                         results)))))
      (ask kinds nil))
    results))

(defproperty robust.raster.dialog-of-a-button-ends
    ((kinds (list (gen-member :pane :own-window) :min-length 2 :max-length 3))
     (end (gen-member :exit :abort)) (changes (gen-boolean)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "The buttons of the inner dialog answer. What happens to the outer one meanwhile is done later."
  (call-with-inline-dialog-pane
   (lambda (pane window)
     (declare (ignore window))
     (let ((outer (if changes '(9) '(1))))
       (holds (equal (append (make-list (1- (length kinds)) :initial-element outer)
                             (list (if (eq end :exit) '(1) :aborted)))
                     (run-nested-dialogs pane kinds end changes)))))))

(define-regression robust.raster.dialog-of-a-button-ends.exit
  robust.raster.dialog-of-a-button-ends (:pane :pane) :exit nil)

(define-regression robust.raster.dialog-of-a-button-ends.cancel
  robust.raster.dialog-of-a-button-ends (:pane :own-window) :abort nil)

(define-regression robust.raster.dialog-of-a-button-ends.outer-changes
  robust.raster.dialog-of-a-button-ends (:own-window :pane :pane) :exit t)

(define-regression robust.raster.dialog-of-a-button-ends.equal-fields-in-one-pane
  robust.raster.dialog-of-a-button-ends (:pane :pane :pane) :exit t)

(define-planted-defect robust.inner-dialog-waits-for-the-outer-one
    (:suite :mcclim.properties.robust :function climi::call-beside-av-actions)
  (lambda (function)
    (funcall function)))

(defun show-leave-button (frame stream)
  (accept-values-command-button (stream :query-identifier 'leave) "Leave"
    (frame-exit frame)))

(define-application-frame left-by-button-frame () ()
  (:menu-bar nil)
  (:command-table (left-by-button-frame :inherit-from (climi::accept-values-pane)))
  (:panes (fields climi::accept-values-pane
                  :display-function '(climi::accept-values-pane-displayer
                                      :displayer show-leave-button))
          (box :push-button :label "Box" :height 20 :min-height 20 :max-height 20))
  (:layouts (default (vertically (:width 200 :height 200) box (+fill+ fields)))))

(defun run-frame-from-dialog-button (function)
  "Run a frame from a button of a dialog, call FUNCTION with it, and press its button to leave it.
Return true if it was left."
  (call-with-inline-dialog-pane
   (lambda (pane window)
     (declare (ignore window))
     (let ((manager (frame-manager *application-frame*)) (outer nil) (left nil))
       (queue-in-pane pane (lambda ()
                             (press-dialog-button outer 'more)
                             (press-dialog-button outer '(climi::av :exit))))
       (holds (listp (ending-dialog
                       (accepting-values (pane)
                         (setf outer pane)
                         (accept-values-command-button (pane :query-identifier 'more) "More"
                           (let* ((frame (make-application-frame 'left-by-button-frame
                                                                 :frame-manager manager))
                                  (fields (find-pane-named frame 'fields)))
                             (queue-in-pane fields (lambda ()
                                                     (funcall function frame)
                                                     (press-dialog-button fields 'leave)))
                             (ending-dialog (run-frame-top-level frame)
                                            (setf left t))))))))
       left))))

(defproperty robust.raster.frame-of-a-dialog-button-has-its-own-dialogs ()
    (:suite :mcclim.properties.robust :cost :heavy)
  "A button of a dialog runs a frame, and a button of a dialog pane in that frame ends it."
  (holds (run-frame-from-dialog-button #'identity)))

(defproperty robust.raster.frame-of-a-dialog-button-lays-itself-out ((height (gen-integer-in 30 90)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "A gadget that asks for more space gets it while the frame still runs."
  (let ((before nil) (after nil))
    (run-frame-from-dialog-button
     (lambda (frame)
       (let ((box (find-pane-named frame 'box)))
         (setf before (bounding-rectangle-height box))
         (change-space-requirements box :height height :min-height height :max-height height)
         (setf after (bounding-rectangle-height box)))))
    (holds (< before 30))
    (holds (= after height))))

(define-regression robust.raster.frame-of-a-dialog-button-lays-itself-out.pin
  robust.raster.frame-of-a-dialog-button-lays-itself-out 60)

(define-regression robust.raster.frame-of-a-dialog-button-has-its-own-dialogs.pin
  robust.raster.frame-of-a-dialog-button-has-its-own-dialogs)

;;; The keys that end a dialog

(defun gen-exit-boxes ()
  (generator (list (gen-member :exit :abort '(:exit "Yes") '(:abort "No") '(:abort)
                               '(retry "Again") nil)
                   :max-length 4)))

(defproperty robust.null.keys-stand-for-exit-boxes
    ((exit-boxes (gen-exit-boxes))
     (key (gen-member :end :abort :escape :return :newline :tab #\a))
     (modifiers (gen-member 0 0 0 +control-key+)))
    (:suite :mcclim.properties.robust :cost :light)
  "Abort and Escape stand for :ABORT, End and Return for the first box that is another one."
  (classify key)
  (let ((names (mapcar #'alexandria:ensure-car (remove nil exit-boxes)))
        (event (make-instance 'key-press-event
                              :sheet nil :modifier-state modifiers
                              :key-name (if (characterp key) :|a| key)
                              :key-character (when (characterp key) key))))
    (holds (eq (cond ((plusp modifiers) nil)
                     ((member key '(:abort :escape)) (find :abort names))
                     ((member key '(:end :return :newline)) (first (remove :abort names))))
               (climi::dialog-exit-box-for-gesture event exit-boxes)))))

(define-regression robust.null.keys-stand-for-exit-boxes.return
  robust.null.keys-stand-for-exit-boxes ((:abort "No") (retry "Again") :exit) :return 0)

(define-regression robust.null.keys-stand-for-exit-boxes.escape
  robust.null.keys-stand-for-exit-boxes (:exit (:abort)) :escape 0)

(define-regression robust.null.keys-stand-for-exit-boxes.no-such-box
  robust.null.keys-stand-for-exit-boxes (:exit) :abort 0)

(define-planted-defect robust.return-aborts-a-dialog
    (:suite :mcclim.properties.robust :function climi::dialog-exit-box-for-gesture)
  (lambda (gesture exit-boxes)
    (and (call-original gesture exit-boxes)
         (alexandria:ensure-car (find nil exit-boxes :test-not #'eql)))))

;;; The menu bar of a frame while a dialog is open in one of its panes

(defvar *bar-commands* 0)

(define-application-frame dialog-bar-frame () ()
  (:menu-bar t)
  (:pointer-documentation nil)
  (:panes (above :application :width 300 :height 80 :scroll-bars nil)
          (out :application :width 300 :height 160 :scroll-bars nil))
  (:layouts (default (vertically () above out))))

(define-dialog-bar-frame-command (com-bar-count :name t :menu t) ()
  (incf *bar-commands*))

(define-dialog-bar-frame-command (com-bar-other :name t :menu t) ()
  (incf *bar-commands* 100))

(defun bar-look (frame)
  "The buttons of the menu bar of FRAME, and where the bar and the panes are."
  (list (climi::menu-children frame)
        (loop for pane in (list (climi::frame-menu-bar-pane frame)
                                (find-pane-named frame 'above) (find-pane-named frame 'out))
              collect (multiple-value-list
                       (bounding-rectangle*
                        (transform-region (sheet-native-transformation pane)
                                          (sheet-region pane)))))))

(defun choose-in-bar (frame index)
  (let ((button (elt (climi::menu-children frame) index)))
    (value-changed-callback button frame (gadget-id button) t)))

(defproperty robust.raster.menu-bar-stays-under-a-dialog
    ((clicks (list (gen-integer-in 0 1) :max-length 3))
     (end (gen-member :exit :cancel :error-at-once :error-later)) (gadgets (gen-boolean)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "The bar keeps its buttons and its place. A click on it runs nothing, not even later."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((frame (make-application-frame 'dialog-bar-frame
                                           :frame-manager (find-frame-manager :port port)))
            (*application-frame* frame)
            (*bar-commands* 0))
       (unwind-protect
            (progn
              (enable-frame frame)
              (let ((pane (find-pane-named frame 'out))
                    (table (frame-command-table frame))
                    (before (bar-look frame))
                    (during '()))
                (queue-in-pane pane (lambda () (push (bar-look frame) during)))
                (dolist (index clicks)
                  (queue-in-pane pane (lambda () (choose-in-bar frame index))))
                (run-inline-dialog pane (if gadgets +gadget-dialog-view+ +textual-dialog-view+)
                                   end)
                (holds (every (lambda (look) (equalp before look)) during))
                (when (member end '(:exit :cancel))
                  (holds during))
                (holds (equalp before (bar-look frame)))
                (holds (eq table (frame-command-table frame)))
                (holds (zerop *bar-commands*))
                (holds (null (climi::queue-read-no-hang (climi::frame-command-queue frame))))))
         (layout-disown frame))))))

(define-regression robust.raster.menu-bar-stays-under-a-dialog.click
  robust.raster.menu-bar-stays-under-a-dialog (0) :exit nil)

(define-regression robust.raster.menu-bar-stays-under-a-dialog.error
  robust.raster.menu-bar-stays-under-a-dialog () :error-later nil)

(define-planted-defect robust.menu-bar-follows-the-dialog
    (:suite :mcclim.properties.robust :function climi::call-with-dialog-in-frame)
  (lambda (function frame command-table)
    (let ((old (frame-command-table frame)))
      (setf (frame-command-table frame) command-table)
      (unwind-protect (funcall function)
        (setf (frame-command-table frame) old)))))

(define-planted-defect robust.menu-bar-answers-under-a-dialog
    (:suite :mcclim.properties.robust :function climi::choose-menu-bar-item)
  (lambda (item frame)
    (execute-frame-command
     frame (alexandria:ensure-list (climi::extract-menu-item-command item nil)))))

(define-planted-defect robust.menu-bar-is-grey-under-a-dialog
    (:suite :mcclim.properties.robust :function climi::call-with-dialog-in-frame)
  (lambda (function frame command-table)
    (call-original (lambda ()
                     (setf (climi::frame-table-under-dialog frame) command-table)
                     (funcall function))
                   frame command-table)))

;;; The label of a dialog

(defun shown-lines (record)
  "The lines of text in RECORD, from top to bottom."
  (let ((pieces '()) (lines '()))
    (labels ((visit (record)
               (if (typep record 'climi::draw-text-output-record)
                   (multiple-value-bind (x y) (output-record-position record)
                     (push (list y x (slot-value record 'climi::string)) pieces))
                   (map-over-output-records #'visit record))))
      (visit record))
    (loop for (y x string) in (sort pieces #'< :key #'first)
          do (if (and lines (< (- y (first (first lines))) 4))
                 (push (list x string) (rest (first lines)))
                 (push (list y (list x string)) lines)))
    (loop for (nil . line) in (reverse lines)
          collect (format nil "~{~A~}" (mapcar #'second (sort line #'< :key #'first))))))

(defproperty robust.raster.dialog-label-breaks-between-words
    ((width (gen-integer-in 100 290)) (name (gen-member "Count" "Add Entry" "a command"))
     (action (gen-member :wrap :wrap* :allow)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "However the lines of the pane end, and also when the dialog is displayed again."
  (call-with-inline-dialog-pane
   (lambda (pane window)
     (declare (ignore window))
     (let ((label (format nil "You are being prompted for arguments to ~A." name))
           (looks '()))
       (setf (stream-text-margins pane) `(:left (:absolute 0) :right (:absolute ,width))
             (stream-end-of-line-action pane) action)
       (flet ((look ()
                (push (shown-lines (stream-output-history pane)) looks)))
         (queue-in-pane pane #'look)
         (queue-in-pane pane (lambda ()
                               (accept-values-resynchronize climi::*accepting-values-stream*)))
         (queue-in-pane pane #'look)
         (queue-in-pane pane #'climi::av-macro-submit)
         (ending-dialog
           (accepting-values (pane :view +textual-dialog-view+ :label label)
             (accept 'integer :stream pane :prompt "Number" :default 1))))
       (holds (= 2 (length looks)))
       (dolist (lines looks)
         (let ((end (position-if (lambda (line) (search "Number" line)) lines)))
           (holds end)
           (holds (equal label (format nil "~{~A~^ ~}"
                                       (mapcar (lambda (line) (string-trim " " line))
                                               (subseq lines 0 end))))
                  "the lines are ~S" lines)))))))

(define-regression robust.raster.dialog-label-breaks-between-words.full-stop
  robust.raster.dialog-label-breaks-between-words 235 "Count" :wrap)

(define-planted-defect robust.dialog-label-breaks-like-the-pane
    (:suite :mcclim.properties.robust :function climi::display-av-label)
  (lambda (frame stream view)
    (declare (ignore view))
    (format stream "~&~A~%" (slot-value frame 'climi::label))))

(define-planted-defect robust.dialogs-only-disable-their-frame
    (:suite :mcclim.properties.robust :function climi::run-own-frame)
  (lambda (frame)
    (run-frame-top-level frame)))

(define-regression robust.dialogs-leave-no-frame.notify robust.dialogs-leave-no-frame :notify :exit)
(define-regression robust.dialogs-leave-no-frame.file robust.dialogs-leave-no-frame :file :cancel)
(define-regression robust.dialogs-leave-no-frame.menu robust.dialogs-leave-no-frame :menu :cancel)
(define-regression robust.dialogs-leave-no-frame.menu-stream robust.dialogs-leave-no-frame
  :menu-stream :error)
(define-regression robust.dialogs-leave-no-frame.window-stream robust.dialogs-leave-no-frame
  :window-stream :exit)
(define-regression robust.dialogs-leave-no-frame.pane robust.dialogs-leave-no-frame
  :pane-of-manager :exit)

;;; A dialog in a window of its own

(defun window-box (frame)
  (let ((window (frame-top-level-sheet frame)))
    (mapcar #'round
            (multiple-value-list
             (bounding-rectangle*
              (transform-region (sheet-transformation window) (sheet-region window)))))))

(defun dialog-window-look (dialog)
  "The port, the box and the size of the contents of the window of DIALOG."
  (let ((pane (frame-standard-output dialog)))
    (with-bounding-rectangle* (:x2 x2 :y2 y2) (stream-output-history pane)
      (list :port (port dialog) :box (window-box dialog)
            :graft (multiple-value-list (bounding-rectangle-size (graft pane)))
            :contents (list (ceiling x2) (ceiling y2))))))

(defun run-own-window-dialog (pane fields later options)
  "The looks of a dialog of FIELDS lines in its own window, at first and with LATER more."
  (let ((looks '()) (lines fields))
    (flet ((look ()
             (push (dialog-window-look climi::*accepting-values-stream*) looks)))
      (queue-in-pane pane #'look)
      (queue-in-pane pane (lambda ()
                            (incf lines later)
                            (accept-values-resynchronize climi::*accepting-values-stream*)))
      (queue-in-pane pane #'look)
      (queue-in-pane pane #'climi::av-macro-submit)
      (ending-dialog
        (apply #'climi::invoke-accepting-values pane
               (lambda (stream)
                 (dotimes (i lines)
                   (accept 'integer :stream stream :prompt (format nil "Number ~D" i)
                                    :query-identifier i :default i)
                   (terpri stream)))
               :own-window t options)))
    (reverse looks)))

(defun near-p (one other tolerance)
  (every (lambda (one other) (<= (abs (- one other)) tolerance)) one other))

(defproperty robust.raster.own-window-dialog-fits
    ((fields (gen-integer-in 1 8)) (later (gen-integer-in 0 8))
     (place (gen-member nil '(20 30))) (size (gen-member nil '(200 90)))
     (elsewhere (gen-boolean)) (managed (gen-boolean)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "The window has the size of its contents and lies over the middle of its frame, on the port of
that frame. A place or a size that the caller gives stays. The window goes with the dialog, also
if the caller gives the frame manager."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let ((frame (make-application-frame 'inline-dialog-frame
                                          :left 100 :top 80
                                          :frame-manager (find-frame-manager :port port)))
           (other (and elsewhere
                       (make-application-frame
                        'inline-dialog-frame
                        :frame-manager (find-frame-manager
                                        :port (find-port :server-path '(:null)))))))
       (unwind-protect
            (let ((*application-frame* (or other frame)))
              (enable-frame frame)
              (let ((looks (run-own-window-dialog
                            (find-pane-named frame 'out) fields later
                            (append (when place (list :x-position (first place)
                                                      :y-position (second place)))
                                    (when size (list :width (first size)
                                                     :height (second size)))
                                    (when managed
                                      (list :frame-manager (frame-manager frame)))))))
                (holds (= 2 (length looks)))
                (holds (= 1 (length (sheets-port-live-windows port))))
                (loop for (nil port-of-dialog nil (x1 y1 x2 y2) nil graft nil contents) in looks
                      do (holds (eq port port-of-dialog))
                         (holds (and (<= 0 x1) (<= 0 y1)))
                         (if size
                             (holds (near-p size (list (- x2 x1) (- y2 y1)) 1))
                             (holds (and (<= (min (second graft) (second contents)) (- y2 y1))
                                         (<= (min (first graft) (first contents)) (- x2 x1))))))
                (destructuring-bind (&key box graft contents &allow-other-keys) (first looks)
                  (destructuring-bind (x1 y1 x2 y2) box
                    (unless size
                      (holds (<= (- y2 y1) (+ (second contents) 10)))
                      (holds (<= (- x2 x1) (+ (max 240 (first contents)) 10))))
                    (if place
                        (holds (near-p place (list x1 y1) 1))
                        (destructuring-bind (a1 b1 a2 b2) (window-box frame)
                          (flet ((expected (from to length limit)
                                   (max 0 (min (- (/ (+ from to) 2) (/ length 2))
                                               (- limit length)))))
                            (holds (near-p (list x1 y1)
                                           (list (expected a1 a2 (- x2 x1) (first graft))
                                                 (expected b1 b2 (- y2 y1) (second graft)))
                                           2)))))))))
         (when other (layout-disown other))
         (layout-disown frame))))))

(define-regression robust.raster.own-window-dialog-fits.alone
  robust.raster.own-window-dialog-fits 4 0 nil nil nil nil)

(define-regression robust.raster.own-window-dialog-fits.other-port
  robust.raster.own-window-dialog-fits 2 0 nil nil t nil)

(define-regression robust.raster.own-window-dialog-fits.managed
  robust.raster.own-window-dialog-fits 1 0 nil nil nil t)

(define-regression robust.raster.own-window-dialog-fits.grows
  robust.raster.own-window-dialog-fits 1 8 nil nil nil nil)

(define-planted-defect robust.own-window-dialog-keeps-its-first-size
    (:suite :mcclim.properties.robust :function climi::fit-dialog-window)
  (lambda (frame &key growp)
    (unless growp
      (call-original frame))))

(define-planted-defect robust.own-window-dialog-has-one-size
    (:suite :mcclim.properties.robust :function climi::fit-dialog-window)
  (constantly nil))

(define-planted-defect robust.own-window-dialog-stays-in-the-corner
    (:suite :mcclim.properties.robust :function climi::place-dialog-window)
  (constantly nil))

;;; Notices

(defun gen-notice-boxes ()
  (generator (list (gen-member :exit :abort '(:exit) '(:exit "Yes") '(:abort "No") '(:abort)
                               '(retry "Again") 'retry nil :help)
                   :max-length 4)))

(defun notice-box-label (box)
  (destructuring-bind (name &optional label) (alexandria:ensure-list box)
    (or label (ecase name (:exit "OK") (:abort "Cancel") (retry "Retry")))))

(defun button-labels (frame)
  (let ((labels '()))
    (map-over-sheets (lambda (sheet)
                       (when (typep sheet 'push-button)
                         (push (gadget-label sheet) labels)))
                     (frame-top-level-sheet frame))
    labels))

(defun call-with-notice-frame (function &rest options)
  "Call FUNCTION with an open frame whose manager can answer dialogs."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (make-instance 'answering-frame-manager :port port))
            (climi::*default-frame-manager* manager)
            (frame (apply #'make-application-frame 'inline-dialog-frame
                          :frame-manager manager options))
            (*application-frame* frame))
       (unwind-protect (progn (enable-frame frame)
                              (funcall function frame))
         (layout-disown frame))))))

(defun press-key-in-window (window key modifiers)
  (distribute-event (port window)
                    (make-instance 'key-press-event
                                   :sheet window :modifier-state modifiers
                                   :key-name (if (characterp key) :|a| key)
                                   :key-character (when (characterp key) key))))

(defproperty robust.raster.keys-answer-a-notice
    ((exit-boxes (gen-notice-boxes))
     (key (gen-member :end :abort :escape :return :newline :tab #\a))
     (modifiers (gen-member 0 0 0 +control-key+)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "NOTIFY-USER returns the name of the box that the key stands for. After another key the notice
stays open. A box may be only a name."
  (classify key)
  (call-with-notice-frame
   (lambda (frame)
     (let* ((boxes (remove nil (remove :help exit-boxes)))
            (names (mapcar #'alexandria:ensure-car boxes))
            (expected (cond ((plusp modifiers) nil)
                            ((member key '(:abort :escape)) (find :abort names))
                            ((member key '(:end :return :newline))
                             (first (remove :abort names)))))
            (labels '())
            (stayed nil))
       (setf (dialog-answer (frame-manager frame))
             (lambda (notice)
               (let ((window (frame-top-level-sheet notice)))
                 (setf labels (button-labels notice))
                 (press-key-in-window window key modifiers)
                 (queue-in-pane window (lambda ()
                                         (setf stayed t)
                                         (frame-exit notice))))))
       (let ((outcome (ending-dialog (notify-user frame "message" :exit-boxes exit-boxes))))
         (holds (equal (list (or expected :abort)) outcome) "the answer is ~S" outcome)
         (holds (eq stayed (null expected)))
         (holds (equal (sort (mapcar #'notice-box-label boxes) #'string<)
                       (sort labels #'string<))))))))

(define-regression robust.raster.keys-answer-a-notice.return
  robust.raster.keys-answer-a-notice ((:abort "No") (retry "Again") :exit) :return 0)

(define-regression robust.raster.keys-answer-a-notice.escape
  robust.raster.keys-answer-a-notice ((:exit "Yes") (:abort "No")) :escape 0)

(define-regression robust.raster.keys-answer-a-notice.no-such-box
  robust.raster.keys-answer-a-notice ((:exit "Yes")) :escape 0)

(define-regression robust.raster.keys-answer-a-notice.names
  robust.raster.keys-answer-a-notice (:exit :abort :help) :tab 0)

(define-planted-defect robust.notice-ignores-its-keys
    (:suite :mcclim.properties.robust :function climi::dialog-exit-box-for-gesture)
  (constantly nil))

(define-planted-defect robust.notice-shows-help-box
    (:suite :mcclim.properties.robust :function climi::notice-exit-boxes)
  (lambda (manager frame exit-boxes)
    (call-original manager frame (substitute '(helping "Help") :help exit-boxes))))

(defproperty robust.raster.notice-gets-the-keyboard
    ((reported (gen-member nil :frame :other-frame)) (key (gen-member :return :escape)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "Keys go to a notice also if its frame has not handled yet the report that it got the keyboard,
but not if the user has gone to a frame that has nothing to do with the notice."
  (classify reported)
  (call-with-notice-frame
   (lambda (frame)
     (let* ((manager (frame-manager frame))
            (other (make-application-frame 'inline-dialog-frame :frame-manager manager))
            (stayed nil))
       (unwind-protect
            (let ((window (frame-top-level-sheet (if (eq reported :other-frame) other frame))))
              (enable-frame other)
              (when reported
                (distribute-event (port window)
                                  (make-instance 'climb:window-manager-focus-event
                                                 :sheet window)))
              (setf (dialog-answer manager)
                    (lambda (notice)
                      (press-key-in-window window key 0)
                      (queue-in-pane (frame-top-level-sheet notice)
                                     (lambda ()
                                       (setf stayed t)
                                       (frame-exit notice)))))
              (let ((outcome (ending-dialog
                               (notify-user frame "message" :exit-boxes '(:exit :abort)))))
                (holds (eq stayed (eq reported :other-frame)))
                (holds (equal (list (if (and (eq key :return) (not stayed)) :exit :abort))
                              outcome)
                       "the answer is ~S" outcome)))
         (layout-disown other))))))

(define-regression robust.raster.notice-gets-the-keyboard.late-report
  robust.raster.notice-gets-the-keyboard :frame :return)

(define-regression robust.raster.notice-gets-the-keyboard.other-frame
  robust.raster.notice-gets-the-keyboard :other-frame :return)

(define-planted-defect robust.late-reports-take-the-keyboard
    (:suite :mcclim.properties.robust :function climi::chosen-after-report-p)
  (lambda (window reported)
    (eq window reported)))

(define-planted-defect robust.notices-take-the-keyboard-from-other-frames
    (:suite :mcclim.properties.robust :function climi::chosen-after-report-p)
  (constantly t))

(defproperty robust.raster.notice-lies-over-its-window
    ((left (gen-member 0 60 300 5000)) (top (gen-member 0 40 200 5000))
     (over (gen-member :frame :pane :other-frame :screen :other-port :nothing)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "A notice opens over the middle of the associated window, else of its frame, else of the
screen, and wholly on the screen. The window manager is told the same."
  (classify over)
  (call-with-notice-frame
   (lambda (frame)
     (let* ((manager (frame-manager frame))
            (graft (graft (frame-top-level-sheet frame)))
            (other (case over
                     (:other-frame
                      (make-application-frame 'inline-dialog-frame
                                              :left 150 :top 120 :frame-manager manager))
                     (:other-port
                      (make-application-frame
                       'inline-dialog-frame
                       :frame-manager (find-frame-manager
                                       :port (find-port :server-path '(:null)))))))
            (box nil)
            (owner nil))
       (unwind-protect
            (progn
              (when other (enable-frame other))
              (setf (dialog-answer manager) (lambda (notice)
                                              (setf box (window-box notice)
                                                    owner (climi::frame-owner-window notice))
                                              (frame-exit notice)))
              (ending-dialog
                (climi::frame-manager-notify-user
                 manager "message"
                 :frame (unless (eq over :nothing) frame)
                 :associated-window (ecase over
                                      ((:frame :nothing) nil)
                                      (:pane (find-pane-named frame 'out))
                                      ((:other-frame :other-port)
                                       (find-pane-named other 'out))
                                      (:screen graft))))
              (holds box)
              (holds (eq owner (ecase over
                                 ((:frame :pane :other-port) (frame-top-level-sheet frame))
                                 (:other-frame (frame-top-level-sheet other))
                                 ((:screen :nothing) nil))))
              (multiple-value-bind (graft-width graft-height) (bounding-rectangle-size graft)
                (destructuring-bind (x1 y1 x2 y2) box
                  (destructuring-bind (a1 b1 a2 b2)
                      (ecase over
                        ((:frame :pane :other-port) (window-box frame))
                        (:other-frame (window-box other))
                        ((:screen :nothing) (list 0 0 graft-width graft-height)))
                    (flet ((expected (from to length limit)
                             (max 0 (min (- (/ (+ from to) 2) (/ length 2))
                                         (- limit length)))))
                      (holds (near-p (list x1 y1)
                                     (list (expected a1 a2 (- x2 x1) graft-width)
                                           (expected b1 b2 (- y2 y1) graft-height))
                                     2)
                             "the notice is at ~S" box))))))
         (when other (layout-disown other)))))
   :left left :top top))

(define-regression robust.raster.notice-lies-over-its-window.frame
  robust.raster.notice-lies-over-its-window 300 200 :frame)

(define-regression robust.raster.notice-lies-over-its-window.other-frame
  robust.raster.notice-lies-over-its-window 300 200 :other-frame)

(define-regression robust.raster.notice-lies-over-its-window.other-port
  robust.raster.notice-lies-over-its-window 300 200 :other-port)

(define-regression robust.raster.notice-lies-over-its-window.nothing
  robust.raster.notice-lies-over-its-window 0 0 :nothing)

(define-planted-defect robust.notice-stays-in-the-corner
    (:suite :mcclim.properties.robust :function climi::place-notice)
  (constantly nil))

(define-planted-defect robust.notice-belongs-to-its-frame
    (:suite :mcclim.properties.robust
     :method (climi::frame-owner-window (climi::generic-notify-user-frame)))
  (lambda (notice)
    (let ((caller (climi::frame-calling-frame notice)))
      (and caller (frame-top-level-sheet caller)))))

(define-planted-defect robust.notice-forgets-its-associated-window
    (:suite :mcclim.properties.robust :function climi::place-notice)
  (lambda (frame)
    (setf (slot-value frame 'climi::associated-window) nil)
    (call-original frame)))

;;; The input cursor of a text field

(define-application-frame field-cursor-frame () ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (field :text-field :value "some text")
          (editor :text-editor :value (format nil "some~%text"))
          (other :text-field :value "other"))
  (:layouts (default (vertically () field editor other))))

(defproperty robust.raster.field-shows-its-cursor-with-the-keyboard
    ((name (gen-member 'field 'editor)) (focus (gen-member 'field 'editor 'other))
     (away (gen-boolean)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "A text field shows where its cursor stands only while it has the keyboard, or would have it
if another program did not."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((frame (make-application-frame 'field-cursor-frame
                                           :frame-manager (find-frame-manager :port port)))
            (*application-frame* frame))
       (unwind-protect
            (progn
              (enable-frame frame)
              (let* ((gadget (find-pane-named frame name))
                     (buffer (climi::editor-buffer gadget))
                     (window (sheet-mirror (frame-top-level-sheet frame))))
                (flet ((picture (move)
                         (funcall move gadget buffer nil 1)
                         (robust-repaint-differences window)
                         (robust-window-pixels window)))
                  (setf (port-keyboard-input-focus port) (find-pane-named frame focus))
                  (holds (eq (find-pane-named frame focus) (port-keyboard-input-focus port)))
                  (setf (climi::port-keyboard-away-p port) away)
                  (holds (eq (eq name focus)
                             (not (equalp (picture #'climi::ie-beginning-of-line)
                                          (picture #'climi::ie-end-of-line))))))))
         (layout-disown frame))))))

(define-regression robust.raster.field-shows-its-cursor-with-the-keyboard.without
  robust.raster.field-shows-its-cursor-with-the-keyboard field other nil)

(define-regression robust.raster.field-shows-its-cursor-with-the-keyboard.with
  robust.raster.field-shows-its-cursor-with-the-keyboard field field nil)

(define-regression robust.raster.field-shows-its-cursor-with-the-keyboard.away
  robust.raster.field-shows-its-cursor-with-the-keyboard field field t)

(define-planted-defect robust.every-field-shows-a-cursor
    (:suite :mcclim.properties.robust :function climi::edited-gadget-p)
  (constantly t))

(define-planted-defect robust.field-loses-its-cursor-to-another-program
    (:suite :mcclim.properties.robust :function climi::edited-gadget-p)
  (lambda (gadget)
    (cursor-focus (climi::edit-cursor gadget))))
