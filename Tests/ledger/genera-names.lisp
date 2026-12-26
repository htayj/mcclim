(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.genera-names
  :in :mcclim.ledger)

(defvar *genera-name-events* '())

(defun genera-name-events ()
  (reverse (shiftf *genera-name-events* '())))

(define-command-table genera-names-inner)
(define-command (com-genera-names-inner :command-table genera-names-inner :menu t) ())

(define-pane-type :genera-names-pane (&rest options &key (lines 4) &allow-other-keys)
  (remf options :lines)
  `(make-clim-application-pane :height '(,lines :line) ,@options))

(define-application-frame genera-names-frame ()
  ()
  (:command-table (genera-names-frame
                   :inherit-from (genera-names-inner)
                   :menu (("Inner" :menu genera-names-inner))))
  (:panes (scrolled :application :scroll-bars :both :width 200 :height 100)
          (defined :genera-names-pane :lines 3 :scroll-bars nil))
  (:layouts (default (vertically () scrolled defined))
            (other scrolled)))

(defmethod note-frame-layout-changed ((fm t) (frame genera-names-frame))
  (push (list :layout (frame-current-layout frame)) *genera-name-events*))

(defvar *genera-name-scroll* nil)

(defmethod note-viewport-position-changed ((frame genera-names-frame) pane x y)
  (push (list (pane-name pane) x y) *genera-name-events*)
  (alexandria:when-let ((target *genera-name-scroll*))
    (scroll-extent pane 0 target)))

(defun genera-names-tall-pane (frame)
  (let ((pane (find-pane-named frame 'scrolled)))
    (draw-rectangle* pane 0 0 1000 1200)
    (finish-output pane)
    (genera-name-events)
    pane))

(test ledger.genera-names.viewport-position
  "The method is called once for each change, after the pane has moved."
  (with-ledger-frame (frame 'genera-names-frame)
    (let ((pane (genera-names-tall-pane frame)))
      (scroll-extent pane 0 300)
      (is (equal '((scrolled 0 300)) (genera-name-events)))
      (is (equal '(0 300) (multiple-value-list (window-viewport-position pane))))
      (scroll-extent pane 0 300)
      (is (equal '() (genera-name-events)))
      (setf (window-viewport-position pane) (values 10 20))
      (is (equal '((scrolled 10 20)) (genera-name-events)))
      (scroll-extent pane 0 5000)
      (let ((events (genera-name-events)))
        (is (= 1 (length events)))
        (is (equal (multiple-value-list (window-viewport-position pane))
                   (rest (first events)))))
      (scroll-extent pane 0 6000)
      (is (equal '() (genera-name-events)))
      (window-clear pane)
      (is (equal '((scrolled 0 0)) (genera-name-events))))))

(test ledger.genera-names.viewport-position.dragged
  "Moving the thumb of a scroll bar is a change like any other."
  (with-ledger-frame (frame 'genera-names-frame)
    (let* ((pane (genera-names-tall-pane frame))
           (scroller (pane-scroller pane)))
      (climi::scroller-pane/vertical-drag-callback scroller 40)
      (is (equal '((scrolled 0 40)) (genera-name-events)))
      (climi::scroller-pane/vertical-drag-callback scroller 40)
      (is (equal '() (genera-name-events))))))

(test ledger.genera-names.viewport-position.scrolling-method
  "A method that scrolls is called until the position settles."
  (with-ledger-frame (frame 'genera-names-frame)
    (let ((pane (genera-names-tall-pane frame)))
      (let ((*genera-name-scroll* 100))
        (scroll-extent pane 0 300))
      (is (equal '((scrolled 0 300) (scrolled 0 100)) (genera-name-events)))
      (is (equal '(0 100) (multiple-value-list (window-viewport-position pane)))))))

(test ledger.genera-names.scroll-bar-current
  "The place and the size of the thumb are fractions of the contents."
  (with-ledger-frame (frame 'genera-names-frame)
    (let ((pane (genera-names-tall-pane frame)))
      (scroll-extent pane 0 300)
      (let ((scroll-bar (slot-value (pane-scroller pane) 'climi::vscrollbar)))
        (is (= 300 (gadget-value scroll-bar)))
        (is (= 1/4 (rational (scroll-bar-current-value scroll-bar))))
        (is (= (/ (climi::scroll-bar-thumb-size scroll-bar) 1200)
               (scroll-bar-current-size scroll-bar)))))))

(test ledger.genera-names.layout-changed
  "The frame manager is told once of a new layout and not of the same one."
  (with-ledger-frame (frame 'genera-names-frame)
    (genera-name-events)
    (flet ((layouts ()
             (remove :layout (genera-name-events) :key #'first :test-not #'eq)))
      (setf (frame-current-layout frame) 'other)
      (is (equal '((:layout other)) (layouts)))
      (setf (frame-current-layout frame) 'other)
      (is (equal '() (layouts))))))

(test ledger.genera-names.frame-states
  "The names of CLIM on Genera return no value of interest and change the state."
  (with-ledger-frame (frame 'genera-names-frame)
    (is (null (iconify-frame frame)))
    (is (eq :shrunk (frame-state frame)))
    (is (null (deiconify-frame frame)))
    (is (eq :enabled (frame-state frame)))
    (is (null (deiconify-frame frame)))
    (is (eq :enabled (frame-state frame)))))

(test ledger.genera-names.relayout
  "A frame is laid out again in the same size, with the panes of the layout."
  (with-ledger-frame (frame 'genera-names-frame)
    (let ((sheet (frame-top-level-sheet frame)))
      (flet ((size () (multiple-value-list (bounding-rectangle-size sheet))))
        (let ((old (size))
              (pane (find-pane-named frame 'defined)))
          (resize-sheet pane 5 5)
          (is (null (relayout-frame frame)))
          (is (equal old (size)))
          (is (< 5 (bounding-rectangle-height pane))))))))

(test ledger.genera-names.size-from-contents
  "The visible part of the pane grows to its contents and the margins."
  (with-ledger-frame (frame 'genera-names-frame)
    (setf (frame-current-layout frame) 'other)
    (let ((pane (find-pane-named frame 'scrolled)))
      (draw-rectangle* pane 20 30 320 280)
      (finish-output pane)
      (size-frame-from-contents pane)
      (is (equal '(330 290)
                 (multiple-value-list (bounding-rectangle-size (pane-viewport pane))))))))

(test ledger.genera-names.define-pane-type
  "The form that the definition returns makes the pane, which gets its name."
  (with-ledger-frame (frame 'genera-names-frame)
    (let ((pane (find-pane-named frame 'defined)))
      (is (not (null pane)))
      (is (typep (get-frame-pane frame 'defined) 'application-pane)))))

(test ledger.genera-names.menu-bar
  "A menu bar shows the items of its command table, also of a new one."
  (with-ledger-frame (frame 'genera-names-frame)
    (with-look-and-feel-realization ((frame-manager frame) frame)
      (let ((bar (make-pane 'menu-bar :command-table 'genera-names-frame
                                      :text-style (make-text-style :fix :bold :large))))
        (flet ((labels-of ()
                 (mapcar #'gadget-label
                         (remove-if-not (lambda (child) (typep child 'menu-button))
                                        (sheet-children bar)))))
          (is (equal '("Inner") (labels-of)))
          (is (every (lambda (child)
                       (eq (make-text-style :fix :bold :large) (pane-text-style child)))
                     (remove-if-not (lambda (child) (typep child 'menu-button))
                                    (sheet-children bar))))
          (setf (menu-bar-command-table bar) 'genera-names-inner)
          (is (equal '("Genera Names Inner") (labels-of))))))))

(test ledger.genera-names.command-menu-enabled
  "A disabled menu can not be opened, and its commands stay enabled."
  (with-ledger-frame (frame 'genera-names-frame)
    (let ((button (first (climi::menu-children frame))))
      (is (typep button 'climi::menu-button-submenu-pane))
      (is (gadget-active-p button))
      (setf (command-menu-enabled 'genera-names-inner frame) nil)
      (is (not (gadget-active-p button)))
      (is (command-enabled 'com-genera-names-inner frame))
      (setf (command-menu-enabled 'genera-names-inner frame) t)
      (is (gadget-active-p button)))))

(define-command (com-genera-names-event :command-table genera-names-frame)
    ((number 'integer))
  (push number *genera-name-events*))

(test ledger.genera-names.execute-command-in-frame
  "The command is the next that the frame reads."
  (with-ledger-frame (frame 'genera-names-frame)
    (let ((sheet (frame-top-level-sheet frame)))
      (execute-command-in-frame frame '(com-genera-names-event 4))
      (let ((event (event-peek sheet 'presentation-event)))
        (is (typep event 'presentation-event))
        (handle-event sheet event))
      (is (equal '(com-genera-names-event 4)
                 (read-frame-command frame :stream (frame-standard-input frame)))))))

(defclass genera-names-frame-manager (climi::standard-frame-manager) ())

(defmethod frame-manager-default-exit-boxes ((fm genera-names-frame-manager))
  '((:exit)))

(defmethod frame-manager-exit-box-labels ((fm genera-names-frame-manager) frame view)
  (declare (ignore frame view))
  '((:exit "Leave")))

(test ledger.genera-names.exit-boxes
  "A dialog asks the frame manager for its exit boxes and their labels."
  (with-ledger-frame (frame 'genera-names-frame)
    (let ((fm (make-instance 'genera-names-frame-manager
                             :port (port frame)
                             :dialog-view +textual-dialog-view+)))
      (climi::letf (((climi::%frame-manager frame) fm))
        (let ((dialog (make-instance 'climi::accept-values)))
          (is (equal '((:exit)) (climi::accept-values-exit-boxes dialog)))
          (is (eq +textual-dialog-view+ (stream-default-view dialog))))))))

(test ledger.genera-names.noise-and-results
  "A program can put noise strings and accept results in the input buffer."
  (with-ledger-frame (frame 'genera-names-frame)
    (let ((pane (find-pane-named frame 'scrolled)))
      (within-seconds (10)
        (block editing
          (with-input-editing (pane :initial-contents "xy")
            (is (equalp #(#\x #\y) (input-editor-buffer pane)))
            (let ((noise (make-noise-string :display-string "noise" :unique-id 1))
                  (result (make-accept-result :display-string "17" :object 17
                                              :type 'integer)))
              (setf (input-editor-buffer pane) (vector #\a noise result))
              (is (equalp (vector #\a noise result) (input-editor-buffer pane))))
            (return-from editing)))))))

(test ledger.genera-names.with-presentations-to-string
  "The text of presentations is returned and nothing reaches the stream."
  (with-ledger-frame (frame 'genera-names-frame)
    (let ((pane (find-pane-named frame 'scrolled)))
      (is (string= (format nil "abc5~%def")
                   (with-presentations-to-string (pane)
                     (write-string "abc" pane)
                     (present 5 'integer :stream pane)
                     (terpri pane)
                     (write-string "def" pane))))
      (is (null (climi::stream-current-text-output-record pane))))))
