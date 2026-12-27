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

(define-application-frame tab-callback-frame ()
  ()
  (:menu-bar nil)
  (:panes (tabs (make-pane 'clim-tab-layout:tab-layout
                           :pages (loop for title in '("first" "second")
                                        collect (clim-tab-layout::make-tab-page
                                                 title (make-pane 'basic-pane)
                                                 :presentation-type
                                                 'clim-tab-layout:tab-page)))))
  (:layouts (default tabs)))

(test ledger.tab-page-callback-lists
  "The callback of a tab page can be a list, also one that runs a command."
  (with-ledger-frame (frame 'tab-callback-frame)
    (let* ((tabs (find-pane-named frame 'tabs))
           (page (second (clim-tab-layout:tab-layout-pages tabs))))
      (flet ((calls (callback)
               (setf (clim-tab-layout:tab-layout-enabled-page tabs)
                     (first (clim-tab-layout:tab-layout-pages tabs))
                     (clim-tab-layout::tab-page-enabled-callback page) callback)
               (franz-calls
                 (setf (clim-tab-layout:tab-layout-enabled-page tabs) page)
                 (run-queued-commands frame))))
        (is (equal `((,frame ,page)) (calls 'note-franz-call)))
        (is (equal `((,frame ,page a b)) (calls '(note-franz-call a b))))
        (is (equal `((,frame ,page a)) (calls (command-callback 'note-franz-call 'a))))))))

(test ledger.tab-page-without-a-title
  "A tab page whose title is NIL has an empty tab, and is not named NIL."
  (with-ledger-frame (frame 'tab-callback-frame)
    (let* ((tabs (find-pane-named frame 'tabs))
           (header (clim-tab-layout::tab-layout-header-pane tabs))
           (page (first (clim-tab-layout:tab-layout-pages tabs))))
      (flet ((header-with (title)
               (setf (clim-tab-layout:tab-page-title page) title)
               (redisplay-frame-pane frame header :force-p t)
               (let ((texts '()))
                 (labels ((visit (record)
                            (if (typep record 'climi::draw-text-output-record)
                                (push (slot-value record 'climi::string) texts)
                                (map-over-output-records #'visit record))))
                   (visit (stream-output-history header)))
                 (list (sort texts #'string<)
                       (multiple-value-list
                        (bounding-rectangle-size (stream-output-history header)))))))
        (is (equal '("first" "second") (first (header-with "first"))))
        (let ((untitled (header-with nil)))
          (is (not (member "NIL" (first untitled) :test #'string-equal)))
          (is (equal (header-with "") untitled)))
        (setf (clim-tab-layout:tab-page-title page) nil)
        (is (null (clim-tab-layout:find-tab-page-named "NIL" tabs)))))))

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

(define-application-frame german-frame (ledger-number-frame)
  ()
  (:menu-bar nil)
  (:command-table (german-frame :inherit-from (climi::accept-values-pane)))
  (:panes (dialog climi::accept-values-pane
                  :display-function '(climi::accept-values-pane-displayer
                                      :displayer display-ledger-number)))
  (:layouts (default dialog)))

(defmethod frame-pointer-button-documentation ((frame german-frame) button)
  (if (eq button :right) "Rechts" (call-next-method)))

(defmethod frame-modifier-key-documentation ((frame german-frame) modifier)
  (if (eq modifier :shift) "Umschalt" (call-next-method)))

(defmethod frame-menu-translator-documentation ((frame german-frame))
  "Auswahl")

(defun documentation-line (modifiers buttons)
  (let ((translator (find-presentation-translator 'climi::presentation-menu
                                                  'global-command-table))
        (presentation (make-instance 'standard-presentation :object 1 :type 'integer
                                                            :single-box t)))
    (with-output-to-string (stream)
      (climi::print-pointer-documentation
       stream *standard-output*
       (list modifiers
             (loop for button in buttons collect (list button presentation translator t))
             '())
       0 0))))

(test ledger.pointer-documentation-words
  (let ((modifiers (logior +shift-key+ +control-key+))
        (buttons (list +pointer-left-button+ +pointer-right-button+)))
    (with-ledger-frame (frame 'ledger-number-frame)
      (declare (ignore frame))
      (is (equal "sh-c-L: Menu; sh-c-R: Menu." (documentation-line modifiers buttons)))
      (is (equal "WheelUp: Menu." (documentation-line 0 (list +pointer-wheel-up+)))))
    (with-ledger-frame (frame 'german-frame)
      (declare (ignore frame))
      (is (equal "Umschalt-c-L: Auswahl; Umschalt-c-Rechts: Auswahl."
                 (documentation-line modifiers buttons))))))

(defvar *invalid-queries* '())

(defmethod display-invalid-queries ((frame german-frame) stream query-info)
  (push (list* stream (mapcar #'rest query-info)) *invalid-queries*))

(defclass typed-text ()
  ((text :initarg :text :reader stream-input-buffer)
   (insertion-pointer :accessor stream-insertion-pointer)
   (scan-pointer :accessor stream-scan-pointer)))

(defmethod climi::reset-scan-pointer ((stream typed-text) &optional scan-pointer)
  (declare (ignore scan-pointer)))

(defmethod climi::stream-fill-pointer ((stream typed-text))
  (length (stream-input-buffer stream)))

(defmethod stream-read-gesture ((stream typed-text) &key &allow-other-keys)
  nil)

(test ledger.display-invalid-queries
  "The frame hears of the wrong fields when the dialog should end, and not otherwise."
  (let ((*displayed-number* nil)
        (*invalid-queries* '()))
    (with-ledger-frame (frame 'german-frame)
      (let* ((stream (find-pane-named frame 'dialog))
             (climi::*accepting-values-stream* stream))
        (redisplay-frame-pane frame stream :force-p t)
        (flet ((submit (text)
                 (setf *invalid-queries* '())
                 (climi::av-apply-stream (make-instance 'typed-text :text text)
                                         (climi::find-av-query 'number stream))
                 (press-dialog-key 'climi::av-submit)
                 *invalid-queries*))
          (is (null (submit "7")))
          (destructuring-bind (((shown (identifier condition)) . more)) (list (submit "seven"))
            (is (null more))
            (is (eq stream shown))
            (is (eq 'number identifier))
            (is (typep condition 'error)))
          (is (null (submit "8"))))
        (setf *invalid-queries* '())
        (display-invalid-queries
         (make-instance 'climi::accept-values :name 'dialog :calling-frame frame
                                              :displayer #'identity :stream stream)
         stream '((query name nil)))
        (is (equal `((,stream (name nil))) *invalid-queries*))))))

(defclass focus-pane (basic-pane)
  ((notes :initform '() :accessor focus-notes)))

(defmethod note-sheet-gain-focus ((pane focus-pane))
  (push :gain (focus-notes pane)))

(defmethod note-sheet-lose-focus ((pane focus-pane))
  (push :lose (focus-notes pane)))

(test ledger.note-sheet-focus
  (let ((port (make-instance 'focus-port))
        (one (make-instance 'focus-pane))
        (two (make-instance 'focus-pane)))
    (flet ((focus (sheet)
             (setf (focus-notes one) '()
                   (focus-notes two) '())
             (setf (port-keyboard-input-focus port) sheet)
             (list (focus-notes one) (focus-notes two))))
      (is (equal '((:gain) ()) (focus one)))
      (is (equal '((:lose) (:gain)) (focus two)))
      (is (equal '(() ()) (focus two)))
      (is (equal '((:gain) (:lose)) (focus one))))))
