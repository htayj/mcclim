(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.franz-names
  :in :mcclim.ledger)

(defvar *franz-calls* '())

(defun note-franz-call (&rest arguments)
  (push (list* *application-frame* arguments) *franz-calls*))

(define-application-frame franz-names-frame ()
  ()
  (:menu-bar nil)
  (:panes (button push-button :label "Push")
          (slider slider :value 1 :min-value 0 :max-value 10)
          (field text-field :value "one two")
          (output :application))
  (:layouts (default (vertically () button slider field output))))

(defmacro franz-calls (&body body)
  `(let ((*franz-calls* '()))
     ,@body
     (reverse *franz-calls*)))

(test ledger.callback-lists
  "The gadget and its own arguments come first, then the arguments of the list."
  (with-ledger-frame (frame 'franz-names-frame)
    (flet ((gadget (class &rest initargs)
             (apply #'make-pane class :id 'id :client 'client initargs)))
      (loop for (callback . rest) in '((note-franz-call)
                                       ((note-franz-call))
                                       ((note-franz-call a b) a b))
            for button = (gadget 'push-button :activate-callback callback
                                              :armed-callback callback
                                              :disarmed-callback callback)
            for slider = (gadget 'slider :value 1 :min-value 0 :max-value 10
                                         :value-changed-callback callback
                                         :drag-callback callback)
            do (is (equal (make-list 3 :initial-element (list* frame button rest))
                          (franz-calls (activate-callback button 'client 'id)
                                       (armed-callback button 'client 'id)
                                       (disarmed-callback button 'client 'id))))
               (is (equal (make-list 2 :initial-element (list* frame slider 5 rest))
                          (franz-calls (value-changed-callback slider 'client 'id 5)
                                       (drag-callback slider 'client 'id 5))))))))

(defun run-queued-commands (frame)
  (let* ((sheet (frame-top-level-sheet frame))
         (queue (climi::sheet-event-queue sheet)))
    (loop for event = (climi::queue-read-no-hang queue)
          while event
          do (handle-event (event-sheet event) event))
    (loop for command = (climi::queue-read-no-hang (climi::frame-command-queue frame))
          while command
          do (execute-frame-command frame command))))

(test ledger.command-callback
  "The function runs as a command of the frame, not while the gadget calls back."
  (with-ledger-frame (frame 'franz-names-frame)
    (let* ((callback (command-callback 'note-franz-call 'a 'b))
           (button (make-pane 'push-button :activate-callback callback))
           (slider (make-pane 'slider :value 1 :min-value 0 :max-value 10
                                      :value-changed-callback callback)))
      (is (null (franz-calls (activate-callback button 'client 'id))))
      (is (equal `((,frame ,button a b)) (franz-calls (run-queued-commands frame))))
      (is (null (franz-calls (value-changed-callback slider 'client 'id 5))))
      (is (equal `((,frame ,slider 5 a b)) (franz-calls (run-queued-commands frame)))))))

(test ledger.gadget-current-selection
  (with-ledger-frame (frame 'franz-names-frame)
    (let* ((field (find-pane-named frame 'field))
           (cursor (climi::edit-cursor field)))
      (is (null (gadget-current-selection field)))
      (climi::smooth-set-position cursor (cluffer:line cursor) 0)
      (let ((slide (climi::find-slide field :select cursor)))
        (climi::smooth-set-position (climi::rcursor slide) (cluffer:line cursor) 3))
      (is (equal "one" (gadget-current-selection field)))
      (setf (gadget-value field) "other")
      (is (null (gadget-current-selection field)))))
  (is (null (gadget-current-selection (make-instance 'text-field)))))

(test ledger.bulletin-board
  "Each pane has its own size at its position, and the board holds them all."
  (with-ledger-frame (frame 'franz-names-frame)
    (declare (ignorable frame))
    (let* ((small (make-pane 'basic-pane :width 20 :height 10))
           (large (make-pane 'basic-pane :width 50 :height 40))
           (at-point (make-pane 'basic-pane :width 5 :height 6))
           (board (bulletin-board (:name 'board) (((+ 5 5) 15) small) ((100 30) large)))
           (points (make-pane 'bulletin-board-pane
                              :contents (list (list (make-point 7 8) at-point)))))
      (flet ((place (sheet)
               (multiple-value-list
                (bounding-rectangle* (transform-region (sheet-transformation sheet)
                                                       (sheet-region sheet)))))
             (size (pane)
               (let ((space (compose-space pane)))
                 (list (space-requirement-width space) (space-requirement-height space)))))
        (is (eq 'board (pane-name board)))
        (is (equalp '(150 70) (size board)))
        (is (equalp '(12 14) (size points)))
        (allocate-space board 300 300)
        (allocate-space points 300 300)
        (is (every #'= '(10 15 30 25) (place small)))
        (is (every #'= '(100 30 150 70) (place large)))
        (is (every #'= '(7 8 12 14) (place at-point)))))))

(test ledger.color-stream-p
  (with-ledger-frame (frame 'franz-names-frame)
    (let ((output (find-pane-named frame 'output)))
      (is (eq t (color-stream-p output)))
      (is (eq t (color-stream-p (make-instance 'standard-encapsulating-stream
                                               :stream output))))
      (setf (frame-palette frame) (make-palette (port frame) :color-p nil))
      (is (eq nil (color-stream-p output)))))
  (is (eq nil (color-stream-p (make-broadcast-stream)))))

(test ledger.palette-colors
  (with-ledger-frame (frame 'franz-names-frame)
    (let ((palette (make-palette (port frame))))
      (add-colors-to-palette palette +red+ +green+ +blue+)
      (remove-colors-from-palette palette +red+ +blue+)
      (is (equal (list +green+) (climi::palette-colors palette))))))

(define-gesture-name :franz-button :pointer-button-press (:middle :shift :control))
(define-gesture-name :franz-key :keyboard (#\k :meta))
(define-gesture-name :franz-indirect :indirect :franz-key)

(test ledger.gesture-name-parts
  (is (equal (list +pointer-middle-button+ (logior +shift-key+ +control-key+))
             (multiple-value-list (gesture-name-button-and-modifiers :franz-button))))
  (is (equal (list #\k +meta-key+)
             (multiple-value-list (gesture-name-keysym-and-modifiers :franz-key))))
  (is (equal (list #\k +meta-key+)
             (multiple-value-list (gesture-name-keysym-and-modifiers :franz-indirect))))
  (is (null (gesture-name-button-and-modifiers :franz-key)))
  (is (null (gesture-name-keysym-and-modifiers :franz-button))))

(test ledger.iconic-view
  (is (typep +iconic-view+ 'iconic-view))
  (is (typep +iconic-view+ 'gadget-view)))

(test ledger.destroy-activity
  (let* ((port (find-port :server-path '(:null)))
         (manager (find-frame-manager :port port))
         (activity (make-instance 'planned-activity :frame-manager manager)))
    (unwind-protect
         (let ((frames (loop for tag in '(1 2 3)
                             collect (start-application-frame activity 'planned-frame
                                                              :tag tag))))
           (is (every (lambda (frame) (eq :enabled (frame-state frame))) frames))
           (destroy-activity activity)
           (is (every (lambda (frame) (eq :disowned (frame-state frame))) frames)))
      (destroy-port port))))
