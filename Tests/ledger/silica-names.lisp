(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.silica-names
  :in :mcclim.ledger)

(test ledger.silica-package
  "A name that another package exports is the same symbol, and no name is without a meaning."
  (is (eq (find-package "CLIM-SILICA") (find-package "SILICA")))
  (do-external-symbols (symbol "SILICA")
    (is (or (fboundp symbol) (boundp symbol) (find-class symbol nil))
        "~S means nothing" symbol)
    (dolist (package '("CLIM" "CLIM-SYS" "CLIM-EXTENSIONS" "CLIM-BACKEND"))
      (multiple-value-bind (other status) (find-symbol (symbol-name symbol) package)
        (is (or (not (eq status :external)) (eq symbol other))
            "~S is another symbol than ~S" symbol other)))))

(defvar *painted-texts* nil)

(defmethod medium-draw-text* :before
    ((medium clim-null:null-medium) string x y start end align-x align-y
     toward-x toward-y transform-glyphs)
  (declare (ignore x y align-x align-y toward-x toward-y transform-glyphs))
  (when *painted-texts*
    (push (subseq (string string) start end) (rest *painted-texts*))))

(define-application-frame output-history-frame ()
  ()
  (:menu-bar nil)
  (:panes (output :application :width :compute :height :compute :scroll-bars nil))
  (:layouts (default (vertically () output))))

(defun recorded-words (record)
  (let ((words '()))
    (labels ((visit (record)
               (if (typep record 'text-displayed-output-record)
                   (push (text-displayed-output-record-string record) words)
                   (map-over-output-records #'visit record))))
      (visit record))
    (reverse words)))

(test ledger.set-output-history
  "Output goes to the new history, and the old one keeps what it has."
  (with-ledger-frame (frame 'output-history-frame)
    (let* ((stream (find-pane-named frame 'output))
           (old (stream-output-history stream))
           (new (make-instance 'climi::standard-tree-output-history)))
      (write-string "old" stream)
      (is (eq new (setf (stream-output-history stream) new)))
      (is (eq new (stream-output-history stream)))
      (is (eq new (stream-current-output-record stream)))
      (is (eq stream (climi::output-history-stream new)))
      (write-string "new" stream)
      (finish-output stream)
      (is (equal '("old") (recorded-words old)))
      (is (equal '("new") (recorded-words new)))
      (let ((encapsulating (make-instance 'standard-encapsulating-stream :stream stream)))
        (setf (stream-output-history encapsulating) old)
        (is (eq old (stream-output-history stream))))
      (is (equal '("old") (recorded-words (stream-output-history stream))))
      (signals type-error
        (setf (stream-output-history stream)
              (make-instance 'standard-sequence-output-record))))))

(test ledger.set-output-history.painted
  "The pane is painted when it gets another history, and not when it gets the same."
  (with-ledger-frame (frame 'output-history-frame)
    (let* ((stream (find-pane-named frame 'output))
           (old (stream-output-history stream))
           (new (make-instance 'climi::standard-tree-output-history)))
      (write-string "old" stream)
      (setf (stream-output-history stream) new)
      (flet ((texts (history)
               (let ((*painted-texts* (list :painted)))
                 (setf (stream-output-history stream) history)
                 (reverse (rest *painted-texts*)))))
        (is (equal '() (texts new)))
        (is (equal '("old") (remove-duplicates (texts old) :test #'equal)))
        (is (equal '() (texts old)))))))

(defun recorded-text-styles (stream)
  "The words in the history of STREAM and the size of the text style of each."
  (let ((words '()))
    (labels ((visit (record)
               (if (typep record 'text-displayed-output-record)
                   (loop for chunk across (climi::text-output-record-chunks record)
                         for style = (climi::graphics-state-text-style chunk)
                         do (push (list (slot-value chunk 'climi::string)
                                        (text-style-size style))
                                  words))
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history stream)))
    (reverse words)))

(test ledger.set-stream-text-style
  "Later output of every thread has the new text style, unless the program chose another."
  (with-ledger-frame (frame 'output-history-frame)
    (let ((stream (find-pane-named frame 'output)))
      (flet ((set-size (size)
               (setf (pane-text-style stream) (make-text-style :fix :roman size)))
             (line (word)
               (write-line word stream)
               (finish-output stream)))
        (set-size 10)
        (line "ten")
        (call-in-own-process (lambda () (set-size 20) (line "twenty")))
        (line "frame-twenty")
        (with-text-style (stream (make-text-style :fix :roman 7))
          (call-in-own-process (lambda () (set-size 30)))
          (line "seven"))
        (line "thirty")
        (call-in-own-process (lambda () (line "other-thirty")))
        (is (equal '(("ten" 10) ("twenty" 20) ("frame-twenty" 20) ("seven" 7)
                     ("thirty" 30) ("other-thirty" 30))
                   (recorded-text-styles stream)))))))

(test ledger.set-output-history.other-thread
  "Output of every thread goes to a history that another thread has set."
  (with-ledger-frame (frame 'output-history-frame)
    (let ((stream (find-pane-named frame 'output))
          (new (make-instance 'climi::standard-tree-output-history)))
      (write-string "old" stream)
      (finish-output stream)
      (call-in-own-process (lambda () (setf (stream-output-history stream) new)))
      (write-string "new" stream)
      (finish-output stream)
      (call-in-own-process (lambda () (write-string "other" stream) (finish-output stream)))
      (is (equal '("new" "other") (recorded-words new))))))

(test ledger.gadget-setters.arguments
  "A text style can be a list, as in code for other CLIMs."
  (let ((button (make-instance 'push-button :label "a")))
    (setf (pane-text-style button) '(:fix :roman 10))
    (is (eql 10 (text-style-size (pane-text-style button))))
    (signals error (setf (pane-text-style button) '(:fix)))
    (is (eql 10 (text-style-size (pane-text-style button)))))
  (is (silica:gadget-editable-p (make-instance 'text-field)))
  (is (not (silica:gadget-editable-p (make-instance 'text-field :editable-p nil)))))

(define-application-frame focus-frame ()
  ((calls :initform '() :accessor focus-calls))
  (:menu-bar nil)
  (:panes (first :text-field :id 'first :focus-in-callback '(note-focus-call :in)
                             :focus-out-callback '(note-focus-call :out))
          (second :text-field :id 'second :focus-in-callback 'note-focus-call
                              :focus-out-callback 'fail-in-callback)
          (silent :text-field :id 'silent))
  (:layouts (default (vertically () first second silent))))

(defun note-focus-call (gadget &rest arguments)
  (push (list* (gadget-id gadget) (clim-sys:current-process) arguments)
        (focus-calls (pane-frame gadget))))

(defun fail-in-callback (gadget)
  (error "The callback of ~A" (gadget-id gadget)))

(defun handled-focus-calls (frame)
  "Handle the events of FRAME and return the calls since the last time."
  (loop with sheet = (frame-top-level-sheet frame)
        for event = (event-read-no-hang sheet)
        while event
        do (handler-case (handle-event (event-sheet event) event)
             (error () (push :error (focus-calls frame)))))
  (shiftf (focus-calls frame) '()))

(test ledger.focus-callbacks
  "The callbacks of a shown gadget hear of the focus in the process of the frame."
  (with-ledger-frame (frame 'focus-frame)
    (let ((process (clim-sys:current-process))
          (first (find-pane-named frame 'first))
          (second (find-pane-named frame 'second))
          (silent (find-pane-named frame 'silent)))
      (is (typep first 'silica:focus-gadget))
      (handled-focus-calls frame)
      (flet ((change (gadget state)
               (climi::note-input-focus-changed gadget state)))
        (change first t)
        (is (null (focus-calls frame)))
        (is (equal `((first ,process :in)) (handled-focus-calls frame)))
        (call-in-own-process (lambda () (change first nil) (change second t)))
        (is (equal `((second ,process) (first ,process :out)) (handled-focus-calls frame)))
        (change second nil)
        (change first t)
        (is (equal `((first ,process :in) :error) (handled-focus-calls frame)))
        (change silent t)
        (change silent nil)
        (is (null (handled-focus-calls frame)))
        (change first nil)
        (sheet-disown-child (sheet-parent first) first)
        (change first t)
        (is (null (handled-focus-calls frame)))))))

(defclass watched-pane (basic-pane)
  ((notes :initform '() :accessor watched-notes)))

(defmethod note-sheet-gain-focus ((pane watched-pane))
  (push :gain (watched-notes pane)))

(defmethod note-sheet-lose-focus ((pane watched-pane))
  (push :lose (watched-notes pane)))

(define-application-frame watched-frame ()
  ()
  (:menu-bar nil)
  (:panes (watched (make-pane 'watched-pane)) (field :text-field))
  (:layouts (default (vertically () watched field))))

(defun give-roles (sheet port)
  (setf (port-keyboard-input-focus port) sheet
        (pointer-sheet (port-pointer port)) sheet))

(defun roles (port)
  (list (climi::port-focused-sheet port) (pointer-sheet (port-pointer port))))

(test ledger.focus-of-closed-window
  "A port forgets the sheets of a window when it is closed, and only then."
  (with-ledger-frame (frame 'watched-frame)
    (let* ((port (port frame))
           (pane (find-pane-named frame 'watched))
           (kept (list pane pane)))
      (give-roles pane port)
      (is (equal kept (roles port)))
      (disable-frame frame)
      (is (equal kept (roles port)))
      (enable-frame frame)
      (is (equal kept (roles port)))
      (shrink-frame frame)
      (is (equal kept (roles port)))
      (enable-frame frame)
      (is (equal kept (roles port)))
      (setf (watched-notes pane) '())
      (disown-frame (frame-manager frame) frame)
      (is (equal '(nil nil) (roles port)))
      (setf (port-keyboard-input-focus port) pane)
      (is (equal '(nil nil) (roles port)))
      (is (null (watched-notes pane)))
      (adopt-frame (find-frame-manager :port port) frame))))

(test ledger.closed-frame-is-collected
  "A frame that had the keyboard and the pointer when it was closed is garbage."
  (let ((port (find-port :server-path '(:null)))
        (pointer nil))
    (unwind-protect
         (progn
           (call-in-own-process
            (lambda ()
              (let ((frame (make-application-frame
                            'watched-frame :frame-manager (find-frame-manager :port port))))
                (enable-frame frame)
                (give-roles (find-pane-named frame 'field) port)
                (setf pointer (sb-ext:make-weak-pointer frame))
                (destroy-frame frame)
                nil)))
           (is (eql 0 (count-after-collection (list pointer)))))
      (destroy-port port))))

(test ledger.graph-lets-go-of-its-objects
  "With :STORE-OBJECTS NIL a graph that is still there does not keep the objects of the program."
  (dolist (store '(t nil))
    (let ((pointers '()) (graph nil))
      (call-in-own-process
       (lambda ()
         (with-output-to-drawing-stream (stream :raster :pattern :width 300 :height 100)
           (let* ((leaves (list (list 1) (list 2))) (root (list 0)))
             (setf pointers (mapcar #'sb-ext:make-weak-pointer (cons root leaves))
                   graph (format-graph-from-root
                          root (lambda (node stream) (princ (first node) stream))
                          (lambda (node) (if (eq node root) (cons root leaves) (list root)))
                          :stream stream :merge-duplicates t :store-objects store))))
         nil))
      (if store
          (sb-ext:gc :full t)
          (is (eql 0 (count-after-collection pointers))))
      (is (typep graph 'graph-output-record))
      (is (equal (if store '((0) (1) (2)) '(nil nil nil))
                 (mapcar #'sb-ext:weak-pointer-value pointers))))))

(test ledger.arcs-of-merged-nodes
  "Both arcs to a merged node get the object that came first, as on Genera."
  (let ((copies 0) (arcs '()))
    (with-output-to-drawing-stream (stream :raster :pattern :width 300 :height 100)
      (format-graph-from-root
       '(:a 0) (lambda (node stream) (princ (first node) stream))
       (lambda (node)
         (mapcar (lambda (name) (list name (incf copies)))
                 (rest (assoc (first node) '((:a :b :c) (:b :d) (:c :d))))))
       :stream stream :merge-duplicates t :key #'first
       :arc-drawer (lambda (stream from to x1 y1 x2 y2)
                     (push (list from to) arcs)
                     (draw-line* stream x1 y1 x2 y2))))
    (is (null (set-exclusive-or '(((:a 0) (:b 1)) ((:b 1) (:d 3)) ((:a 0) (:c 2)) ((:c 2) (:d 3)))
                                arcs :test #'equal)))
    (is (= 4 (length arcs)))))

(test ledger.arc-nodes-outside-of-an-arc-drawer
  (signals error (clime:graph-arc-nodes))
  (handler-case (graph-node-object '(1 2))
    (error (condition)
      (is (search "An arc drawer gets the objects" (princ-to-string condition))))
    (:no-error (object) (fail "The object of a list is ~S" object))))

(test ledger.clipping-record-lets-go-of-its-stream
  "A program that keeps the record of a clipping region does not keep the window."
  (let ((pointer nil) (record nil))
    (call-in-own-process
     (lambda ()
       (with-output-to-drawing-stream (stream :raster :pattern :width 40 :height 40)
         (setf pointer (sb-ext:make-weak-pointer stream))
         (with-output-to-output-record (stream)
           (with-drawing-options (stream :clipping-region (make-rectangle* 10 10 20 20))
             (draw-rectangle* stream 0 0 10 10)
             (setf record (stream-current-output-record stream))))
         (clear-output-record record))
       nil))
    (is (eql 0 (count-after-collection (list pointer))))
    (is (typep record 'climi::clipping-output-record))))

(test ledger.gadget-readers
  (is (eql 3 (silica:gadget-visible-items (make-instance 'list-pane :visible-items 3))))
  (is (null (silica:gadget-visible-items (make-instance 'list-pane))))
  (let ((editor (make-instance 'text-editor :ncolumns 30 :nlines 4)))
    (is (eql 30 (silica:gadget-columns editor)))
    (is (eql 4 (silica:gadget-lines editor))))
  (is (eq :left (silica:gadget-alignment (make-instance 'push-button :align-x :left))))
  (loop for (mode value . selected) in '((:one-of 2 nil t nil) (:exclusive 2 nil t nil)
                                         (:some-of (1 3) t nil t)
                                         (:nonexclusive (1 3) t nil t) (:some-of () nil nil nil))
        for pane = (make-instance 'list-pane :mode mode :value value
                                             :items '("a" "bb" "ccc") :value-key #'length)
        do (is (equal selected
                      (mapcar (lambda (item) (silica:list-pane-selected-item-p pane item))
                              (list-pane-items pane))))))

(define-application-frame scroller-frame ()
  ()
  (:menu-bar nil)
  (:panes (output :application :scroll-bars nil :borders nil :width 100 :height 100))
  (:layouts (default (scrolling (:scroll-bars :vertical :width 100 :height 50) output))))

(test ledger.scroller-parts
  (with-ledger-frame (frame 'scroller-frame)
    (let* ((output (find-pane-named frame 'output))
           (viewport (pane-viewport output))
           (scroller (sheet-parent viewport)))
      (is (eq output (silica:pane-contents scroller)))
      (is (typep (silica:scroller-pane-vertical-scroll-bar scroller) 'scroll-bar))
      (is (null (silica:scroller-pane-horizontal-scroll-bar scroller)))
      (is (eq (stream-output-history output) (silica:viewport-contents-extent viewport)))
      (is (eq (frame-top-level-sheet frame) (silica:sheet-top-level-sheet output)))))
  (is (null (silica:sheet-top-level-sheet (make-instance 'silica:standard-sheet)))))

(defclass own-composite-pane (silica:composite-pane) ())
(defclass own-leaf-pane (silica:leaf-pane) ())

(test ledger.classes-to-build-on
  (let ((sheet (make-instance 'silica:standard-sheet))
        (composite (make-instance 'own-composite-pane))
        (leaves (loop repeat 2 collect (make-instance 'own-leaf-pane))))
    (dolist (leaf leaves)
      (sheet-adopt-child composite leaf)
      (is (sheet-enabled-p leaf)))
    (is (alexandria:set-equal leaves (sheet-children composite)))
    (sheet-adopt-child sheet composite)
    (is (eq sheet (sheet-parent composite)))
    (is (every #'panep (cons composite leaves)))
    (is (not (panep sheet)))))

(test ledger.frame-user-specified
  (flet ((given (&rest initargs)
           (let ((frame (apply #'make-instance 'scroller-frame initargs)))
             (list (silica:frame-user-specified-position-p frame)
                   (silica:frame-user-specified-size-p frame)))))
    (is (equal '(:unspecified :unspecified) (given)))
    (is (equal '(t :unspecified) (given :left 1 :top 2)))
    (is (equal '(:unspecified :unspecified) (given :left 1 :width 2)))
    (is (equal '(:unspecified t) (given :width 10 :height 20)))
    (is (equal '(t t) (given :left 1 :top 2 :right 11 :bottom 22)))
    (is (equal '(t nil) (given :user-specified-position-p t :width 10 :height 20
                               :user-specified-size-p nil)))))

(test ledger.invoke-callback-function
  (is (equal '(1 2) (silica:invoke-callback-function #'list 1 2)))
  (is (equal '(1 2 a) (silica:invoke-callback-function '(list a) 1 2))))

;;; Setters

(define-application-frame settings-frame ()
  ((columns :initarg :columns :reader settings-columns))
  (:menu-bar nil)
  (:panes (editor (make-pane :text-editor :ncolumns (settings-columns *application-frame*)
                                          :nlines 3))
          (output :application :scroll-bars nil :borders nil :width 200 :height 100))
  (:layouts (default (vertically () editor output))
            (other (horizontally () output editor))))

(defun wrapped-editor (frame)
  (climi::find-pane-of-type (find-pane-named frame 'editor) 'text-editor))

(defun editor-space (frame)
  (with-slots (climi::user-min-width climi::user-width climi::user-min-height)
      (find-pane-named frame 'editor)
    (list climi::user-min-width climi::user-width climi::user-min-height)))

(test ledger.set-gadget-columns.scroller
  "The scroller around a text editor gets the size for the new columns, and keeps it in another
layout."
  (let ((expected (with-ledger-frame (frame 'settings-frame :columns 30)
                    (editor-space frame))))
    (with-ledger-frame (frame 'settings-frame :columns 10)
      (is (not (equalp expected (editor-space frame))))
      (setf (silica:gadget-columns (wrapped-editor frame)) 30)
      (is (equalp expected (editor-space frame)))
      (let ((*application-frame* frame))
        (setf (frame-current-layout frame) 'other))
      (is (equalp expected (editor-space frame))))))

(test ledger.set-names
  (with-ledger-frame (frame 'settings-frame :columns 10)
    (let ((output (find-pane-named frame 'output)))
      (is (eq 'result (setf (pane-name output) 'result)))
      (is (eq output (find-pane-named frame 'result)))
      (is (null (find-pane-named frame 'output nil))))
    (let ((title (frame-pretty-name frame)))
      (is (eq 'renamed (setf (frame-name frame) 'renamed)))
      (is (eq 'renamed (frame-name frame)))
      (is (equal title (frame-pretty-name frame))))))

(test ledger.set-record-values
  (let ((cell (make-instance 'climi::standard-cell-output-record))
        (node (make-instance 'climi::standard-graph-node-output-record :object 1)))
    (setf (climi::cell-min-width cell) 30
          (climi::cell-min-height cell) 20
          (graph-node-object node) 2)
    (is (= 30 (climi::cell-min-width cell)))
    (is (= 20 (climi::cell-min-height cell)))
    (is (= 2 (graph-node-object node)))))

(test ledger.set-gadget-settings.wrong-values
  (with-ledger-frame (frame 'settings-frame :columns 10)
    (let ((*application-frame* frame))
      (signals type-error
        (setf (gadget-orientation (make-pane 'slider)) :diagonal))
      (signals type-error
        (setf (silica:gadget-alignment (make-pane 'push-button)) :top))
      (signals type-error
        (setf (gadget-indicator-type (make-pane 'toggle-button)) :none)))))

(define-application-frame exchange-frame ()
  ()
  (:menu-bar nil)
  (:panes (first :application :scroll-bars nil :borders nil :width 200 :height 300)
          (second :application :scroll-bars nil :borders nil :width 90 :height 400
                               :display-time t :display-function 'display-exchanged)
          (each-time :application :scroll-bars nil :borders nil :width 90 :height 90
                                  :display-function 'display-exchanged)
          (prompt :interactor :scroll-bars nil :borders nil :width 100 :height 40))
  (:layouts (default (vertically ()
                       (scrolling (:scroll-bars t :width 100 :height 50) first)
                       prompt))))

(defun display-exchanged (frame stream)
  (assert (eq frame *application-frame*))
  (write-string "displayed" stream))

(defun history-text (stream)
  (let ((texts '()))
    (labels ((visit (record)
               (if (typep record 'text-displayed-output-record)
                   (push (text-displayed-output-record-string record) texts)
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history stream)))
    (format nil "~{~A~}" (reverse texts))))

(test ledger.set-scroller-contents
  (with-ledger-frame (frame 'exchange-frame)
    (let* ((first (find-pane-named frame 'first))
           (second (cdr (assoc 'second (climi::frame-panes-for-layout frame))))
           (prompt (find-pane-named frame 'prompt))
           (scroller (pane-scroller first)))
      (is (eq first (frame-standard-output frame)))
      (is (eq second (setf (silica:pane-contents scroller) second)))
      (is (eq second (silica:pane-contents scroller)))
      (is (null (sheet-parent first)))
      (is (sheet-grafted-p second))
      (is (equal "displayed" (history-text second)))
      (is (stream-drawing-p second))
      (write-string "while away" first)
      (finish-output first)
      (is (eq second (find-pane-named frame 'second)))
      (is (equal (list second prompt) (frame-current-panes frame)))
      (is (eq second (frame-standard-output frame)))
      (is (eq prompt (frame-standard-input frame)))
      (is (eq second (gadget-client (silica:scroller-pane-vertical-scroll-bar scroller))))
      (signals climi::sheet-already-has-parent
        (setf (silica:pane-contents scroller) prompt))
      (signals type-error
        (setf (silica:pane-contents scroller) nil))
      (is (eq second (silica:pane-contents scroller)))
      (setf (silica:pane-contents scroller) first)
      (is (eq first (frame-standard-output frame)))
      (is (equal "while away" (history-text first)))
      (is (stream-drawing-p first))
      (is (not (stream-drawing-p second)))
      (let ((other (make-string-output-stream)))
        (setf (frame-standard-output frame) other
              (silica:pane-contents scroller) second)
        (is (eq second (frame-standard-output frame)))))))

(test ledger.set-scroller-contents.displayed-by-the-command-loop
  "Such a pane does not open empty, and keeps its output until the command loop displays it."
  (with-ledger-frame (frame 'exchange-frame)
    (let* ((first (find-pane-named frame 'first))
           (pane (cdr (assoc 'each-time (climi::frame-panes-for-layout frame))))
           (scroller (pane-scroller first)))
      (setf (silica:pane-contents scroller) pane)
      (is (equal "displayed" (history-text pane)))
      (setf (silica:pane-contents scroller) first)
      (write-string " while away" pane)
      (setf (silica:pane-contents scroller) pane)
      (is (equal "displayed while away" (history-text pane)))
      (redisplay-frame-panes frame)
      (is (equal "displayed" (history-text pane))))))

(test ledger.set-scroller-contents.other-streams-stay
  "A stream that the program gave the frame stays when unnamed panes are exchanged."
  (with-ledger-frame (frame 'exchange-frame)
    (let* ((first (find-pane-named frame 'first))
           (scroller (pane-scroller first))
           (*application-frame* frame)
           (other (make-string-output-stream)))
      (with-look-and-feel-realization ((frame-manager frame) frame)
        (setf (silica:pane-contents scroller) (make-pane 'push-button :label "a")
              (frame-standard-output frame) other
              (silica:pane-contents scroller) (make-pane 'push-button :label "b"))
        (is (eq other (frame-standard-output frame)))))))

(test ledger.sheet-cursor
  (let ((pane (make-instance 'own-leaf-pane)))
    (is (null (silica:sheet-cursor pane)))
    (is (eq :move (setf (silica:sheet-cursor pane) :move)))
    (is (eq :move (sheet-pointer-cursor pane))))
  (with-ledger-frame (frame 'scroller-frame)
    (let ((output (find-pane-named frame 'output)))
      (setf (silica:sheet-cursor output) :busy)
      (is (eq :busy (sheet-pointer-cursor output)))
      (is (eq :busy (silica:sheet-cursor output))))))

(test ledger.window-label
  (let ((port (find-port :server-path '(:null)))
        (clim-sys:*multiprocessing-p* nil))
    (unwind-protect
         (dolist (label '("before" nil))
           (let ((window (open-window-stream :port port :label label)))
             (is (equal (or label "McCLIM Window") (window-label window)))
             (is (equal "after" (setf (window-label window) "after")))
             (is (equal "after" (window-label window)))
             (is (equal "after" (frame-pretty-name (pane-frame window))))
             (is (equal "after" (sheet-pretty-name (silica:sheet-top-level-sheet window))))
             (destroy-frame (pane-frame window))))
      (destroy-port port)))
  (with-ledger-frame (frame 'scroller-frame)
    (let ((output (find-pane-named frame 'output))
          (top (frame-top-level-sheet frame)))
      (is (null (window-label output)))
      (is (equal "a" (setf (window-label output) "a")))
      (is (null (window-label output)))
      (is (equal (frame-pretty-name frame) (window-label top)))
      (setf (window-label top) "title")
      (is (equal "title" (frame-pretty-name frame))))))

(test ledger.set-history-element
  (let ((element (make-presentation-history-element :object 1 :type 'integer)))
    (setf (presentation-history-element-object element) "a"
          (presentation-history-element-type element) 'string)
    (is (equal "a" (presentation-history-element-object element)))
    (is (eq 'string (presentation-history-element-type element)))))

(test ledger.set-pointer-coordinates
  "Each setter moves the pointer in one direction and keeps the other coordinate."
  (let* ((port (find-port :server-path '(:null)))
         (pointer (make-instance 'placed-pointer :port port)))
    (find-graft :port port)
    (setf (pointer-place pointer) '(30 40))
    (unwind-protect
         (progn
           (is (= 30 (silica:pointer-x-position pointer)))
           (is (= 40 (silica:pointer-y-position pointer)))
           (is (= 5 (setf (silica:pointer-x-position pointer) 5)))
           (is (equal '(5 40) (mapcar #'round (pointer-place pointer))))
           (is (= 6 (setf (silica:pointer-y-position pointer) 6)))
           (is (equal '(5 6) (mapcar #'round (pointer-place pointer))))
           (is (= 7 (setf (silica:pointer-native-x-position pointer) 7)))
           (is (= 8 (setf (silica:pointer-native-y-position pointer) 8)))
           (is (= 7 (silica:pointer-native-x-position pointer)))
           (is (= 8 (silica:pointer-native-y-position pointer)))
           (is (equal '(7 8) (mapcar #'round (pointer-place pointer)))))
      (destroy-port port))))

(test ledger.set-primary-pointer
  (with-ledger-frame (frame 'scroller-frame)
    (let* ((output (find-pane-named frame 'output))
           (usual (port-pointer (port output)))
           (other (make-instance 'placed-pointer :port (port output))))
      (is (eq usual (stream-primary-pointer output)))
      (is (eq other (setf (stream-primary-pointer output) other)))
      (is (eq other (stream-primary-pointer output)))
      (setf (stream-primary-pointer output) nil)
      (is (eq usual (stream-primary-pointer output)))
      (signals type-error (setf (stream-primary-pointer output) 1)))))

(test ledger.sheet-grabbed-pointer-cursor
  (with-ledger-frame (frame 'scroller-frame)
    (let* ((output (find-pane-named frame 'output)) (port (port output)))
      (flet ((cursor () (climi::sheet-pointer-cursor-now port output)))
        (setf (sheet-pointer-cursor output) :move)
        (is (null (silica:sheet-grabbed-pointer-cursor output)))
        (is (eq :busy (setf (silica:sheet-grabbed-pointer-cursor output) :busy)))
        (is (eq :move (cursor)))
        (climi::letf (((climi::port-grabbed-sheet port) output))
          (is (eq :busy (cursor)))
          (setf (silica:sheet-grabbed-pointer-cursor output) nil)
          (is (eq :move (cursor))))))))

(test ledger.set-frame-state
  "The setter does what ENABLE-FRAME and the like do."
  (with-ledger-frame (frame 'scroller-frame)
    (let ((sheet (frame-top-level-sheet frame)))
      (is (eq :disabled (setf (frame-state frame) :disabled)))
      (is (eq :disabled (frame-state frame)))
      (is (not (sheet-enabled-p sheet)))
      (setf (frame-state frame) :enabled)
      (is (sheet-enabled-p sheet))
      (signals type-error (setf (frame-state frame) :open))
      (is (eq :enabled (frame-state frame)))
      (let ((manager (frame-manager frame)))
        (setf (frame-state frame) :disowned)
        (is (null (frame-manager frame)))
        (signals error (setf (frame-state frame) :enabled))
        (adopt-frame manager frame)))))

(test ledger.port-frame-managers
  (with-ledger-frame (frame 'scroller-frame)
    (let* ((port (port frame)) (manager (frame-manager frame))
           (other (silica:make-frame-manager port)))
      (is (equal (list manager other) (silica:port-frame-managers port)))
      (setf (silica:port-frame-managers port) (list other manager))
      (is (eq other (find-frame-manager :port port)))
      (signals error (setf (silica:port-frame-managers port) (list other)))
      (setf (silica:port-frame-managers port) (list manager))
      (is (equal (list manager) (silica:port-frame-managers port))))))
