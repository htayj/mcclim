;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2020-2024 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; The implementation of the internal buffer. Includes a sub-editor, cursors,
;;; slides and the kill ring. This file contains no "visual" representation
;;; and is not concerned with sheets and streams.


(in-package "CLIM-INTERNALS")

(defclass internal-buffer (cluffer-standard-buffer:buffer)
  ((string-timestamp
    :accessor internal-buffer-string-timestamp
    :initform -1)
   (string
    :reader %internal-buffer-string
    :initform (make-array 0 :element-type 'character
                            :adjustable t
                            :fill-pointer t))
   (noise-strings-p
    :accessor buffer-noise-strings-p
    :initform nil
    :documentation "False if the buffer has no noise strings, true if it may have some.")
   ;; For convenience each buffer has a "headless" edit cursor. Clients will
   ;; usually define their own cursors that are drawn.
   (headless-cursor
    :reader internal-buffer-cursor
    :initform (make-instance 'cluffer-clim:cursor :stickiness :rsticky)))
  (:default-initargs
   :initial-line (make-instance 'cluffer-clim:line)))

(defmethod initialize-instance :after ((buffer internal-buffer) &key)
  (let ((cursor (internal-buffer-cursor buffer)))
    (cluffer:attach-cursor cursor (cluffer:find-line buffer 0))
    (values buffer cursor)))

(defun make-internal-buffer ()
  (make-instance 'internal-buffer))

(defun internal-buffer-string (buffer)
  (let ((string (%internal-buffer-string buffer))
        (time (cluffer-standard-buffer::current-time buffer)))
    (unless (= (internal-buffer-string-timestamp buffer) time)
      (setf (internal-buffer-string-timestamp buffer) time)
      (setf (fill-pointer string) 0)
      (with-output-to-string (stream string)
        (flet ((add-line (line)
                 (write-items (cluffer:items line) stream)
                 (unless (cluffer:last-line-p line)
                   (terpri stream))))
          (declare (dynamic-extent (function add-line)))
          (map-over-lines #'add-line buffer))))
    string))

(defun items-equal (items-1 items-2)
  (and (= (length items-1) (length items-2))
       (every #'eql items-1 items-2)))

(defun mark-visible-p (mark)
  (and (mark-attached-p mark)
       (mark-visibility mark)))

;;; Mark is a visual object (external to the buffer) that points at one or more
;;; of its elements. Specifically: the superclass of cursors and slides.
(defclass buffer-mark ()
  ((visibility :initarg :visibility :accessor mark-visibility)
   (properties :initarg :properties :accessor mark-properties))
  (:default-initargs :visibility t :properties '()))



;;; Cursors implement behavior of input cursor and a visual object.

(defclass buffer-cursor (buffer-mark standard-text-cursor cluffer-clim:cursor) ())

(defmethod mark-attached-p ((mark cluffer:cursor))
  (cluffer:cursor-attached-p mark))

(defmethod attach-mark ((cursor cluffer:cursor) position)
  (smooth-set-position cursor position))

(defmethod detach-mark ((mark cluffer:cursor))
  (when (mark-attached-p mark)
    (cluffer:detach-cursor mark)))

(defun make-buffer-cursor (stickiness)
  (make-instance 'buffer-cursor :stickiness stickiness))

;;; Slides may represent a pointer selection, last yank, an annotation etc. They
;;; may overlap or span multiple lines.

(defclass buffer-slide (buffer-mark)
  ((lcursor :initarg :lcursor :reader lcursor)
   (rcursor :initarg :rcursor :reader rcursor)
   (%anchor :initarg :%anchor :accessor %anchor)))

(defmethod print-object ((self buffer-slide) stream)
  (print-unreadable-object (self stream :type nil :identity nil)
    (if (mark-attached-p self)
        (let ((lcursor (lcursor self))
              (rcursor (rcursor self)))
          (format stream "SLIDE ~a:~a ~a:~a"
                  (cluffer:line-number (cluffer:line lcursor))
                  (cluffer:cursor-position lcursor)
                  (cluffer:line-number (cluffer:line rcursor))
                  (cluffer:cursor-position rcursor)))
        (format stream "SLIDE (inactive)"))))

(defun make-buffer-slide (&optional anchor)
  (let ((c1 (make-buffer-cursor :lsticky))
        (c2 (make-buffer-cursor :rsticky)))
    (when anchor
      (smooth-set-position c1 anchor)
      (smooth-set-position c2 anchor))
    (make-instance 'buffer-slide :%anchor c1 :lcursor c1 :rcursor c2)))

(defmethod mark-attached-p ((mark buffer-slide))
  (mark-attached-p (%anchor mark)))

(defmethod attach-mark ((slide buffer-slide) position)
  (smooth-set-position (lcursor slide) position)
  (smooth-set-position (rcursor slide) position))

(defmethod detach-mark ((slide buffer-slide))
  (detach-mark (lcursor slide))
  (detach-mark (rcursor slide)))

(defun move-buffer-slide (slide position &optional extension)
  (attach-mark slide position)
  (when extension
    (extend-buffer-slide slide extension)))

(defun extend-buffer-slide (slide position)
  (let ((anchor (%anchor slide))
        (lcursor (lcursor slide))
        (rcursor (rcursor slide)))
    (if (cursor<= position anchor)
        (progn
          (smooth-set-position rcursor anchor)
          (smooth-set-position lcursor position)
          (setf (%anchor slide) rcursor))
        (progn
          (smooth-set-position lcursor anchor)
          (smooth-set-position rcursor position)
          (setf (%anchor slide) lcursor)))))

;;; Cluffer "smooth" utilities - CLIM spec operates on positions treating the
;;; input buffer as a vector. On the other hand Cluffer keeps each line as a
;;; separate entity, so we need to make things transparent and allow smooth
;;; transitioning between lines and addressing positions with an integer.

(defun cursor-previous-line (cursor)
  (let ((buf (cluffer:buffer cursor))
        (pos (1- (cluffer:line-number cursor))))
    (cluffer:find-line buf pos)))

(defun cursor-next-line (cursor)
  (let ((buf (cluffer:buffer cursor))
        (pos (1+ (cluffer:line-number cursor))))
    (cluffer:find-line buf pos)))

;;; Each node of the tree that holds the lines counts the lines and the items below it. A
;;; line ends with a newline, that is one more position.
(defun line-tree-size (node)
  (if node
      (+ (cluffer-standard-buffer::line-count node) (cluffer-standard-buffer::item-count node))
      0))

(defun cursor-linear-position (cursor)
  (let* ((line (cluffer:line cursor))
         (node (cluffer-internal:dock line)))
    (clump-binary-tree:splay node)
    (+ (line-tree-size (clump-binary-tree:left node))
       (cluffer:cursor-position cursor))))

(defun (setf cursor-linear-position) (new-position cursor)
  "Attach CURSOR at NEW-POSITION. A position outside the buffer leaves the cursor in its place."
  (loop with node = (cluffer-standard-buffer::contents (cluffer:buffer cursor))
        with position = new-position
        while node
        do (let* ((line (cluffer-internal:line node))
                  (before (line-tree-size (clump-binary-tree:left node)))
                  (end (+ before (cluffer:item-count line))))
             (cond ((< position before)
                    (setf node (clump-binary-tree:left node)))
                   ((<= position end)
                    (cluffer:detach-cursor cursor)
                    (cluffer:attach-cursor cursor line (- position before))
                    (clump-binary-tree:splay node)
                    (return (cluffer:cursor-position cursor)))
                   (t
                    (decf position (1+ end))
                    (setf node (clump-binary-tree:right node)))))))

;;; Peeking before and after cursor
(defun smooth-item-before-cursor (cursor)
  (cond ((cluffer:beginning-of-buffer-p cursor)
         (beep))
        ((cluffer:beginning-of-line-p cursor)
         #\newline)
        (t
         (cluffer:item-before-cursor cursor))))

(defun smooth-item-after-cursor (cursor)
  (cond ((cluffer:end-of-buffer-p cursor)
         (beep))
        ((cluffer:end-of-line-p cursor)
         #\newline)
        (t
         (cluffer:item-after-cursor cursor))))

;;; "Smooth" operations glide over line boundaries as if we had a linear buffer.

(defun smooth-forward-item (cursor)
  (cond ((cluffer:end-of-buffer-p cursor)
         (beep))
        ((cluffer:end-of-line-p cursor)
         (let ((next (cursor-next-line cursor)))
           (cluffer:detach-cursor cursor)
           (cluffer:attach-cursor cursor next)
           #\newline))
        (t
         (cluffer:forward-item cursor)
         (cluffer:item-before-cursor cursor))))

(defun smooth-backward-item (cursor)
  (cond ((cluffer:beginning-of-buffer-p cursor)
         (beep))
        ((cluffer:beginning-of-line-p cursor)
         (let ((prev (cursor-previous-line cursor)))
           (cluffer:detach-cursor cursor)
           (cluffer:attach-cursor cursor prev)
           (cluffer:end-of-line cursor)
           #\newline))
        (t
         (cluffer:backward-item cursor)
         (cluffer:item-after-cursor cursor))))

(defun smooth-delete-item (cursor)
  (cond ((cluffer:end-of-buffer-p cursor)
         (beep)
         nil)
        ((cluffer:end-of-line-p cursor)
         (cluffer:join-line cursor)
         #\newline)
        (t
         (let ((item (cluffer:item-after-cursor cursor)))
           (cluffer:delete-item cursor)
           item))))

(defun smooth-erase-item (cursor)
  (cond ((cluffer:beginning-of-buffer-p cursor)
         (beep)
         nil)
        ((cluffer:beginning-of-line-p cursor)
         (cluffer:join-line (cursor-previous-line cursor))
         #\newline)
        (t
         (let ((item (cluffer:item-before-cursor cursor)))
           (cluffer:erase-item cursor)
           item))))

(defun smooth-insert-item (cursor item)
  (if (eql item #\newline)
      (cluffer:split-line cursor)
      (cluffer:insert-item cursor item)))

(defun smooth-set-position (cursor destination &optional position)
  (etypecase destination
    (cluffer:line
     (if (cluffer:cursor-attached-p cursor)
         (unless (eq destination (cluffer:line cursor))
           (cluffer:detach-cursor cursor)
           (cluffer:attach-cursor cursor destination))
         (cluffer:attach-cursor cursor destination)))
    (cluffer:cursor
     (smooth-set-position cursor
                          (cluffer:line destination)
                          (cluffer:cursor-position destination)))
    (integer
     (setf (cursor-linear-position cursor) destination))
    (null
     #+ (or) (break "Null destination: ~a ~a." cursor destionation)))
  (when position
    (handler-case (setf (cluffer:cursor-position cursor) position)
      (cluffer:end-of-line ()
        (cluffer:end-of-line cursor)))))

(defun smooth-clean-buffer (buffer cursor)
  (smooth-beg-of-buffer buffer cursor)
  (handler-case (loop (smooth-delete-line cursor))
    (cluffer:end-of-buffer ()))
  (assert (= 1 (cluffer:line-count buffer)))
  (assert (= 0 (cluffer:item-count (cluffer:line cursor)))))

(defun smooth-beg-of-buffer (buffer cursor)
  (symbol-macrolet ((line0 (cluffer:find-line buffer 0)))
    (unless (zerop (cluffer:line-number cursor))
      (cluffer:detach-cursor cursor)
      (cluffer:attach-cursor cursor line0)))
  (cluffer:beginning-of-line cursor))

(defun smooth-end-of-buffer (buffer cursor)
  (let ((cline (cluffer:line cursor))
        (bline (cluffer:find-line buffer (1- (cluffer:line-count buffer)))))
    (unless (eq cline bline)
      (cluffer:detach-cursor cursor)
      (cluffer:attach-cursor cursor bline)))
  (cluffer:end-of-line cursor))

(defun smooth-move-line (buffer cursor offset)
  (let* ((lnum (+ (cluffer:line-number cursor) offset))
         (cpos (cluffer:cursor-position cursor))
         (lmax (1- (cluffer:line-count buffer)))
         (next (cluffer:find-line buffer (clamp lnum 0 lmax))))
    (cluffer:detach-cursor cursor)
    (handler-case (cluffer:attach-cursor cursor next cpos)
      (cluffer:end-of-line ()
        (cluffer:attach-cursor cursor next)
        (cluffer:end-of-line cursor)))))

(defun smooth-warp-line (buffer cursor offset)
  (let* ((lnum (+ (cluffer:line-number cursor) offset))
         (cpos (cluffer:cursor-position cursor))
         (lcnt (cluffer:line-count buffer))
         (next (cluffer:find-line buffer (mod lnum lcnt))))
    (cluffer:detach-cursor cursor)
    (handler-case (cluffer:attach-cursor cursor next cpos)
      (cluffer:end-of-line ()
        (cluffer:attach-cursor cursor next)
        (cluffer:end-of-line cursor)))))

(defun smooth-jump-line (buffer cursor lnum)
  (let* ((lmax (1- (cluffer:line-count buffer)))
         (next (cluffer:find-line buffer (clamp lnum 0 lmax))))
    (cluffer:detach-cursor cursor)
    (cluffer:attach-cursor cursor next 0)))

(defun smooth-delete-line (cursor)
  (if (cluffer:end-of-line-p cursor)
      (cluffer:join-line cursor)
      (handler-case (loop (cluffer:delete-item cursor))
        (cluffer:end-of-line ()))))

(defun smooth-kill-line (cursor)
  (prog1 (if (cluffer:end-of-line-p cursor)
             (vector #\newline)
             (copy-seq (cluffer:items cursor :start (cluffer:cursor-position cursor))))
    (smooth-delete-line cursor)))

(defun smooth-delete-input (slide)
  (loop with lcursor = (lcursor slide)
        with rcursor = (rcursor slide)
          initially (assert (cursor<= lcursor rcursor))
        while (cursor< lcursor rcursor)
        do (smooth-delete-item lcursor)))

(defun smooth-insert-input (cursor items &key start end)
  ;; This "insert" splits the line on a newline character.
  (loop for idx from (or start 0) below (or end (length items))
        for item = (aref items idx)
        do (smooth-insert-item cursor item)))

(defun smooth-insert-line (cursor items &key start end)
  ;; This "insert" keeps a newline character as an item of the line.
  (loop for idx from (or start 0) below (or end (length items))
        for item = (aref items idx)
        do (cluffer:insert-item cursor item)))

(defun smooth-replace-input (slide items &rest args &key start end)
  (declare (ignore start end))
  (loop with lcursor = (lcursor slide)
        with rcursor = (rcursor slide)
          initially (assert (cursor<= lcursor rcursor))
        while (cursor< lcursor rcursor)
        do (smooth-delete-item lcursor)
        finally (apply #'smooth-insert-input rcursor items args)))

(defun smooth-replace-line (slide items &rest args &key start end)
  (declare (ignore start end))
  (loop with lcursor = (lcursor slide)
        with rcursor = (rcursor slide)
          initially (assert (cursor<= lcursor rcursor))
        while (cursor< lcursor rcursor)
        do (smooth-delete-item lcursor)
        finally (apply #'smooth-insert-line rcursor items args)))

;;; Finding words and s-expressions. These functions work on the vector of all
;;; items in a buffer, where a line break is a #\newline, so an index in the
;;; vector is a linear cursor position. Scanners take a position and a
;;; direction, and return the position after the thing that comes next, or NIL
;;; when there is none.

(defun buffer-items (buffer)
  (let ((vector (make-array 0 :fill-pointer t :adjustable t)))
    (map-over-items (lambda (item) (vector-push-extend item vector)) buffer)
    vector))

(defun items-limit (items backward)
  (if backward 0 (length items)))

(defun next-item (items position backward)
  (aref items (if backward (1- position) position)))

(defun skip-items-if (predicate items position backward)
  (loop with limit = (items-limit items backward)
        until (or (= position limit)
                  (not (funcall predicate (next-item items position backward))))
        do (incf position (if backward -1 1))
        finally (return position)))

(defun word-item-p (item)
  (and (characterp item) (alphanumericp item)))

(defun scan-word (items position backward)
  (let ((start (skip-items-if (complement #'word-item-p) items position backward)))
    (unless (= start (items-limit items backward))
      (skip-items-if #'word-item-p items start backward))))

(defun blank-item-p (item)
  (or (typep item 'noise-string)
      (and (characterp item)
           (find item '(#\space #\newline #\tab #\page #\return)))))

(defun atom-item-p (item)
  (or (word-item-p item)
      (and (characterp item) (find item "-*+:"))))

(defun skip-expression-prefix (items position)
  "Skips quotes, commas and the dispatching part of a sharpsign macro."
  (flet ((at-p (offset characters)
           (let ((index (+ position offset)))
             (and (< index (length items))
                  (find (aref items index) characters)))))
    (loop (cond ((at-p 0 "'`") (incf position))
                ((at-p 0 ",") (incf position (if (at-p 1 "@") 2 1)))
                ((and (at-p 0 "#") (< (1+ position) (length items)))
                 (incf position (if (at-p 1 "(") 1 2)))
                (t (return position))))))

(defun scan-delimited (items position backward)
  "Scans to the next occurence of the delimiter at POSITION."
  (let* ((step (if backward -1 1))
         (delimiter (next-item items position backward))
         (inside (+ position step))
         (end (skip-items-if (lambda (item) (not (eql item delimiter)))
                             items inside backward)))
    (if (= end (items-limit items backward))
        nil
        (+ end step))))

(defun scan-list (items position backward)
  (loop with limit = (items-limit items backward)
        with depth = 0
        with (open close) = (if backward '(#\) #\() '(#\( #\)))
        until (= position limit)
        do (let* ((item (next-item items position backward))
                  (delimited-end (and (member item '(#\" #\|))
                                      (scan-delimited items position backward))))
             (cond ((eql item open) (incf depth))
                   ((eql item close) (decf depth)))
             (setf position (or delimited-end (+ position (if backward -1 1))))
             (when (zerop depth)
               (return position)))
        finally (return limit)))

(defun scan-atom (items position backward)
  (flet ((object-p (item) (not (or (characterp item) (blank-item-p item)))))
    (let* ((limit (items-limit items backward))
           (start (skip-items-if (lambda (item)
                                   (not (or (atom-item-p item) (object-p item))))
                                 items position backward)))
      (cond ((= start limit)
             limit)
            ((object-p (next-item items start backward))
             (+ start (if backward -1 1)))
            (t
             (skip-items-if #'atom-item-p items start backward))))))

(defun scan-sexp (items position backward)
  (let ((limit (items-limit items backward))
        (start (skip-items-if #'blank-item-p items position backward)))
    (unless (= start limit)
      (unless backward
        (setf start (skip-expression-prefix items start))
        (when (= start limit)
          (return-from scan-sexp limit)))
      (let ((item (next-item items start backward)))
        (cond ((member item '(#\" #\|))
               (or (scan-delimited items start backward) limit))
              ((eql item (if backward #\) #\())
               (scan-list items start backward))
              (t
               (scan-atom items start backward)))))))

(defun scan-repeatedly (scanner items position count)
  "Applies SCANNER |COUNT| times, backward when COUNT is negative, or as many
times as it finds something."
  (loop repeat (abs count)
        for next = (funcall scanner items position (minusp count))
        while next do (setf position next)
        finally (return position)))

(defun smooth-replace-region (cursor start end items)
  "Replaces the items from START to END and leaves CURSOR after the new ones."
  (setf (cursor-linear-position cursor) start)
  (loop repeat (- end start) do (smooth-delete-item cursor))
  (smooth-insert-input cursor items))

;;; Reading the number of a line moves it to the root of the tree. When two lines are
;;; compared again and again, only the first one is moved, and the other one is near it.
(defun line-compare (line-1 line-2)
  "-1, 0 or 1 when LINE-1 is before, the same as or after LINE-2."
  (if (eq line-1 line-2)
      0
      (let ((root (cluffer-internal:dock line-1)))
        (clump-binary-tree:splay root)
        (loop repeat 8
              for node = (cluffer-internal:dock line-2) then parent
              for parent = (clump-binary-tree:parent node)
              when (eq parent root)
                return (if (eq node (clump-binary-tree:left root)) 1 -1)
              while parent
              finally (return (signum (- (cluffer:line-number line-1)
                                         (cluffer:line-number line-2))))))))

;;; This DWIM operator compares line and cursor positions. When a cursor is
;;; compared with a line then 0 means "attached to a line". [-1 0 +1]
(defun cursor-compare (c1 c2)
  (flet ((line (object)
           (if (typep object 'cluffer:line) object (cluffer:line object))))
    (cond ((let ((order (line-compare (line c1) (line c2))))
             (unless (zerop order) order)))
          ((or (typep c1 'cluffer:line)
               (typep c2 'cluffer:line))
           0)
          ((let ((p1 (cluffer:cursor-position c1))
                 (p2 (cluffer:cursor-position c2)))
             (cond ((< p1 p2) -1)
                   ((> p1 p2) +1)
                   (t          0)))))))

(macrolet ((defcmp (name cmp val)
             `(defun ,name (c1 c2)
                (,cmp (cursor-compare c1 c2) ,val))))
  (defcmp cursor< = -1)
  (defcmp cursor> = +1)
  (defcmp cursor= =  0)
  (defcmp cursor<= /= +1)
  (defcmp cursor>= /= -1))

;;; Another DWIM operator. A slide may be compared with a cursor, a line or with
;;; an another slide. The result is more nuanced because objects may partially
;;; overlap:
;;;
;;; [-3] - s1 strict before s2
;;; [-2] - s1 starts before s2 and ends inside s2
;;; [-1] - s1 starts before s2 and ends after s2 (contains)
;;; [ 0] - s1 and s2 denote the same region
;;; [+1] - s1 is contained in s2
;;; [+2] - s1 starts inside s2 and ends after s2
;;; [+3] - s1 strict after s2
;;;
;;; This function is used by text gadgets (as of 2025-08-18).
(defun slide-compare (s1 s2 &aux free)
  (flet ((get-position (obj)
           (etypecase obj
             (buffer-slide   (values (lcursor obj) (rcursor obj)))
             (cluffer:cursor (values obj obj))
             (cluffer:line
              (let* ((slide (make-buffer-slide obj))
                     (count (cluffer:item-count obj))
                     (lcursor (lcursor slide))
                     (rcursor (rcursor slide)))
                (push slide free)
                (setf (cluffer:cursor-position lcursor) 0
                      (cluffer:cursor-position rcursor) count)
                (values lcursor rcursor)))))
         (strict= (q x y z)
           (if (and (cursor= q y) (cursor= x z))
               0
               nil))
         (inside= (q x y z)
           (cond ((and (cursor<= q y) (cursor<= z x)) -1) ; [q {y z} x]
                 ((and (cursor<= y q) (cursor<= x z)) +1) ; {y [q x] z}
                 (t nil)))
         (strict< (q x y z)
           (cond ((cursor<= x y) -3)          ; {q x} [y z]
                 ((cursor<= z q) +3)          ; [y z] {q x}
                 (nil)))
         (inside< (q x y z)
           (cond ((and (cursor<= q y) (cursor<= x z)) -2) ; {q [y x} z]
                 ((and (cursor<= y q) (cursor<= z x)) +2) ; [y {q z] x}
                 (nil))))
    (multiple-value-bind   (a b) (get-position s1)
      (multiple-value-bind (c d) (get-position s2)
        (unwind-protect (or (strict= a b c d)
                            (inside= a b c d)
                            (strict< a b c d)
                            (inside< a b c d)
                            (error "It is a miracle!"))
          (mapc #'detach-mark free))))))

#+ (or)
(defun map-over-slides-in-line (function line slides)
  (error "not yet implemented"))

;;; The continuation is expected to accept START and END arguments.
(defun map-over-lines-with-slides (function buffer slides)
  (let ((slides (remove-if-not #'mark-attached-p slides))
        (active '()))
    ;; Activation happens when the left cursor is on the same line as the
    ;; processed line. Deactivation happens similarily for the right cursor.
    (labels ((reactivate (op slide)
               (ecase op
                 (:add (push slide active))
                 (:del (setf active (delete slide active)
                             slides (delete slide slides)))))
             (butcher-line (line)
               ;; Why does it remind me a polygon triangulation? Ah, because
               ;; we compute monotonous segments. How cool is that?
               (loop for slide in slides
                     for lcursor = (lcursor slide)
                     for rcursor = (rcursor slide)
                     when (cursor= lcursor line)
                       collect (list (cluffer:cursor-position lcursor)
                                     :add slide lcursor)
                     when (cursor= rcursor line)
                       collect (list (cluffer:cursor-position rcursor)
                                     :del slide rcursor)))
             (process-line (line)
               (loop with start = 0
                     with end = (cluffer:item-count line)
                     for (pos op sel) in (butcher-line line)
                     do (cond
                          ((= pos start)
                           (reactivate op sel))
                          ((> pos start)
                           (funcall function line start pos active)
                           (setf start pos)
                           (reactivate op sel)))
                     finally
                        ;; - (zerop start) means "function not called yet"
                        ;; - (/= start end) implies the line reminder
                        (when (or (zerop start) (/= start end))
                          (funcall function line start end active)))))
      (map-over-lines #'process-line buffer))))

;;; Operations on cluffer's buffer and line instances.

(defun map-over-items (function slice)
  (flet ((map-line (line)
           (loop for item across (cluffer:items line) do
             (funcall function item))
           (unless (cluffer:last-line-p line)
             (funcall function #\newline)))
         (map-slide (line &key start (end nil endp))
           (orf start 0)
           (orf end (cluffer:item-count line))
           (loop with items = (cluffer:items line)
                 for index from start below end
                 for item = (aref items index) do
                   (funcall function item))
           (unless endp
             (funcall function #\newline))))
    (etypecase slice
      (cluffer:buffer
       (map-over-lines #'map-line slice))
      (cluffer:line
       (map-line slice))
      (buffer-slide
       (map-over-slide #'map-slide slice)))))

;;; The lines are in a binary tree. The one after a line is found from its node, whatever shape
;;; the tree has got meanwhile, while a search from the root may pass all lines.
(defun next-line-node (node)
  (if-let ((right (clump-binary-tree:right node)))
    (loop for next = right then left
          for left = (clump-binary-tree:left next)
          while left
          finally (return next))
    (loop for child = node then parent
          for parent = (clump-binary-tree:parent child)
          while parent
          when (eq child (clump-binary-tree:left parent))
            return parent)))

(defun map-over-numbered-lines (function buffer start end)
  "Call FUNCTION with each line from number START to below END, and its number. When FUNCTION
edits the buffer, the next line is the one that has the next number then, if there still is one."
  (loop with line = nil
        with time = nil
        for number from start below end
        for now = (cluffer-standard-buffer::current-time buffer)
        while (< number (cluffer:line-count buffer))
        do (setf line (if (eql now time)
                          (cluffer-internal:line (next-line-node (cluffer-internal:dock line)))
                          (cluffer:find-line buffer number))
                 time now)
           (funcall function line number)))

(defun map-over-lines (function buffer)
  (flet ((map-line (line number)
           (declare (ignore number))
           (funcall function line)))
    (declare (dynamic-extent (function map-line)))
    (map-over-numbered-lines #'map-line buffer 0 (cluffer:line-count buffer))))

(defun map-over-slide (function slide)
  (when (mark-attached-p slide)
    (let* ((lcursor (lcursor slide))
           (rcursor (rcursor slide))
           (first (cluffer:line-number lcursor))
           (last (cluffer:line-number rcursor))
           (start (cluffer:cursor-position lcursor))
           (end (cluffer:cursor-position rcursor)))
      (flet ((map-line (line number)
               (apply function line `(,@(and (= number first) `(:start ,start))
                                      ,@(and (= number last) `(:end ,end))))))
        (declare (dynamic-extent (function map-line)))
        (map-over-numbered-lines #'map-line (cluffer:buffer lcursor) first (1+ last))))))

(defun write-items (items stream &key start end)
  (loop for index from (or start 0) below (or end (length items))
        for item = (aref items index) do
          (typecase item
            (character
             (write-char item stream))
            (accept-result
             (princ (accept-result-string item) stream))
            (noise-string
             nil)
            (otherwise
             (format stream "#<??? ~s>" item)))))

(defun string-from-items (items &rest args &key start end)
  (declare (ignore start end))
  (with-output-to-string (stream)
    (apply #'write-items items stream args)))

(defun line-string (line &rest args &key start end)
  (declare (ignore start end))
  (apply #'string-from-items (cluffer:items line) args))

(defun slide-string (slide)
  (when (mark-attached-p slide)
    (with-output-to-string (stream)
      (flet ((add-line (line &rest args &key start end)
               (declare (ignore start))
               (princ (apply #'line-string line args) stream)
               (unless end
                 (terpri stream))))
        (declare (dynamic-extent (function add-line)))
        (map-over-slide #'add-line slide)))))

(defun slide-items (slide)
  (if (and (mark-attached-p slide)
           (not (cursor= (lcursor slide) (rcursor slide))))
      (let ((vector (make-array 0 :fill-pointer t :adjustable t)))
        (flet ((vec-push (item) (vector-push-extend item vector)))
          (map-over-items #'vec-push slide))
        vector)
      #()))

;;; Like slide-items, but skips noise strings and unpacks accept results.
(defun slide-items* (slide)
  (if (and (mark-attached-p slide)
           (not (cursor= (lcursor slide) (rcursor slide))))
      (let ((vector (make-array 0 :fill-pointer t :adjustable t)))
        (labels ((vec-insert (item)
                   (typecase item
                     (character
                      (vector-push-extend item vector))
                     (vector
                      (map nil #'vec-insert item))
                     (accept-result
                      (vec-insert (accept-result-items item))))))
          (map-over-items #'vec-insert slide))
        vector)
      #()))
