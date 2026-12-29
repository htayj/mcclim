(cl:in-package #:clim-properties)

;;; Documents

(defparameter *redisplay-kinds* '(:text :rectangle :overhang :nested :table :fixed))
(defparameter *redisplay-flow-kinds* '(:text :rectangle :overhang :nested))
(defparameter *redisplay-separate-kinds* '(:text :rectangle :nested))
(defparameter *redisplay-ids* 32)
(defparameter *redisplay-values* 4)

(defun redisplay-row-id-p (value)
  (typep value `(integer 0 (,*redisplay-ids*))))

(defun redisplay-value-p (value)
  (typep value `(integer 0 (,*redisplay-values*))))

(define-descriptor :row (id kind value)
  :valid (and (redisplay-row-id-p id)
              (member kind *redisplay-kinds*)
              (redisplay-value-p value))
  :realize (list id kind value))

(define-descriptor :document (&rest rows)
  :valid (and (every (lambda (row) (descriptor-kind-p row :row)) rows)
              (= (length rows) (length (remove-duplicates rows :key #'second))))
  :realize (mapcar #'realize rows))

(defun redisplay-row-id (row) (first row))
(defun redisplay-row-kind (row) (second row))
(defun redisplay-row-value (row) (third row))

(defun gen-redisplay-value ()
  (gen-integer-in 0 (1- *redisplay-values*)))

(define-generator gen-redisplay-row (&key (kinds *redisplay-kinds*))
    (lambda (value) (descriptor-kind-p value :row))
  (tuple :row
         (gen-integer-in 0 (1- *redisplay-ids*))
         (apply #'gen-member kinds)
         (gen-redisplay-value)))

(define-generator gen-redisplay-document (&key (kinds *redisplay-kinds*))
    (lambda (value) (descriptor-kind-p value :document))
  (map (lambda (rows)
         (cons :document (remove-duplicates rows :key #'second :from-end t)))
       (list (gen-redisplay-row :kinds kinds))))

;;; Edit scripts. A step is a list of edits made between two redisplays.
;;; Indices are taken modulo the length of the document, so every subset of a
;;; script is valid.

(defun redisplay-edit-p (edit)
  (and (consp edit)
       (ecase (first edit)
         (:set (and (typep (second edit) 'unsigned-byte) (redisplay-value-p (third edit))))
         (:insert (and (typep (second edit) 'unsigned-byte)
                       (descriptor-kind-p (third edit) :row)))
         (:delete (typep (second edit) 'unsigned-byte))
         (:swap (and (typep (second edit) 'unsigned-byte)
                     (typep (third edit) 'unsigned-byte)))
         (:resize (null (rest edit))))))

(define-descriptor :script (&rest steps)
  :valid (every (lambda (step) (and (listp step) (every #'redisplay-edit-p step))) steps)
  :realize steps)

(defun gen-redisplay-index ()
  (gen-integer-in 0 19))

(defun gen-redisplay-edit (kinds)
  (generator
   (frequency
    (4 (tuple :set (gen-redisplay-index) (gen-redisplay-value)))
    (3 (tuple :insert (gen-redisplay-index) (gen-redisplay-row :kinds kinds)))
    (2 (tuple :delete (gen-redisplay-index)))
    (2 (tuple :swap (gen-redisplay-index) (gen-redisplay-index)))
    (1 (tuple :resize)))))

(define-generator gen-redisplay-script (&key (kinds *redisplay-kinds*))
    (lambda (value) (descriptor-kind-p value :script))
  (map (lambda (steps) (cons :script steps))
       (list (list (gen-redisplay-edit kinds) :max-length 3) :max-length 8)))

(defun redisplay-free-id (id rows)
  (loop for candidate from id
        unless (find candidate rows :key #'redisplay-row-id)
          return candidate))

(defun redisplay-edit-rows (rows edit)
  "The rows after EDIT. A new row keeps its id if that is free, so the id of a
deleted row can come back."
  (let ((rows (copy-list rows))
        (length (length rows)))
    (flet ((index (position) (mod (nth position edit) length)))
      (cond ((eq (first edit) :insert)
             (destructuring-bind (id kind value) (realize (third edit))
               (let ((position (mod (second edit) (1+ length))))
                 (append (subseq rows 0 position)
                         (list (list (redisplay-free-id id rows) kind value))
                         (nthcdr position rows)))))
            ((or (null rows) (eq (first edit) :resize))
             rows)
            (t
             (ecase (first edit)
               (:set (let ((row (nth (index 1) rows)))
                       (substitute (list (redisplay-row-id row) (redisplay-row-kind row)
                                         (third edit))
                                   row rows)))
               (:delete (append (subseq rows 0 (index 1)) (nthcdr (1+ (index 1)) rows)))
               (:swap (rotatef (nth (index 1) rows) (nth (index 2) rows))
                rows)))))))

;;; Displaying a document

(defvar *redisplay-log* '()
  "Keys of the UPDATING-OUTPUT bodies that ran, most recent first.")

(defun redisplay-ran (&rest key)
  (push key *redisplay-log*))

(defparameter *redisplay-text-style* (make-text-style :fix :roman 8))
(defparameter *redisplay-inks* (vector +red+ +blue+ +dark-green+ +magenta+))
;;; No glyph here paints outside its record; REDISPLAY.TEXT covers those that do.
(defparameter *redisplay-texts* (vector "a" "bcd" "dabcabcd" (format nil "two~%lines")))

(defun redisplay-ink (value)
  (aref *redisplay-inks* value))

(defun redisplay-draw-block (stream value &key (overhang 0))
  (multiple-value-bind (x y) (stream-cursor-position stream)
    (let ((height (+ 4 (* 3 value))))
      (draw-rectangle* stream
                       x (- y overhang) (+ x 10 (* 8 value)) (+ y height overhang)
                       :ink (redisplay-ink value))
      (setf (stream-cursor-position stream) (values x (+ y height))))))

(defun redisplay-write-text (stream value)
  (with-drawing-options (stream :ink (redisplay-ink value))
    (write-string (aref *redisplay-texts* value) stream)))

(defun redisplay-fixed-motion (value)
  "How far a fixed row with VALUE moves the cursor."
  (if (oddp value) (list 3 value) (list 0 0)))

(defun redisplay-draw-fixed (stream id value)
  "Draw at a place that depends on ID only, then move the cursor."
  (let ((x (+ 32 (* 8 (mod id 4))))
        (y (* 7 (floor id 4))))
    (draw-rectangle* stream x y (+ x 7) (+ y 3 value) :ink (redisplay-ink value)))
  (multiple-value-bind (x y) (stream-cursor-position stream)
    (destructuring-bind (dx dy) (redisplay-fixed-motion value)
      (setf (stream-cursor-position stream) (values (+ x dx) (+ y dy))))))

(defvar *redisplay-fixed-cursors* '()
  "For each fixed row its id, the cursor after it if its body runs, and the cursor
that was found. Most recent first.")

(defun redisplay-cursor (stream)
  (mapcar #'redisplay-round (multiple-value-list (stream-cursor-position stream))))

(defun redisplay-display-row (stream row)
  (destructuring-bind (id kind value) row
    (ecase kind
      (:text
       (updating-output (stream :unique-id id :cache-value row :cache-test #'equal)
         (redisplay-ran id)
         (redisplay-write-text stream value)
         (terpri stream)))
      (:rectangle
       (updating-output (stream :unique-id id :cache-value row :cache-test #'equal)
         (redisplay-ran id)
         (redisplay-draw-block stream value)))
      (:overhang
       (updating-output (stream :unique-id id :cache-value row :cache-test #'equal)
         (redisplay-ran id)
         (redisplay-draw-block stream value :overhang 3)))
      (:nested
       (updating-output (stream :unique-id id)
         (redisplay-ran id)
         (updating-output (stream :unique-id :head :cache-value (floor value 2))
           (redisplay-ran id :head)
           (redisplay-write-text stream (floor value 2))
           (terpri stream))
         (updating-output (stream :unique-id :body :cache-value value)
           (redisplay-ran id :body)
           (redisplay-draw-block stream value))))
      (:table
       (updating-output (stream :unique-id id :cache-value row :cache-test #'equal)
         (redisplay-ran id)
         (formatting-row (stream)
           (formatting-cell (stream)
             (redisplay-write-text stream value))
           (formatting-cell (stream)
             (draw-rectangle* stream 0 0 (+ 4 (* 4 value)) 5 :ink (redisplay-ink value))))))
      (:fixed
       (let ((before (redisplay-cursor stream)))
         (updating-output (stream :unique-id id :cache-value row :cache-test #'equal
                                  :fixed-position t)
           (redisplay-ran id)
           (redisplay-draw-fixed stream id value))
         (push (list id (mapcar #'+ before (redisplay-fixed-motion value))
                     (redisplay-cursor stream))
               *redisplay-fixed-cursors*))))))

(defvar *redisplay-fixed-last* nil
  "True to display the fixed rows after all others.")

(defun redisplay-display-document (stream rows)
  "Display ROWS. Consecutive table rows share one table."
  (when *redisplay-fixed-last*
    (setf rows (append (remove :fixed rows :key #'redisplay-row-kind)
                       (remove :fixed rows :key #'redisplay-row-kind :test-not #'eq))))
  (with-drawing-options (stream :text-style *redisplay-text-style*)
    (loop while rows
          do (if (eq (redisplay-row-kind (first rows)) :table)
                 (let ((end (or (position :table rows :key #'redisplay-row-kind
                                                      :test-not #'eq)
                                (length rows))))
                   (formatting-table (stream)
                     (loop repeat end
                           do (redisplay-display-row stream (pop rows))))
                   (terpri stream))
                 (redisplay-display-row stream (pop rows))))))

(defun redisplay-cached-parts (rows)
  "An alist from the key of each cached body to its cache value."
  (loop for row in rows
        for (id kind value) = row
        if (eq kind :nested)
          collect (cons (list id :head) (floor value 2))
          and collect (cons (list id :body) value)
        else
          collect (cons (list id) row)))

(defun redisplay-uncached-parts (rows)
  (loop for (id kind) in rows
        when (eq kind :nested)
          collect (list id)))

;;; A stream whose repaints reach the image. The panes of the raster backend are
;;; mute, so REDISPLAY would change their history only.

(defclass redisplay-top-level (climi::unmanaged-top-level-sheet-pane)
  ())

(defclass redisplay-stream (sheet-leaf-mixin sheet-mute-input-mixin climi::clim-stream-pane)
  ()
  (:default-initargs :end-of-line-action :allow :end-of-page-action :allow))

;;; The size of the stream is an input of the test, not a result of its layout.
(defmethod change-space-requirements :around
    ((pane redisplay-stream) &key &allow-other-keys)
  nil)

(defparameter *redisplay-sizes* '((64 64) (48 40)))

(defun redisplay-set-size (stream size)
  (destructuring-bind (width height) size
    (let ((region (make-rectangle* 0 0 width height)))
      (setf (sheet-region (sheet-parent stream)) region
            (sheet-region stream) region))))

(defun make-redisplay-stream (port size &optional (class 'redisplay-stream))
  (let ((top-level (make-instance 'redisplay-top-level :port port))
        (stream (make-instance class :port port)))
    (sheet-adopt-child top-level stream)
    (redisplay-set-size stream size)
    (sheet-adopt-child (find-graft :port port) top-level)
    (dispatch-repaint stream +everywhere+)
    stream))

(defun destroy-redisplay-stream (stream)
  (let ((top-level (sheet-parent stream)))
    (sheet-disown-child (sheet-parent top-level) top-level)))

(defun redisplay-image (stream)
  "A copy of what STREAM shows."
  (finish-output stream)
  (make-instance 'climi::%rgba-pattern
                 :array (alexandria:copy-array
                         (climi::pattern-array
                          (mcclim-render::image-mirror-image (sheet-parent stream))))))

;;; Sessions: one long-lived stream and the document it shows

(defstruct (redisplay-session (:conc-name session-) (:copier nil))
  (port (error "required") :read-only t)
  (stream (error "required") :read-only t)
  (sizes *redisplay-sizes*)
  (rows '())
  (previous-rows '())
  (cursor '())
  (fixed-cursors '())
  (previous-fixed-cursors '())
  (record nil))

(defun redisplay-start (port rows size)
  "Show ROWS on a new stream."
  (let* ((stream (make-redisplay-stream port size))
         (session (make-redisplay-session :port port :stream stream :rows rows)))
    (setf (session-record session)
          (updating-output (stream :unique-id :document)
            (let ((*redisplay-fixed-cursors* '()))
              (redisplay-display-document stream (session-rows session))
              (setf (session-fixed-cursors session) (reverse *redisplay-fixed-cursors*)))
            (setf (session-cursor session)
                  (multiple-value-list (stream-cursor-position stream)))))
    (finish-output stream)
    session))

(defun redisplay-edit (session step)
  "Apply the edits of STEP without redisplaying."
  (setf (session-previous-rows session) (session-rows session)
        (session-previous-fixed-cursors session) (session-fixed-cursors session))
  (dolist (edit step)
    (if (eq (first edit) :resize)
        (setf (session-sizes session) (reverse (session-sizes session)))
        (setf (session-rows session) (redisplay-edit-rows (session-rows session) edit))))
  (redisplay-set-size (session-stream session) (first (session-sizes session))))

(defun redisplay-update (session &rest options)
  "Redisplay incrementally and return the keys of the bodies that ran."
  (let ((*redisplay-log* '()))
    (apply #'redisplay (session-record session) (session-stream session) options)
    (finish-output (session-stream session))
    (reverse *redisplay-log*)))

(defun call-with-redisplay-steps (function document script options)
  "Show DOCUMENT, then apply each step of SCRIPT, redisplay and call FUNCTION with
the session and the keys of the bodies that ran."
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((session (redisplay-start port (realize document) (first *redisplay-sizes*))))
      (unwind-protect
           (dolist (step (realize script))
             (redisplay-edit session step)
             (dolist (edit step)
               (classify (first edit)))
             (funcall function session (apply #'redisplay-update session options)))
        (destroy-redisplay-stream (session-stream session))))))

(defmacro do-redisplay-steps ((session ran document script &rest options) &body body)
  `(call-with-redisplay-steps (lambda (,session ,ran)
                                (declare (ignorable ,ran))
                                ,@body)
                              ,document ,script (list ,@options)))

(defmacro with-full-display ((full session) &body body)
  "Run BODY with FULL a session that shows the rows of SESSION from scratch."
  (alexandria:once-only (session)
    `(let ((,full (redisplay-start (session-port ,session) (session-rows ,session)
                                   (first (session-sizes ,session)))))
       (unwind-protect (progn ,@body)
         (destroy-redisplay-stream (session-stream ,full))))))

;;; What a history contains

(defun redisplay-round (coordinate)
  "Moving a record adds and subtracts offsets, which costs the last digits."
  (/ (round coordinate 1/1000) 1000))

(defun redisplay-equal (a b)
  "EQUAL for trees of rounded coordinates. Two values that differ in their last
digits can be rounded to neighbours."
  (cond ((and (consp a) (consp b))
         (and (redisplay-equal (first a) (first b))
              (redisplay-equal (rest a) (rest b))))
        ((and (realp a) (realp b)) (<= (abs (- a b)) 1/1000))
        (t (equal a b))))

(defun redisplay-describe-record (record)
  (list* (type-of record)
         (mapcar #'redisplay-round (multiple-value-list (bounding-rectangle* record)))
         (when (typep record 'text-displayed-output-record)
           (list (text-displayed-output-record-string record)))))

(defun redisplay-flat-records (session)
  "Class, rectangle and text of the leaves of the history in replay order."
  (let ((leaves '()))
    (labels ((visit (record)
               (if (typep record 'displayed-output-record)
                   (push (redisplay-describe-record record) leaves)
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history (session-stream session))))
    (nreverse leaves)))
