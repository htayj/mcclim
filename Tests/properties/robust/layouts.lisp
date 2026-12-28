;;; The named panes of a frame when its layout changes

(cl:in-package #:clim-properties)

(defvar *kept-displays* 0)

(defvar *kept-focus-calls* '())

(defun kept-display-once (frame pane)
  (declare (ignore frame))
  (incf *kept-displays*)
  (format pane "displayed~%"))

(defun kept-display-rows (frame pane)
  (declare (ignore frame))
  (dotimes (row 4)
    (updating-output (pane :unique-id row :cache-value row)
      (format pane "row ~D~%" row))))

(defun kept-note-focus (state)
  (lambda (gadget)
    (declare (ignore gadget))
    (push state *kept-focus-calls*)))

(defclass refusing-pane (climi::basic-pane) ())

(defmethod compose-space ((pane refusing-pane) &key width height)
  (declare (ignore width height))
  (error "This pane has no size"))

(define-application-frame kept-frame ()
  ((script :initform '() :accessor kept-script))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (talk :interactor :width 200 :min-width 200 :max-width 200
                :height 60 :min-height 60 :max-height 60)
          (out :application :width 200 :min-width 200 :max-width 200
                :height 60 :min-height 60 :max-height 60 :display-time nil :end-of-line-action :allow)
          (once :application :width 200 :min-width 200 :max-width 200
                :height 40 :min-height 40 :max-height 40 :display-time t
                             :display-function 'kept-display-once)
          (rows :application :width 200 :min-width 200 :max-width 200
                :height 60 :min-height 60 :max-height 60 :incremental-redisplay t
                             :display-time :command-loop :display-function 'kept-display-rows)
          (field (make-pane 'text-field :value "first" :focus-in-callback (kept-note-focus :in)
                                        :focus-out-callback (kept-note-focus :out)))
          (editor (make-pane 'text-editor :value "first" :ncolumns 20 :nlines 3)))
  (:layouts (all (vertically () talk out once rows field editor))
            (turned (vertically () field rows (horizontally () out talk)))
            (few (vertically () talk editor))
            (broken (vertically () editor out (error "This layout cannot be made")))
            (refused (vertically () editor out (make-pane 'refusing-pane)))))

(defparameter *kept-layouts*
  '((all talk out once rows field editor) (turned field rows out talk) (few talk editor)))

(defmethod read-frame-command ((frame kept-frame) &key stream)
  (declare (ignore stream))
  (alexandria:if-let ((step (pop (kept-script frame))))
    (progn (funcall step frame) nil)
    (frame-exit frame)))

(defun kept-panes (frame)
  "The streams and the gadgets of FRAME by name, while its layout shows all of them."
  (loop for name in (rest (first *kept-layouts*))
        collect (cons name (or (climi::find-pane-of-type (find-pane-named frame name) 'clim-stream-pane)
                               (find-pane-named frame name)))))

(defun kept-pane (panes name)
  (cdr (assoc name panes)))

(defun kept-shown-p (frame name)
  (member name (rest (assoc (frame-current-layout frame) *kept-layouts*))))

(defun kept-call-with-frames (count function)
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let ((*kept-displays* 0)
           (*kept-focus-calls* '())
           (frames (loop repeat count
                         collect (make-application-frame
                                  'kept-frame :frame-manager (find-frame-manager :port port)))))
       (unwind-protect (apply function frames)
         (mapc #'layout-disown frames))))))

(defun kept-change-layout (frame layout)
  (let ((*application-frame* frame))
    (setf (frame-current-layout frame) layout)
    (redisplay-frame-panes frame)))

(defun kept-fail-to-change-layout (frame layout)
  "Try to show LAYOUT, which is an error, and check that FRAME shows what it showed."
  (let ((before (frame-current-layout frame))
        (window (multiple-value-list (bounding-rectangle-size (frame-top-level-sheet frame)))))
    (holds (handler-case (progn (kept-change-layout frame layout) nil)
             (error () t)))
    (holds (eq before (frame-current-layout frame)))
    (holds (equalp window (multiple-value-list
                           (bounding-rectangle-size (frame-top-level-sheet frame)))))))

(defun kept-scroll-position (pane)
  (multiple-value-list (bounding-rectangle-position (pane-viewport-region pane))))

(defun kept-write (pane what)
  (ecase what
    (:lines (format pane "one~%two~%"))
    (:part (write-string "part" pane))
    (:line (draw-line* pane 5 5 40 30))
    (:styled (with-text-style (pane (make-text-style :fix :bold 18))
               (format pane "bold~%")))
    (:bordered (surrounding-output-with-border (pane)
                 (write-string "in a border" pane))
     (terpri pane))
    (:presentation (with-output-as-presentation (pane 3 'integer)
                     (princ 3 pane)))
    (:table (formatting-table (pane)
              (dotimes (row 2)
                (formatting-row (pane)
                  (dotimes (column 2)
                    (formatting-cell (pane) (princ (+ row column) pane)))))))
    (:clear (window-clear pane))
    (:top (scroll-extent pane 0 0)))
  (force-output pane))

(defun kept-records (pane)
  "The records and the cursor of PANE."
  (let ((records '()))
    (labels ((visit (record)
               (if (typep record 'displayed-output-record)
                   (push (cons (class-name (class-of record))
                               (multiple-value-list (bounding-rectangle* record)))
                         records)
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history pane)))
    (list (multiple-value-list (stream-cursor-position pane)) (reverse records))))

(define-generator gen-kept-output () #'keywordp
  (gen-member :lines :part :line :styled :bordered :presentation :table :clear :top))

(define-generator gen-kept-operation () (constantly t)
  (frequency
   (4 (tuple :layout (gen-member 'all 'turned 'few)))
   (2 (tuple :layout-and-scroll (gen-member 'all 'turned) (gen-member -30 7 30)))
   (2 (tuple :failing-layout (gen-member 'broken 'refused 'unknown)))
   (4 (tuple :write (gen-kept-output)))
   (2 (tuple :value (gen-member 'field 'editor) (gen-member "" "second" "third value")))
   (1 (tuple :widen (gen-member 'out 'editor) (gen-member 90 250)))))

(defun kept-perform (operation frame panes)
  (destructuring-bind (kind argument &optional value) operation
    (ecase kind
      (:layout (kept-change-layout frame argument))
      (:failing-layout (kept-fail-to-change-layout frame argument))
      (:layout-and-scroll (kept-change-layout frame argument)
       (let ((out (kept-pane panes 'out)))
         (scroll-extent out 0 (max 0 (+ value (second (kept-scroll-position out)))))))
      (:write (kept-write (kept-pane panes 'out) argument))
      (:value (setf (gadget-value (kept-pane panes argument)) value))
      (:widen (change-space-requirements (kept-pane panes argument) :width value)))))

(defun kept-compare (panes others)
  (dolist (name '(out rows))
    (holds (equalp (kept-records (kept-pane others name)) (kept-records (kept-pane panes name)))
           "the output of ~A" name))
  (dolist (name '(field editor))
    (holds (equal (gadget-value (kept-pane others name)) (gadget-value (kept-pane panes name)))
           "the value of ~A" name)))

(defproperty layout.change.panes-are-kept
    ((operations (list (gen-kept-operation) :min-length 1 :max-length 8)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "A frame that changes its layout has the same panes with the same contents as one that does
not, also after output to a pane that is not in the layout."
  (kept-call-with-frames
   2
   (lambda (frame other)
     (mapc #'enable-frame (list frame other))
     (mapc #'redisplay-frame-panes (list frame other))
     (let* ((panes (kept-panes frame))
            (others (kept-panes other))
            (window (sheet-mirror (frame-top-level-sheet frame))))
       (dolist (operation operations)
         (classify (first operation))
         (kept-perform operation frame panes)
         (unless (member (first operation) '(:layout :layout-and-scroll :failing-layout))
           (kept-perform operation other others))
         (kept-compare panes others)
         (loop for (name . pane) in panes
               do (holds (eq (and (kept-shown-p frame name) t) (and (sheet-grafted-p pane) t))))
         (robust-check-differences window (robust-repaint-differences window)))
       (kept-change-layout frame 'all)
       (holds (equal panes (kept-panes frame)))
       (kept-compare panes others)))))

(defproperty layout.change.output-to-an-absent-pane-is-there-when-it-returns
    ((before (list (gen-kept-output) :max-length 2))
     (absent (list (gen-kept-output) :min-length 1 :max-length 4)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (kept-call-with-frames
   2
   (lambda (frame other)
     (mapc #'enable-frame (list frame other))
     (let ((out (kept-pane (kept-panes frame) 'out))
           (present (kept-pane (kept-panes other) 'out)))
       (dolist (what before)
         (kept-write out what)
         (kept-write present what))
       (kept-change-layout frame 'few)
       (dolist (what absent)
         (holds (handler-case (progn (kept-write out what) t)
                  (climi::sheet-is-not-grafted () nil))
                "the absent pane refuses ~S" what)
         (kept-write present what))
       (kept-change-layout frame 'all)
       (holds (equalp (second (kept-records present)) (second (kept-records out))))
       (holds (equalp (kept-scroll-position present) (kept-scroll-position out)))
       (let ((window (sheet-mirror (frame-top-level-sheet frame))))
         (robust-check-differences window (robust-repaint-differences window)))))))

(defproperty layout.change.text-cursor-stays-where-it-was
    ((x (gen-integer-in 0 100)) (y (gen-integer-in 0 100)) (absent (gen-member nil :part :lines))
     (layout (gen-member 'turned 'few)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (kept-call-with-frames
   1
   (lambda (frame)
     (enable-frame frame)
     (let ((out (kept-pane (kept-panes frame) 'out)))
       (flet ((place ()
                (multiple-value-list (stream-cursor-position out))))
         (stream-set-cursor-position out x y)
         (kept-change-layout frame layout)
         (holds (equalp (list x y) (place)))
         (when absent
           (kept-write out absent))
         (let ((after (place)))
           (kept-change-layout frame 'all)
           (holds (equalp after (place)))))))))

(defproperty layout.change.scrolled-pane-stays-where-it-was
    ((lines (gen-integer-in 0 40)) (amount (gen-integer-in 0 300))
     (layouts (list (gen-member 'turned 'few) :min-length 1 :max-length 3)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (kept-call-with-frames
   1
   (lambda (frame)
     (enable-frame frame)
     (let ((out (kept-pane (kept-panes frame) 'out)))
       (flet ((place ()
                (multiple-value-list (bounding-rectangle* (pane-viewport-region out)))))
         (dotimes (line lines)
           (format out "line ~D~%" line))
         (force-output out)
         (scroll-extent out 0 (min amount (max 0 (- (bounding-rectangle-height out)
                                                    (bounding-rectangle-height
                                                     (pane-viewport-region out))))))
         (let ((before (place)))
           (dolist (layout layouts)
             (kept-change-layout frame layout))
           (kept-change-layout frame 'all)
           (holds (equalp before (place)))))))))

(defproperty layout.change.size-options-go-back
    ((name (gen-member 'out 'editor)) (width (gen-member 90 250))
     (layout (gen-member 'turned 'few)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (kept-call-with-frames
   1
   (lambda (frame)
     (let* ((pane (kept-pane (kept-panes frame) name))
            (before (climi::pane-user-width pane)))
       (change-space-requirements pane :width width)
       (kept-change-layout frame layout)
       (kept-change-layout frame 'all)
       (holds (equal before (climi::pane-user-width pane)))))))

(defproperty layout.change.keyboard-stays-with-its-pane
    ((name (gen-member 'field 'editor 'talk))
     (layouts (list (gen-member 'all 'turned 'few) :min-length 1 :max-length 4)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "The pane with the keyboard keeps it as long as it is in the layout. Then the interactor
gets it, and the callbacks of the field are called only when it loses or receives it."
  (kept-call-with-frames
   1
   (lambda (frame)
     (let ((panes '()) (expected name))
       (flet ((focus ()
                (car (rassoc (port-keyboard-input-focus (port frame)) panes)))
              (settle ()
                (loop for event = (event-read-no-hang (frame-top-level-sheet frame))
                      while event do (handle-event (event-sheet event) event))))
         (setf (kept-script frame)
               (append
                (list (lambda (frame)
                        (setf panes (kept-panes frame))
                        (setf (port-keyboard-input-focus (port frame)) (kept-pane panes name))
                        (settle)
                        (setf *kept-focus-calls* '())))
                (loop for layout in layouts
                      collect (let ((layout layout))
                                (lambda (frame)
                                  (setf (frame-current-layout frame) layout)))
                      collect (let ((layout layout))
                                (lambda (frame)
                                  (settle)
                                  (unless (member expected (rest (assoc layout *kept-layouts*)))
                                    (setf expected 'talk))
                                  (holds (eq layout (frame-current-layout frame)))
                                  (holds (eq expected (focus))))))
                (list (lambda (frame)
                        (declare (ignore frame))
                        (unless (and (eq name 'field) (not (eq expected 'field)))
                          (holds (null *kept-focus-calls*)))))))
         (run-frame-top-level frame))))))

(defproperty layout.change.display-function-runs-when-its-pane-returns
    ((layouts (list (gen-member 'all 'turned 'few) :min-length 1 :max-length 5)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (kept-call-with-frames
   1
   (lambda (frame)
     (enable-frame frame)
     (redisplay-frame-panes frame)
     (let ((once (kept-pane (kept-panes frame) 'once)) (expected 1))
       (dolist (layout layouts)
         (when (and (eq layout 'all) (not (eq (frame-current-layout frame) 'all)))
           (incf expected))
         (kept-change-layout frame layout)
         (redisplay-frame-panes frame)
         (holds (= expected *kept-displays*))
         (holds (= 1 (length (second (kept-records once))))))))))

(defproperty layout.change.another-process-may-change-it
    ((layouts (list (gen-member 'all 'turned 'few) :min-length 1 :max-length 4)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "The frame waits in a command while a process with no application frame of its own changes
the layout."
  (kept-call-with-frames
   1
   (lambda (frame)
     (let ((panes '()) (steps 0))
       (setf (kept-script frame)
             (append
              (list (lambda (frame)
                      (setf panes (kept-panes frame))))
              (loop for layout in layouts
                    collect (let ((layout layout))
                              (lambda (frame)
                                (incf steps)
                                (holds (eq layout
                                           (join-own-process
                                            (start-own-process
                                             (lambda ()
                                               (setf (frame-current-layout frame) layout)))
                                            :timeout 10 :default "It waits")))
                                (loop for (name . pane) in panes
                                      do (holds (eq (and (kept-shown-p frame name) t)
                                                    (and (sheet-grafted-p pane) t)))))))))
       (run-frame-top-level frame)
       (holds (= steps (length layouts)))))))

(defproperty layout.change.failed-change-changes-nothing
    ((name (gen-member 'field 'editor 'talk)) (width (gen-member 90 250))
     (layouts (list (gen-member 'broken 'refused 'unknown) :min-length 1 :max-length 3)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "In a running frame the sizes that the program set, the keyboard and the panes stay, no pane
is displayed again, and the commands that follow are run."
  (kept-call-with-frames
   1
   (lambda (frame)
     (let ((steps 0))
       (setf (kept-script frame)
             (list (lambda (frame)
                     (let* ((panes (kept-panes frame)) (out (kept-pane panes 'out)))
                       (setf (port-keyboard-input-focus (port frame)) (kept-pane panes name))
                       (change-space-requirements out :width width)
                       (let ((displays *kept-displays*))
                         (dolist (layout layouts)
                           (kept-fail-to-change-layout frame layout)
                           (redisplay-frame-panes frame)
                           (incf steps))
                         (holds (= displays *kept-displays*)))
                       (holds (equal panes (kept-panes frame)))
                       (holds (eql width (climi::pane-user-width out)))
                       (holds (eq (kept-pane panes name)
                                  (port-keyboard-input-focus (port frame))))))
                   (lambda (frame)
                     (holds (eq 'all (frame-current-layout frame)))
                     (incf steps))))
       (run-frame-top-level frame)
       (holds (= steps (1+ (length layouts))))))))

(define-regression layout.change.failed-change-changes-nothing.pin-1
  layout.change.failed-change-changes-nothing field 250 (broken refused unknown))

(define-regression layout.change.panes-are-kept.failing-layouts
  layout.change.panes-are-kept
  ((:write :lines) (:failing-layout refused) (:layout few) (:write :table)
   (:failing-layout broken) (:layout turned)))

(define-planted-defect layout.failed-change-leaves-no-panes
    (:suite :mcclim.properties.layout :function climi::call-with-way-back)
  (lambda (frame layout function undo)
    (declare (ignore frame layout undo))
    (funcall function)))

(define-planted-defect layout.failed-change-resets-sizes
    (:suite :mcclim.properties.layout :function climi::pane-settings-keeper)
  (lambda (frame)
    (declare (ignore frame))
    (constantly nil)))

(define-regression layout.change.another-process-may-change-it.pin-1
  layout.change.another-process-may-change-it (turned few all))

(define-regression layout.change.another-process-may-change-it.same-layout
  layout.change.another-process-may-change-it (all))

(define-regression layout.change.panes-are-kept.absent-output
  layout.change.panes-are-kept
  ((:layout few) (:write :lines) (:write :bordered) (:write :table) (:layout turned)
   (:write :lines)))

(define-regression layout.change.panes-are-kept.part-of-a-line
  layout.change.panes-are-kept ((:write :part) (:layout turned) (:write :part)))

(define-regression layout.change.panes-are-kept.scrolled-at-once
  layout.change.panes-are-kept
  ((:write :lines) (:write :table) (:write :lines) (:write :styled) (:layout few)
   (:layout-and-scroll all -30) (:layout-and-scroll turned 7)))

(define-regression layout.change.panes-are-kept.values
  layout.change.panes-are-kept
  ((:value field "second") (:layout few) (:value field "third value") (:value editor "second")))

(define-regression layout.change.scrolled-pane-stays-where-it-was.pin-1
  layout.change.scrolled-pane-stays-where-it-was 30 40 (few))

(define-regression layout.change.size-options-go-back.pin-1
  layout.change.size-options-go-back out 250 turned)

(define-regression layout.change.keyboard-stays-with-its-pane.pin-1
  layout.change.keyboard-stays-with-its-pane field (turned all))

(define-regression layout.change.keyboard-stays-with-its-pane.pin-2
  layout.change.keyboard-stays-with-its-pane field (few all))

(define-regression layout.change.display-function-runs-when-its-pane-returns.pin-1
  layout.change.display-function-runs-when-its-pane-returns (few all))

(define-regression layout.change.output-to-an-absent-pane-is-there-when-it-returns.pin-1
  layout.change.output-to-an-absent-pane-is-there-when-it-returns (:lines) (:lines :table))

(define-regression layout.change.output-to-an-absent-pane-is-there-when-it-returns.scrolled
  layout.change.output-to-an-absent-pane-is-there-when-it-returns
  (:lines) (:lines :lines :lines :lines))

(define-regression layout.change.output-to-an-absent-pane-is-there-when-it-returns.scrolled-back
  layout.change.output-to-an-absent-pane-is-there-when-it-returns
  (:table :styled :lines :lines) (:top))

(define-regression layout.change.text-cursor-stays-where-it-was.pin-1
  layout.change.text-cursor-stays-where-it-was 20 30 nil turned)

(define-regression layout.change.text-cursor-stays-where-it-was.pin-2
  layout.change.text-cursor-stays-where-it-was 0 40 :lines few)

(define-planted-defect layout.every-layout-gets-new-panes
    (:suite :mcclim.properties.layout :function climi::disown-frame-panes)
  (lambda (manager frame)
    (call-original manager frame)
    (setf (climi::frame-panes-for-layout frame) nil)))

(define-planted-defect layout.absent-panes-have-no-port
    (:suite :mcclim.properties.layout :method (climi::sheet-medium-port (climi::basic-pane)))
  (lambda (pane)
    (port pane)))

(define-planted-defect layout.returning-panes-lose-their-cursor
    (:suite :mcclim.properties.layout :method (note-sheet-grafted :around (clim-stream-pane)))
  (lambda (pane)
    (call-original pane)
    (climi::reset-stream-cursor pane (stream-text-cursor pane))))

(define-planted-defect layout.interactor-takes-the-keyboard
    (:suite :mcclim.properties.layout :function climi::frame-focused-sheet)
  (lambda (frame)
    (declare (ignore frame))
    nil))

(define-planted-defect layout.changed-sizes-stay
    (:suite :mcclim.properties.layout
     :method (climi::note-pane-in-new-layout :after (climi::space-requirement-options-mixin)))
  (lambda (pane)
    (declare (ignore pane))))

(define-planted-defect layout.returning-panes-are-not-displayed
    (:suite :mcclim.properties.layout
     :method (climi::note-pane-in-new-layout :after (clim-stream-pane)))
  (lambda (pane)
    (declare (ignore pane))))

(define-planted-defect layout.absent-panes-do-not-scroll
    (:suite :mcclim.properties.layout
     :method (scroll-extent :around (climi::standard-output-recording-stream t t)))
  (lambda (pane x y)
    (when (stream-drawing-p pane)
      (call-original pane x y))))

;;; The keyboard through the text cursor

(defproperty layout.change.cursor-focus-moves-the-keyboard
    ((changes (list (tuple (gen-member 'talk 'out 'rows) (gen-boolean))
                    :min-length 1 :max-length 5)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (kept-call-with-frames
   1
   (lambda (frame)
     (enable-frame frame)
     (let* ((panes (kept-panes frame)) (port (port frame))
            (expected (port-keyboard-input-focus port)))
       (loop for (name focusp) in changes
             for pane = (kept-pane panes name)
             for cursor = (stream-text-cursor pane)
             do (cond (focusp (setf expected pane))
                      ((eq pane expected) (setf expected (frame-top-level-sheet frame))))
                (holds (eq focusp (setf (cursor-focus cursor) focusp)))
                (holds (eq expected (port-keyboard-input-focus port)))
                (loop for (other . sheet) in panes
                      when (member other '(talk out rows))
                        do (holds (eq (eq sheet expected)
                                      (and (cursor-focus (stream-text-cursor sheet)) t)))))))))

(define-regression layout.change.cursor-focus-moves-the-keyboard.pin-1
  layout.change.cursor-focus-moves-the-keyboard
  ((out t) (rows nil) (out nil) (talk t) (rows t)))

(define-planted-defect layout.cursor-focus-is-not-taken-away
    (:suite :mcclim.properties.layout
     :method ((setf cursor-focus) (t climi::standard-text-cursor)))
  (lambda (focusp cursor)
    (when focusp
      (call-original focusp cursor))
    focusp))

;;; The ink of a record that is shown

(define-generator gen-inked-output () #'keywordp
  (gen-member :word :line :rectangle :circle :two-inks))

(defun write-inked-output (stream what)
  (ecase what
    (:word (format stream "a word~%"))
    (:two-inks (write-string "two " stream)
     (with-drawing-options (stream :ink +blue+)
       (write-string "inks" stream))
     (terpri stream))
    (:line (draw-line* stream 5 5 90 40))
    (:rectangle (draw-rectangle* stream 20 10 70 50))
    (:circle (draw-circle* stream 60 30 20 :filled nil)))
  (force-output stream))

(defun inked-records (stream)
  (let ((records '()))
    (labels ((visit (record)
               (if (typep record 'displayed-output-record)
                   (push record records)
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history stream)))
    (reverse records)))

(defun move-output-records (from to)
  (let ((records '()))
    (map-over-output-records (lambda (record) (push record records))
                             (stream-output-history from))
    (dolist (record records)
      (delete-output-record record (stream-output-history from))
      (stream-add-output-record to record))))

(defproperty layout.change.ink-of-a-shown-record
    ((outputs (list (gen-inked-output) :min-length 1 :max-length 4))
     (changes (list (tuple (gen-natural) (gen-member 0 1 2) (gen-boolean))
                    :min-length 1 :max-length 3))
     (movedp (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "The window looks as after a full repaint, also if the records are now in the history of a
stream other than the one that made them."
  (kept-call-with-frames
   1
   (lambda (frame)
     (enable-frame frame)
     (let ((out (kept-pane (kept-panes frame) 'out))
           (window (sheet-mirror (frame-top-level-sheet frame))))
       (dolist (what outputs)
         (write-inked-output out what))
       (let ((records (inked-records out)))
         (when movedp
           (move-output-records out (kept-pane (kept-panes frame) 'rows))
           (robust-repaint-differences window))
         (loop for (index ink-index other-process) in changes
               for record = (elt records (mod index (length records)))
               for ink = (elt (list +red+ +green+ +transparent-ink+) ink-index)
               do (flet ((change ()
                           (setf (displayed-output-record-ink record) ink)))
                    (if other-process
                        (call-in-own-process #'change)
                        (change)))
                  (holds (eq ink (displayed-output-record-ink record)))
                  (when (typep record 'text-displayed-output-record)
                    (loop for chunk across (climi::text-output-record-chunks record)
                          do (holds (eq ink (displayed-output-record-ink chunk)))))
                  (robust-check-differences window
                                            (robust-repaint-differences window))))))))

(define-regression layout.change.ink-of-a-shown-record.pin-1
  layout.change.ink-of-a-shown-record (:rectangle) ((0 0 nil)) nil)

(define-regression layout.change.ink-of-a-shown-record.pin-2
  layout.change.ink-of-a-shown-record (:line :two-inks) ((1 1 t) (1 2 nil)) nil)

(define-regression layout.change.ink-of-a-shown-record.moved
  layout.change.ink-of-a-shown-record (:rectangle :word) ((0 0 nil) (1 1 nil)) t)

(define-planted-defect layout.new-ink-is-not-painted
    (:suite :mcclim.properties.layout :function climi::repaint-record)
  (lambda (record)
    (declare (ignore record))))

(define-planted-defect layout.new-ink-is-painted-where-it-was-made
    (:suite :mcclim.properties.layout :function climi::repaint-record)
  (lambda (record)
    (dispatch-repaint (slot-value record 'climi::stream) (bounding-rectangle record))))

(define-planted-defect layout.text-sizes-are-not-checked
    (:suite :mcclim.properties.layout
     :method ((setf silica:gadget-lines) :around (t text-editor)))
  (lambda (lines gadget)
    (climi::call-changing-gadget gadget (silica:gadget-lines gadget) lines
                                 (lambda () (setf (slot-value gadget 'climi::nlines) lines)))))

(define-planted-defect layout.new-ink-misses-parts-of-a-line
    (:suite :mcclim.properties.layout
     :method (climi::change-record-ink (climi::standard-text-displayed-output-record t)))
  (lambda (record ink)
    (setf (climi::graphics-state-ink record) ink)
    t))

(define-planted-defect layout.gadget-settings-only-store
    (:suite :mcclim.properties.layout :function climi::call-changing-gadget)
  (lambda (gadget old new function)
    (declare (ignore gadget old))
    (funcall function)
    new))

(define-planted-defect layout.same-gadget-setting-is-painted
    (:suite :mcclim.properties.layout :method ((setf gadget-active-p) (t climi::basic-gadget)))
  (lambda (value gadget)
    (if value (activate-gadget gadget) (deactivate-gadget gadget))
    value))

(define-planted-defect layout.boxes-keep-their-orientation
    (:suite :mcclim.properties.layout
     :method ((setf gadget-orientation) :after (t climi::radio-box-pane)))
  (lambda (orientation pane)
    (declare (ignore orientation pane))))
