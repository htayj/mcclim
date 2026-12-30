;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2020-2023 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Edward - the input editor (based on Cluffer).
;;;

(in-package #:climi)

;;; Edward operations.

(defclass edward-mixin ()
  ((edward-buffer
    :initarg :input-buffer
    :reader editor-buffer
    :initform (make-internal-buffer))
   (cursors                             ; aka "points"
    :reader cursors
    :initform (make-hash-table))
   (slides                              ; aka "regions"
    :reader slides
    :initform (make-hash-table))
   (last-command
    :accessor last-command
    :initform nil)
   (measured-style
    :accessor measured-style
    :initform nil
    :documentation "The text style that the lines were measured with, its width and its
height. Another list makes the widths of the lines out of date.")
   (row-goal
    :accessor row-goal
    :initform nil
    :documentation "NIL, or after a move over rows the horizontal place to which such moves go
back, and whether the last command was the move.")
   (last-kill-count
    :accessor last-kill-count
    :initform nil
    :documentation "The KILL-RING-KILL-COUNT after the last kill of this editor.")
   ;; (edward-undo-history :reader edward-undo-history)
   ;; (edward-redo-history :reader edward-redo-history)
   (numeric-argument-sign
    :accessor numeric-argument-sign
    :initform 1)
   (numeric-argument-magnitude          ; NIL when no digits were given
    :accessor numeric-argument-magnitude
    :initform nil)
   (numeric-argument-pending-p
    :accessor numeric-argument-pending-p
    :initform nil)))

(defmethod initialize-instance :after ((editor edward-mixin) &key)
  (let* ((buffer (editor-buffer editor))
         (line-0 (cluffer:find-line buffer 0))
         (cursor (make-buffer-cursor :rsticky)))
    (attach-mark cursor line-0)
    (setf (gethash :edit  (cursors editor)) cursor
          (gethash :yank   (slides editor)) (make-buffer-slide)
          (gethash :select (slides editor)) (make-buffer-slide)
          (gethash :pre-edit (slides editor)) (make-buffer-slide))))

(defmethod note-input-editor-command-executed :after ((editor edward-mixin) last)
  (flet ((maybe-detach (slide &rest expected)
           (unless (member last expected)
             (when (mark-attached-p slide)
               (detach-mark slide)))))
    (maybe-detach (find-slide editor :select) :motion :scroll)
    (maybe-detach (find-slide editor :yank) :yank))
  (setf (row-goal editor)
        (when (eq (cdr (row-goal editor)) :new)
          (list (car (row-goal editor)))))
  ;; Update the selection (only when it is active).
  (let ((slide (find-slide editor :select)))
    (when (and (mark-attached-p slide)
               (getf (mark-properties slide) :active))
      (extend-buffer-slide slide (edit-cursor editor))
      (let ((string (slide-string slide)))
        (unless (emptyp string)
          (clime:publish-selection editor :primary string 'string)))))
  (update-sheet-ime-position editor))

(defun edit-cursor (editor)
  (gethash :edit (cursors editor)))

(defun find-cursor (editor name &optional anchor)
  (let ((cursor (gethash name (cursors editor))))
    (when anchor
      (attach-mark cursor anchor))
    cursor))

(defun find-slide (editor name &rest anchors)
  (let ((slide (gethash name (slides editor))))
    (when anchors
      (apply #'move-buffer-slide slide anchors))
    slide))

#+ (or)
(defun invoke-with-slide (slide cont &rest args)
  (with-drawing-options ()))

(defmacro do-cursors ((cursor editor) &body body)
  (with-gensyms (cont)
    `(flet ((,cont (,cursor) ,@body))
       (dohash ((key val) (cursors ,editor))
         (declare (ignore key))
         (,cont val))
       (dohash ((key val) (slides ,editor))
         (declare (ignore key))
         (,cont (lcursor val))
         (,cont (rcursor val))))))

(defmethod shared-initialize :after ((object edward-mixin) slot-names &key)
  (declare (ignore slot-names))
  (reset-numeric-argument object))

;;; Numeric arguments

(defparameter *maximal-numeric-argument* 99999)

(defmethod numeric-argument ((editor edward-mixin))
  (* (numeric-argument-sign editor)
     (or (numeric-argument-magnitude editor) 1)))

(defmethod (setf numeric-argument) (value (editor edward-mixin))
  (setf (numeric-argument-sign editor) (if (minusp value) -1 1)
        (numeric-argument-magnitude editor) (min (abs value) *maximal-numeric-argument*))
  value)

(defmethod reset-numeric-argument ((editor edward-mixin))
  (setf (numeric-argument-sign editor) 1
        (numeric-argument-magnitude editor) nil
        (numeric-argument-pending-p editor) nil))

(defun extend-numeric-argument (editor magnitude)
  (setf (numeric-argument-magnitude editor) (min magnitude *maximal-numeric-argument*)
        (numeric-argument-pending-p editor) t))

(defmethod invoke-with-numeric-argument ((editor edward-mixin) continuation)
  (setf (numeric-argument-pending-p editor) nil)
  (unwind-protect (funcall continuation (numeric-argument editor))
    (unless (numeric-argument-pending-p editor)
      (reset-numeric-argument editor))))

(defmacro define-opposite-commands (&rest pairs)
  "A command with a negative argument does what its opposite does."
  (flet ((reversal (command opposite)
           `(defmethod ,command :around ((sheet edward-mixin) buffer event numeric-argument)
              (if (minusp numeric-argument)
                  (,opposite sheet buffer event (- numeric-argument))
                  (call-next-method)))))
    `(progn ,@(loop for (command opposite) in pairs
                    collect (reversal command opposite)
                    collect (reversal opposite command)))))

(define-opposite-commands
  (ie-forward-object ie-backward-object)
  (ie-forward-word ie-backward-word)
  (ie-delete-object ie-erase-object)
  (ie-delete-word ie-erase-word)
  (ie-forward-sexp ie-backward-sexp)
  (ie-delete-sexp ie-erase-sexp))

;;; Clipboard integration:
;;; - kill puts the text line in :clipboard
;;; - yank uses the clipboard if it holds something else than the newest kill,
;;;   but does not modify the killring
(defparameter *killring-uses-clipboard* t)

(defun edward-kill-object (editor object merge)
  (check-type merge (member :front :back nil))
  (when (zerop (length object))
    (beep editor)
    (return-from edward-kill-object nil))
  (add-kill *kill-ring* object (and (eq (last-command editor) :kill)
                                    (eql (last-kill-count editor)
                                         (kill-ring-kill-count *kill-ring*))
                                    merge))
  (setf (last-kill-count editor) (kill-ring-kill-count *kill-ring*))
  (when *killring-uses-clipboard*
    (clime:publish-selection editor :clipboard
                             (string-from-items (history-top-element *kill-ring*))
                             'string)))

(defun edward-yank-kill (editor)
  (let* ((history *kill-ring*)
         (items (yank-from-history history)))
    (when *killring-uses-clipboard*
      (when-let ((clipboard (clime:request-selection editor :clipboard 'string)))
        (unless (string= clipboard (string-from-items (or (history-top-element history) "")))
          ;; ensure that yank-next won't drop the top-most entry.
          (with-history-locked (history)
            (when-let ((position (history-last-yanked history)))
              (setf (history-last-yanked history)
                    (mod (1- position) (max 1 (history-length history))))))
          (setf items clipboard))))
    (when (zerop (length items))
      (beep editor)
      (return-from edward-yank-kill nil))
    (input-items-from-kill items)))

(defun edward-yank-next (editor)
  (unless (eq (last-command editor) :yank)
    (beep editor)
    (setf (last-command editor) :abort)
    (return-from edward-yank-next nil))
  (let ((yanked (slide-items (find-slide editor :yank))))
    (flet ((other-p (items)
             (not (or (zerop (length items))
                      (items-equal (input-items-from-kill items) yanked)))))
      (if-let ((items (or (yank-next-from-history *kill-ring* :test #'other-p)
                          (yank-from-history *kill-ring* :test #'other-p))))
        (input-items-from-kill items)
        (beep editor)))))

;;; A gadget without line breaks can have newlines inside its line. They are shown as
;;; blanks and end a word.
(defun shown-line-string (line)
  (substitute #\space #\newline (line-string line)))

(defun word-break-item-p (item)
  (member item '(#\space #\newline)))

(defun text-measures (editor)
  "An object that stays the same as long as each text has the same width in EDITOR."
  (with-sheet-medium (medium editor)
    (let* ((text-style (medium-merged-text-style medium))
           (width (text-style-width text-style medium))
           (height (text-style-height text-style medium))
           (font (text-style-mapping (port medium) text-style)))
      (destructuring-bind (&optional old-style old-width old-height old-font)
          (measured-style editor)
        (if (and old-style
                 (text-style-equalp old-style text-style)
                 (= old-width width)
                 (= old-height height)
                 (eq old-font font))
            (measured-style editor)
            (setf (measured-style editor) (list text-style width height font)))))))

(defstruct (line-shape (:constructor make-line-shape (measures)))
  "What the text style MEASURES gives for a line: its width, and the places in it at which its
rows start in a view of ROW-WIDTH."
  measures
  (width nil)
  (row-width nil)
  (rows nil))

(defun line-shape (line measures)
  "The shape of LINE, which it keeps as long as neither its items nor MEASURES change."
  (let ((shape (cluffer-clim:line-measure line)))
    (if (and shape (eq (line-shape-measures shape) measures))
        shape
        (setf (cluffer-clim:line-measure line) (make-line-shape measures)))))

(defun edward-line-width (editor line measures)
  (let ((shape (line-shape line measures)))
    (or (line-shape-width shape)
        (setf (line-shape-width shape)
              (values (text-size editor (shown-line-string line)))))))

;;; Rows. A line is shown in one row, or in several ones if the editor wraps its lines. The
;;; functions here are the only ones that know where the rows of a line start.

(defgeneric editor-row-width (editor)
  (:documentation "The width at which EDITOR wraps its lines, or NIL if it does not.")
  (:method ((editor edward-mixin))
    nil))

(defun row-blank-p (character)
  (member character '(#\space #\tab)))

(defun row-end (string start row-width advance)
  "The place in STRING where the row from START ends. ADVANCE gives the width of a part."
  (let ((length (length string)))
    (flet ((fits-p (end)
             (<= (funcall advance start end) row-width)))
      (let* ((beyond (loop for distance = *line-break-step* then (* 2 distance)
                           for end = (min length (+ start distance))
                           unless (fits-p end)
                             return end
                           when (= end length)
                             do (return-from row-end length)))
             (end (search-line-end start beyond *line-break-step*
                                   (lambda (end) (funcall advance start end)) row-width)))
        (if (row-blank-p (char string end))
            (or (position-if-not #'row-blank-p string :start end) length)
            (let ((blank (position-if #'row-blank-p string :start start :end end :from-end t)))
              (if blank
                  (1+ blank)
                  (max end (1+ start)))))))))

(defun string-rows (string row-width advance)
  "The places in STRING at which its rows start. A row ends behind blanks, which can be beyond
ROW-WIDTH, or in a word that is wider than that."
  (let ((starts (loop for start = 0 then end
                      for end = (if (= start (length string))
                                    start
                                    (row-end string start row-width advance))
                      collect start
                      while (< end (length string)))))
    (coerce starts 'simple-vector)))

(defun line-rows (editor line measures)
  "The places in LINE at which its rows start."
  (let ((row-width (editor-row-width editor)))
    (if (null row-width)
        #(0)
        (let ((shape (line-shape line measures)))
          (unless (eql (line-shape-row-width shape) row-width)
            (let ((string (shown-line-string line)))
              (setf (line-shape-rows shape)
                    (string-rows string row-width
                                 (lambda (start end)
                                   (values (text-size editor string :start start :end end))))
                    (line-shape-row-width shape) row-width)))
          (line-shape-rows shape)))))

(defun map-over-rows (function editor &optional (first 0) end)
  "Call FUNCTION with the line, the number, the start and the end of each row of EDITOR from
row FIRST to before row END, and with the number of the line."
  (if (editor-row-width editor)
      (let ((measures (text-measures editor))
            (number 0)
            (line-number -1))
        (map-over-lines
         (lambda (line)
           (incf line-number)
           (loop with rows = (line-rows editor line measures)
                 with count = (length rows)
                 for index from (min count (max 0 (- first number))) below count
                 do (when (and end (>= (+ number index) end))
                      (return-from map-over-rows))
                    (funcall function line (+ number index) (aref rows index)
                             (if (< (1+ index) count)
                                 (aref rows (1+ index))
                                 (cluffer:item-count line))
                             line-number)
                 finally (incf number count)))
         (editor-buffer editor)))
      (map-over-numbered-lines
       (lambda (line number)
         (funcall function line number 0 (cluffer:item-count line) number))
       (editor-buffer editor) first (or end (editor-row-count editor)))))

(defun editor-row-count (editor)
  "The number of rows in which the text of EDITOR is shown."
  (if (editor-row-width editor)
      (let ((measures (text-measures editor))
            (count 0))
        (map-over-lines (lambda (line) (incf count (length (line-rows editor line measures))))
                        (editor-buffer editor))
        count)
      (cluffer:line-count (editor-buffer editor))))

(defun find-row (editor number)
  "The line, the start and the end of row NUMBER."
  (map-over-rows (lambda (line number start end line-number)
                   (declare (ignore number line-number))
                   (return-from find-row (values line start end)))
                 editor number (1+ number)))

(defun position-in-row-p (line position start end)
  "Whether a cursor at POSITION of LINE is shown in the row from START to END."
  (and (<= start position)
       (or (< position end)
           (= position end (cluffer:item-count line)))))

(defun cursor-row (editor cursor)
  "The number and the start of the row in which CURSOR is shown."
  (if (null (editor-row-width editor))
      (values (cluffer:line-number cursor) 0)
      (let* ((cursor-line (cluffer:line cursor))
             (measures (text-measures editor))
             (rows (line-rows editor cursor-line measures))
             (index (position (cluffer:cursor-position cursor) rows :test #'>= :from-end t))
             (count 0))
        (block lines-before
          (map-over-lines (lambda (line)
                            (when (eq line cursor-line)
                              (return-from lines-before))
                            (incf count (length (line-rows editor line measures))))
                          (editor-buffer editor)))
        (values (+ count index) (aref rows index)))))

(defun position-in-row (editor line start end x)
  "The place in the row of LINE from START to END that is shown at X."
  (let* ((string (shown-line-string line))
         (breaks (and (< start end)
                      (line-breaks string (lambda (string start end)
                                            (text-size editor string :start start :end end))
                                   :break-strategy nil
                                   :start start :end end
                                   ;; If the initial offset is 0, then the utility
                                   ;; line-breaks breaks the line at least after
                                   ;; the first character. To avoid that we add 1
                                   ;; to both initial-offset and margin and in
                                   ;; consequence "break" may occur at index 0).
                                   :initial-offset 1
                                   :margin (+ x 1)
                                   :count 1)))
         (last (if (= end (cluffer:item-count line)) end (1- end))))
    (if breaks
        (min (car breaks) last)
        last)))

(defun editor-cursor-place (editor cursor)
  "Where CURSOR is shown."
  (multiple-value-bind (row start) (cursor-row editor cursor)
    (let ((x (nth-value 2 (text-size editor (shown-line-string (cluffer:line cursor))
                                     :start start :end (cluffer:cursor-position cursor))))
          (row-width (editor-row-width editor)))
      (values (if row-width (min x row-width) x)
              (* row (text-style-height (medium-text-style editor) editor))
              x))))

(defun move-cursor-over-rows (editor count)
  "Move the edit cursor COUNT rows down, to the column in which such moves began."
  (let ((cursor (edit-cursor editor)))
    (if (null (editor-row-width editor))
        (smooth-move-line (editor-buffer editor) cursor count)
        (let ((x (or (car (row-goal editor))
                     (nth-value 2 (editor-cursor-place editor cursor)))))
          (multiple-value-bind (line start end)
              (find-row editor (clamp (+ (cursor-row editor cursor) count)
                                      0 (1- (editor-row-count editor))))
            (smooth-set-position cursor line (position-in-row editor line start end x)))
          (setf (row-goal editor) (cons x :new))))))

(defun edward-buffer-extent (editor)
  "Computes the space requied to show all text in the buffer."
  (let ((maximal-x 0)
        (measures (text-measures editor))
        (buffer (editor-buffer editor)))
    (flet ((account-for-line (line)
             (maxf maximal-x (edward-line-width editor line measures))))
      (declare (dynamic-extent (function account-for-line)))
      (if-let ((row-width (editor-row-width editor)))
        (setf maximal-x row-width)
        (map-over-lines #'account-for-line buffer)))
    (values maximal-x
            (* (editor-row-count editor)
               (text-style-height (medium-text-style editor) editor)))))

(defun edward-cursor-position-from-coordinates (editor rel-x rel-y)
  "Computes the cursor position based on the relative pointer coordinates."
  (let ((row (truncate rel-y (text-style-height (medium-text-style editor) editor)))
        (count (editor-row-count editor)))
    (multiple-value-bind (line start end) (find-row editor (clamp row 0 (1- count)))
      (values line
              (if (>= row count)
                  (cluffer:item-count line)
                  (position-in-row editor line start end rel-x))))))

;;; editor function prototype

;; (defgeneric edward-move (cursor unit syntax numeric-argument))
;; ;;; (edward-move cursor :char <text> +1)
;; ;;; (edward-move cursor :word <text> +1)
;; ;;; (edward-move cursor :line <text> -2)

;; (defgeneric edward-search (cursor object syntax numeric-argument))
;; ;;; (edward-move cursor "s/abc/g" <regexp>  1)
;; ;;; (edward-move cursor "s/abc/g" <regexp> -1)
;; ;;; (edward-move cursor "abc"     <search> 1)

;; (defgeneric edward-clear (cursor unit syntax numeric-argument))
;; ;;; (edward-clear cursor :line   <text> 0)
;; ;;; (edward-clear cursor :buffer <text> 0)

;; (defgeneric edward-delete (cursor unit syntax numeric-argument))
;; ;;; (edward-delete cursor :char <text> -1)
;; ;;; (edward-delete cursor :char <text> +1)

;; (defgeneric edward-transpose (cursor unit syntax numeric-argument))
;; ;;; (edward-transpose cursor :char <text> 1)

;; (defgeneric edward-insert (cursor object syntax numeric-argument))
;; ;;; (edward-insert cursor cursor #\newline <text> -1)

(defmethod ie-forward-object
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (loop with cursor = (edit-cursor sheet)
        for step from 0 below numeric-argument
        until (and (plusp step) (cluffer:end-of-buffer-p cursor))
        do (smooth-forward-item cursor)))

(defmethod ie-forward-word
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (loop with cursor = (edit-cursor sheet)
        for step from 0 below numeric-argument
        until (and (plusp step) (cluffer:end-of-buffer-p cursor))
        do (loop do (smooth-forward-item cursor)
                 until (or (cluffer:end-of-line-p cursor)
                           (cluffer:end-of-buffer-p cursor)
                           (not (characterp (cluffer:item-after-cursor cursor)))
                           (word-break-item-p (cluffer:item-after-cursor cursor))))))

(defmethod ie-backward-object
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (loop with cursor = (edit-cursor sheet)
        for step from 0 below numeric-argument
        until (and (plusp step) (cluffer:beginning-of-buffer-p cursor))
        do (smooth-backward-item cursor)))

(defmethod ie-backward-word
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (loop with cursor = (edit-cursor sheet)
        for step from 0 below numeric-argument
        until (and (plusp step) (cluffer:beginning-of-buffer-p cursor))
        do (loop do (smooth-backward-item cursor)
                 until (or (cluffer:beginning-of-line-p cursor)
                           (cluffer:beginning-of-buffer-p cursor)
                           (not (characterp (cluffer:item-before-cursor cursor)))
                           (word-break-item-p (cluffer:item-before-cursor cursor))))))

(defun edward-scan (editor scanner count)
  "The items, the edit cursor position, and the position COUNT things away."
  (let* ((cursor (edit-cursor editor))
         (items (buffer-items (cluffer:buffer cursor)))
         (start (cursor-linear-position cursor)))
    (values items start (scan-repeatedly scanner items start count))))

(defun edward-move-over (editor scanner count)
  (multiple-value-bind (items start end) (edward-scan editor scanner count)
    (declare (ignore items))
    (if (= start end)
        (beep editor)
        (setf (cursor-linear-position (edit-cursor editor)) end))))

(defmethod ie-forward-sexp
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (edward-move-over sheet #'scan-sexp numeric-argument))

(defmethod ie-backward-sexp
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (edward-move-over sheet #'scan-sexp (- numeric-argument)))

(defmethod ie-beginning-of-line
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (cluffer:beginning-of-line (edit-cursor sheet)))

(defmethod ie-end-of-line
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (cluffer:end-of-line (edit-cursor sheet)))

(defmethod ie-next-line
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (move-cursor-over-rows sheet numeric-argument))

(defmethod ie-previous-line
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (move-cursor-over-rows sheet (- numeric-argument)))

(defmethod ie-beginning-of-buffer
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (smooth-beg-of-buffer buffer (edit-cursor sheet)))

(defmethod ie-end-of-buffer
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (smooth-end-of-buffer buffer (edit-cursor sheet)))

(defmethod ie-scroll-forward
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-arg)
  (declare (ignore event))
  (move-cursor-over-rows sheet (* 4 numeric-arg)))

(defmethod ie-scroll-backward
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-arg)
  (declare (ignore event))
  (move-cursor-over-rows sheet (- (* 4 numeric-arg))))

;;; Killing commands

(defun make-vector (intitial-contents)
  (let ((size (length intitial-contents)))
    (make-array size  :adjustable t :fill-pointer t
                      :initial-contents intitial-contents)))

;;; More than one deleted object goes to the kill ring.
(defun edward-delete-objects (editor count delete-item end-p merge)
  (loop with cursor = (edit-cursor editor)
        for step from 0 below count
        until (and (plusp step) (funcall end-p cursor))
        collect (funcall delete-item cursor) into deleted
        finally (when-let ((killed (and (> count 1) (remove nil deleted))))
                  (edward-kill-object
                   editor
                   (make-vector (if (eq merge :front) (reverse killed) killed))
                   merge))))

(defmethod ie-erase-object
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (edward-delete-objects sheet numeric-argument #'smooth-erase-item
                         #'cluffer:beginning-of-buffer-p :front))

(defmethod ie-delete-object
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (edward-delete-objects sheet numeric-argument #'smooth-delete-item
                         #'cluffer:end-of-buffer-p :back))

(defmethod ie-erase-word
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (loop with cursor = (edit-cursor sheet)
        with killed = '()
        repeat numeric-argument
        until (cluffer:beginning-of-buffer-p cursor)
        do (loop do (push (smooth-erase-item cursor) killed)
                 until (or (cluffer:beginning-of-line-p cursor)
                           (cluffer:beginning-of-buffer-p cursor)
                           (not (characterp (cluffer:item-before-cursor cursor)))
                           (word-break-item-p (cluffer:item-before-cursor cursor))))
        finally (edward-kill-object sheet (make-vector killed) :front)))

(defmethod ie-delete-word
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (loop with cursor = (edit-cursor sheet)
        with killed = '()
        repeat numeric-argument
        until (cluffer:end-of-buffer-p cursor)
        do (loop do (push (smooth-delete-item cursor) killed)
                 until (or (cluffer:end-of-line-p cursor)
                           (cluffer:end-of-buffer-p cursor)
                           (not (characterp (cluffer:item-after-cursor cursor)))
                           (word-break-item-p (cluffer:item-after-cursor cursor))))
        finally (edward-kill-object sheet (make-vector (nreverse killed)) :back)))

(defun edward-kill-over (editor scanner count)
  (multiple-value-bind (items start end) (edward-scan editor scanner count)
    (let ((from (min start end))
          (to (max start end)))
      (smooth-replace-region (edit-cursor editor) from to #())
      (edward-kill-object editor (subseq items from to)
                          (if (minusp count) :front :back)))))

(defmethod ie-delete-sexp
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (edward-kill-over sheet #'scan-sexp numeric-argument))

(defmethod ie-erase-sexp
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event))
  (edward-kill-over sheet #'scan-sexp (- numeric-argument)))

(defmethod ie-kill-line
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (handler-bind ((cluffer:end-of-buffer
                   (lambda (condition)
                     (declare (ignore condition))
                     (return-from ie-kill-line))))
    (edward-kill-object sheet (smooth-kill-line (edit-cursor sheet)) :back)))

(defmethod ie-kill-slide
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (let ((select (find-slide sheet :select)))
    (unless (mark-attached-p select)
      (beep sheet)
      (return-from ie-kill-slide))
    (edward-kill-object sheet (slide-string select) nil)
    (smooth-delete-input select)
    (detach-mark select)))

;;; Yank

(defmethod ie-yank-kill-ring
    ((sheet edward-mixin) (buffer cluffer:buffer) event numarg)
  (declare (ignore event numarg))
  (let ((cursor (edit-cursor sheet)))
    (find-slide sheet :yank cursor)
    (smooth-insert-input cursor (edward-yank-kill sheet))))

(defmethod ie-yank-next-item
    ((sheet edward-mixin) (buffer cluffer:buffer) event numarg)
  (declare (ignore event numarg))
  (when-let ((items (edward-yank-next sheet)))
    (smooth-replace-input (find-slide sheet :yank) items)))

;;; Primary/Cut/Copy/Paste
(defmethod ie-request-primary
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore numeric-argument))
  (when (typep event 'pointer-event)
    (multiple-value-bind (line position)
        (edward-cursor-position-from-coordinates sheet
                                                 (pointer-event-x event)
                                                 (pointer-event-y event))
      (smooth-set-position (edit-cursor sheet) line position)))
  (if-let ((string (climb:request-selection sheet :primary 'string)))
    (smooth-insert-input (edit-cursor sheet) string)
    (beep sheet)))

(defmethod ie-cut ((sheet edward-mixin) (buffer cluffer:buffer) event numarg)
  (declare (ignore event numarg))
  (let* ((slide (find-slide sheet :select))
         (string (slide-string slide)))
    (unless (emptyp string)
      (clime:publish-selection sheet :clipboard string 'string)
      (smooth-delete-input slide))))

(defmethod ie-copy ((sheet edward-mixin) (buffer cluffer:buffer) event numarg)
  (declare (ignore event numarg))
  (let* ((slide (find-slide sheet :select))
         (string (slide-string slide)))
    (unless (emptyp string)
      (clime:publish-selection sheet :clipboard string 'string))))

(defmethod ie-paste ((sheet edward-mixin) (buffer cluffer:buffer) event numarg)
  (declare (ignore event numarg))
  (let ((slide (find-slide sheet :select))
        (string (clime:request-selection sheet :clipboard 'string)))
    (unless (emptyp string)
      (if (mark-attached-p slide)
          (smooth-replace-input slide string)
          (smooth-insert-input (edit-cursor sheet) string)))))

;;; By virtue of being a command it aborts the current selection.
(defmethod ie-abort ((sheet edward-mixin) (buffer cluffer:buffer) event numarg)
  (declare (ignore sheet buffer event numarg)))

;;; Editing

(defmethod ie-clear-input-buffer
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (smooth-clean-buffer buffer (edit-cursor sheet)))

(defmethod ie-insert-newline
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (smooth-insert-item (edit-cursor sheet) #\newline))

(defmethod ie-insert-newline-after-cursor
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (let* ((cursor (edit-cursor sheet))
         (initial-line (cluffer:line cursor))
         (initial-position (cluffer:cursor-position cursor)))
    (smooth-insert-item cursor #\newline)
    (smooth-set-position cursor initial-line initial-position)))

(defmethod ie-insert-parentheses
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (let ((cursor (edit-cursor sheet)))
    (smooth-insert-input cursor "()")
    (smooth-backward-item cursor)))

(defmethod ie-transpose-objects
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (let ((cursor (edit-cursor sheet)))
    (when (or (cluffer:beginning-of-buffer-p cursor)
              (and (cluffer:end-of-buffer-p cursor)
                   (= (cursor-linear-position cursor) 1)))
      (beep sheet)
      (return-from ie-transpose-objects))
    (unless (cluffer:end-of-buffer-p cursor)
      (smooth-forward-item cursor))
    (let* ((next (smooth-erase-item cursor))
           (previous (smooth-erase-item cursor)))
      (smooth-insert-item cursor next)
      (smooth-insert-item cursor previous))))

;;; Swaps the thing around or after the cursor with the one before it, and leaves
;;; whatever separates them in place.
(defun edward-transpose (editor scanner)
  (let* ((cursor (edit-cursor editor))
         (items (buffer-items (cluffer:buffer cursor)))
         (end-2 (funcall scanner items (cursor-linear-position cursor) nil))
         (start-2 (and end-2 (funcall scanner items end-2 t)))
         (start-1 (and start-2 (funcall scanner items start-2 t)))
         (end-1 (and start-1 (funcall scanner items start-1 nil))))
    (if (and end-1 (<= end-1 start-2))
        (smooth-replace-region cursor start-1 end-2
                               (concatenate 'vector
                                            (subseq items start-2 end-2)
                                            (subseq items end-1 start-2)
                                            (subseq items start-1 end-1)))
        (beep editor))))

(defmethod ie-transpose-sexps
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (edward-transpose sheet #'scan-sexp))

(defmethod ie-transpose-words
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (edward-transpose sheet #'scan-word))

(defun edward-change-words (editor count function)
  "Replaces COUNT words by the result of FUNCTION on their characters. FUNCTION
also receives the character before, or NIL at the start."
  (multiple-value-bind (items start end) (edward-scan editor #'scan-word count)
    (if (= start end)
        (beep editor)
        (let ((from (min start end))
              (to (max start end)))
          (smooth-replace-region
           (edit-cursor editor) from to
           (loop with changed = (subseq items from to)
                 for previous = nil then item
                 for item across changed
                 for index from 0
                 when (characterp item)
                   do (setf (aref changed index) (funcall function item previous))
                 finally (return changed)))))))

(macrolet ((define-case-command (name (character previous) form)
             `(defmethod ,name
                  ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
                (declare (ignore event))
                (edward-change-words sheet numeric-argument
                                     (lambda (,character ,previous)
                                       (declare (ignorable ,previous))
                                       ,form)))))
  (define-case-command ie-upcase-word (character previous)
    (char-upcase character))
  (define-case-command ie-downcase-word (character previous)
    (char-downcase character))
  (define-case-command ie-capitalize-word (character previous)
    (if (word-item-p previous)
        (char-downcase character)
        (char-upcase character))))

(defmethod ie-numeric-argument
    ((sheet edward-mixin) buffer event numeric-argument)
  (declare (ignore buffer event numeric-argument))
  (extend-numeric-argument sheet (* 4 (or (numeric-argument-magnitude sheet) 1))))

(defmethod ie-digit-argument
    ((sheet edward-mixin) buffer event numeric-argument)
  (declare (ignore buffer numeric-argument))
  (let ((digit (digit-char-p (char (string (or (keyboard-event-character event)
                                               (keyboard-event-key-name event)))
                                   0))))
    (extend-numeric-argument
     sheet (+ (* 10 (or (numeric-argument-magnitude sheet) 0)) digit))))

(defmethod ie-negative-argument
    ((sheet edward-mixin) buffer event numeric-argument)
  (declare (ignore buffer event numeric-argument))
  (setf (numeric-argument-sign sheet) (- (numeric-argument-sign sheet))
        (numeric-argument-pending-p sheet) t))

(defmethod ie-complete-object
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore sheet buffer event numeric-argument)))

(defun character-to-insert (event)
  "The character that EVENT writes, or NIL."
  (when-let ((ch (typecase event
                   (keyboard-event (event-char event))
                   (character event))))
    (and (or (graphic-char-p ch) (char= ch #\Newline))
         ch)))

(defmethod ie-insert-object
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (when-let ((ch (character-to-insert event)))
    (let ((cursor (edit-cursor sheet)))
      (loop repeat (max 1 numeric-argument)
            do (smooth-insert-item cursor ch)))))

(defmethod ie-select-object
    ((sheet edward-mixin) (buffer cluffer:buffer) (event pointer-event) numeric-argument)
  (declare (ignore numeric-argument))
  (multiple-value-bind (line position)
      (edward-cursor-position-from-coordinates sheet
                                               (pointer-event-x event)
                                               (pointer-event-y event))
    (smooth-set-position (edit-cursor sheet) line position))
  (let ((slide (find-slide sheet :select (edit-cursor sheet))))
    (remf (mark-properties slide) :active)
    (detach-mark slide)))

(defmethod ie-select-object
    ((sheet edward-mixin) (buffer cluffer:buffer) (event keyboard-event) numeric-argument)
  (declare (ignore numeric-argument))
  (smooth-set-position (edit-cursor sheet) (edit-cursor sheet))
  (let ((slide (find-slide sheet :select (edit-cursor sheet))))
    (unless (and (mark-attached-p slide)
                 (getf (mark-properties slide) :active))
      (move-buffer-slide slide (edit-cursor sheet))
      (setf (getf (mark-properties slide) :active) t))))

(defmethod ie-release-object
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore event numeric-argument))
  (let ((slide (find-slide sheet :select)))
    (remf (mark-properties slide) :active)))

(defmethod ie-select-region
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-arg)
  (declare (ignore numeric-arg))
  (multiple-value-bind (line position)
      (edward-cursor-position-from-coordinates sheet
                                               (pointer-event-x event)
                                               (pointer-event-y event))
    (smooth-set-position (edit-cursor sheet) line position))
  (let ((slide (find-slide sheet :select)))
    (unless (and (mark-attached-p slide)
                 (getf (mark-properties slide) :active))
      (move-buffer-slide slide (edit-cursor sheet))
      (setf (getf (mark-properties slide) :active) t))))

(defvar *ie-context-menu-p* nil)
(defmethod ie-context-menu
    ((sheet edward-mixin) (buffer cluffer:buffer) event numeric-arg)
  (unless *ie-context-menu-p*
    (let ((*ie-context-menu-p* t))
      (case (menu-choose '(:cut :copy :paste)
                         :label "Selection menu" :scroll-bars nil)
        (:cut (ie-cut sheet buffer event numeric-arg))
        (:copy (ie-copy sheet buffer event numeric-arg))
        (:paste (ie-paste sheet buffer event numeric-arg))))))

;;; IME

(defun %edward-gadget-native-cursor-position (sheet)
  (declare (optimize (speed 3)))
  (let ((cursor (edit-cursor sheet)))
    (when (cursor-visibility cursor)
      (multiple-value-call #'transform-position
        (sheet-native-transformation sheet)
        (cursor-position cursor)))))

(defun %edward-gadget-native-cursor-region (sheet)
  (multiple-value-bind (cursor-x cursor-y)
      (%edward-gadget-native-cursor-position sheet)
    (when cursor-x
      (let* ((text-style (medium-text-style sheet))
             (ts-height (text-style-height text-style sheet))
             (ts-width (text-style-width text-style sheet))
             (y-offset 4))
        (transform-region
         (make-translation-transformation cursor-x (+ cursor-y y-offset))
         (make-bounding-rectangle 0 0 ts-width ts-height))))))

(defmethod update-sheet-ime-position ((sheet edward-mixin))
  (declare (optimize (speed 3)))
  (let ((port (port sheet))
        (input-sheet (if (encapsulating-stream-p sheet)
                         (encapsulating-stream-stream sheet)
                         sheet)))
    (when (and port (eq input-sheet (port-keyboard-input-focus port)))
      (call-unless-degrafted
       input-sheet
       (lambda ()
         (set-mirror-ime-region port input-sheet
                                (%edward-gadget-native-cursor-region sheet)))))))

(defun pre-edit-active-p (slide)
  (and (mark-attached-p slide)
       (getf (mark-properties slide) :active)))

(defun replace-pre-edit (editor text)
  "Put TEXT in the place of the pre-edited text. Return false if there is none."
  (let ((slide (find-slide editor :pre-edit)))
    (when (pre-edit-active-p slide)
      (smooth-replace-input slide text)
      t)))

(defun marked-part (start end)
  "START and END, or NIL if there is no part between them. SDL sends -1 for a place or a length
that the input method does not tell."
  (if (< -1 start end)
      (values start end)
      (values nil nil)))

(defun end-pre-edit (editor)
  (let ((slide (find-slide editor :pre-edit)))
    (remf (mark-properties slide) :active)
    (remf (mark-properties slide) :cursor-start)
    (remf (mark-properties slide) :cursor-end)
    (detach-mark slide)))

(defun forget-last-commands (editor)
  "Let the next command go on with nothing that was begun before the text was replaced."
  (end-pre-edit editor)
  (detach-mark (find-slide editor :select))
  (detach-mark (find-slide editor :yank))
  (setf (last-command editor) nil
        (row-goal editor) nil))

(defmethod ie-ime-preedit-object
    ((sheet edward-mixin) (buffer cluffer:buffer)
     (event window-ime-preedit-event) numeric-argument)
  (declare (ignore buffer numeric-argument))
  (let ((slide (find-slide sheet :pre-edit))
        (ime-text (ime-text event))
        (cursor-start (ime-cursor-start event))
        (cursor-end (ime-cursor-end event)))
    (cond ((emptyp ime-text)
           (replace-pre-edit sheet "")
           (end-pre-edit sheet)
           ;; Update IME anchor because pre-edit does not trigger a
           ;; NOTE-INPUT-EDITOR-COMMAND-EXECUTED on purpose.
           (update-sheet-ime-position sheet))
          (t
           ;; Start preedit slide
           (unless (pre-edit-active-p slide)
             (move-buffer-slide slide (edit-cursor sheet))
             (setf (getf (mark-properties slide) :active) t))
           (replace-pre-edit sheet ime-text)
           (multiple-value-bind (start end) (marked-part cursor-start cursor-end)
             (setf (getf (mark-properties slide) :cursor-start) start
                   (getf (mark-properties slide) :cursor-end) end))))))

(defmethod ie-ime-commit-object
    ((sheet edward-mixin) (buffer cluffer:buffer)
     (event window-ime-commit-event) numeric-argument)
  (declare (ignore buffer numeric-argument))
  ;; An input method ends the pre-edited text with an empty one, before or after this event.
  (let ((ime-text (ime-text event)))
    (unless (replace-pre-edit sheet ime-text)
      (smooth-insert-input (edit-cursor sheet) ime-text)))
  (end-pre-edit sheet))
