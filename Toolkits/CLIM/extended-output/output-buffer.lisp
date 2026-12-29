;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2023 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; The implementation of displaying and drawing of the "text" buffer. Here we
;;; implement things like the text direction, margins and line wrapping. This is
;;; a common abstraction used by SEOS and Gadgets. We take a loose definition of
;;; the word "text" to mean "a sequence of things" (not necessarily a string).

(in-package #:climi)

(deftype h-direction () `(member :left-to-right :right-to-left))
(deftype v-direction () `(member :top-to-bottom :bottom-to-top))
(deftype *-direction () `(or h-direction v-direction))

(defvar +default-margins+
  `(:left   (:absolute 5)
    :top    (:absolute 5)
    :right  (:relative 5)
    :bottom (:relative 5)))

(defclass standard-page-layout ()
  (;; Margins are used to compute the page region.
   (sheet :initarg :sheet :reader layout-sheet :type sheet)
   (margins :initarg :margins :reader layout-text-margins :type margin-spec)
   (last-viewport :initform +nowhere+ :accessor layout-last-viewport)
   ;; The page is characterized its region, directions and overflow policy.
   (page-region :initarg :page-region :accessor layout-page-region)
   (line-direction :initarg :line-direction :accessor layout-line-direction)
   (page-direction :initarg :page-direction :accessor layout-page-direction)
   (eol-action :initarg :end-of-line-action :accessor layout-end-of-line-action)
   (eop-action :initarg :end-of-page-action :accessor layout-end-of-page-action)
   (vspace :initarg :vertical-spacing :accessor layout-vertical-spacing)
   (hspace :initarg :horizontal-spacing :accessor layout-horizontal-spacing))
  (:default-initargs :page-region (make-bounding-rectangle 0 0 100 100)))

(defmethod shared-initialize :after ((instance standard-page-layout)
                                     slot-names &key text-margins text-margin)
  (declare (ignore slot-names))
  (let* ((right-margin (and text-margin `(:right (:absolute ,text-margin))))
         (defaults (normalize-margin-spec right-margin +default-margins+)))
    (setf (slot-value instance 'margins)
          (normalize-margin-spec text-margins defaults))))

(defun page-kept-p (layout)
  "Whether the page of LAYOUT stays when the same margins are set again. A space in characters and
the width of a page without end depend on the text style of the moment, a space in lines on the
page before."
  (and (not (eq (layout-last-viewport layout) +everywhere+))
       (loop for (nil (nil space)) on (layout-text-margins layout) by #'cddr
             always (numberp space))))

(defmethod (setf layout-text-margins) (margins (self standard-page-layout))
  (let ((old (layout-text-margins self)))
    (unless (and (equal old margins) (page-kept-p self))
      (let ((new (normalize-margin-spec margins old)))
        (setf (layout-last-viewport self) +nowhere+)
        (unless (equal old new)
          (setf (slot-value self 'margins) new))))
    margins))

(defun page-sheet-region (sheet)
  "The region of the page, which starts at the origin wherever SHEET is scrolled to."
  (sheet-region (or (pane-viewport sheet) sheet)))

(defmethod layout-page-region :before ((self standard-page-layout))
  (let* ((sheet (layout-sheet self))
         (last-viewport (layout-last-viewport self))
         (current-viewport (page-sheet-region sheet)))
    (unless (region-equal last-viewport current-viewport)
      (setf (layout-last-viewport self) current-viewport)
      (recompute-page-region sheet))))

(defun recompute-page-region (stream)
  (flet ((fallback-dimensions ()
           (let* ((text-style (medium-text-style stream))
                  (chw (text-style-width  text-style stream))
                  (chh (text-style-height text-style stream)))
             (make-rectangle* 0 0 (* 80 chw) (* 43 chh)))))
    (let ((region (page-sheet-region stream))
          (cached (stream-page-region stream)))
      (with-bounding-rectangle* (x1 y1 x2 y2)
          (if (region-equal region +everywhere+)
              (fallback-dimensions)
              region)
        (macrolet ((thunk (margin edge sign orientation)
                     `(if (eql (first ,margin) :absolute)
                          (parse-space stream (second ,margin) ,orientation)
                          (,sign ,edge (parse-space stream (second ,margin) ,orientation)))))
          (destructuring-bind (&key left top right bottom) (stream-text-margins stream)
            (let ((left-edge (thunk left x1 + :horizontal))
                  (top-edge (thunk top y1 + :vertical)))
              (setf cached (make-bounding-rectangle
                            left-edge top-edge
                            (max left-edge (thunk right x2 - :horizontal))
                            (max top-edge (thunk bottom y2 - :vertical)))
                    (stream-page-region stream) cached)
              cached)))))))

(defun invoke-with-temporary-page (stream continuation &key margins (move-cursor t))
  (flet ((do-it ()
           (letf (((stream-text-margins stream) margins))
             (funcall continuation stream))))
    (if move-cursor
        (do-it)
        (multiple-value-bind (cx cy) (stream-cursor-position stream)
          (unwind-protect (do-it)
            (setf (stream-cursor-position stream) (values cx cy)))))))

(defmacro with-temporary-margins
    ((stream &rest args
      &key (move-cursor t) (left nil lp) (right nil rp) (top nil tp) (bottom nil bp))
     &body body)
  (declare (ignore move-cursor))
  (nest
   (with-stream-designator (stream '*standard-output*))
   (with-keywords-removed (args (:left :right :top :bottom)))
   (with-gensyms (stream-arg continuation margins)
     `(flet ((,continuation (,stream-arg)
               (declare (ignore ,stream-arg))
               ,@body))
        (declare (dynamic-extent #',continuation))
        (let (,margins)
          ,@(collect (margin)
              (when lp (margin `(setf (getf ,margins :left) ,left)))
              (when rp (margin `(setf (getf ,margins :right) ,right)))
              (when tp (margin `(setf (getf ,margins :top) ,top)))
              (when bp (margin `(setf (getf ,margins :bottom) ,bottom)))
              (margin))
          (invoke-with-temporary-page ,stream #',continuation :margins ,margins ,@args))))))

(defun invoke-with-pristine-viewport (sheet cont)
  (stream-close-text-output-record sheet)
  (let ((cursor (stream-text-cursor sheet)))
    (letf (((stream-text-margins sheet) '(:left   (:absolute 0)
                                          :top    (:absolute 0)
                                          :right  (:relative 0)
                                          :bottom (:relative 0))))
      (letf (((cursor-visibility cursor) (cursor-visibility cursor))
             ((cursor-position cursor) (stream-cursor-initial-position sheet))
             ((cursor-offset cursor) (values 0 0))
             ((cursor-extent cursor) (values 0 0))
             ((cursor-line-size cursor) 0)
             ((cursor-used-line cursor) nil)
             ((cursor-line-texts cursor) '())
             ((cursor-first-baseline cursor) nil))
        (multiple-value-prog1 (funcall cont sheet)
          (stream-close-text-output-record sheet))))))

(defmacro with-pristine-viewport ((stream) &body body)
  (let ((cont (gensym)))
    `(flet ((,cont (,stream)
              (declare (ignorable ,stream))
              ,@body))
       (declare (dynamic-extent (function ,cont)))
       (invoke-with-pristine-viewport ,stream (function ,cont)))))



(defun stream-cursor-initial-position (sheet)
  (with-bounding-rectangle* (x1 y1 x2 y2) (stream-page-region sheet)
    (let ((x0 x1) (y0 y1))
      (ecase (stream-line-direction sheet)
        (:left-to-right (setf x0 x1))
        (:right-to-left (setf x0 x2))
        (:top-to-bottom (setf y0 y1))
        (:bottom-to-top (setf y0 y2)))
      (ecase (stream-page-direction sheet)
        (:top-to-bottom (setf y0 y1))
        (:bottom-to-top (setf y0 y2))
        (:left-to-right (setf x0 x1))
        (:right-to-left (setf x0 x2)))
      (values x0 y0))))

(defun stream-cursor-final-position (sheet)
  (with-bounding-rectangle* (x1 y1 x2 y2) (stream-page-region sheet)
    (let ((xn x2) (yn y2))
      (ecase (stream-line-direction sheet)
        (:left-to-right (setf xn x2))
        (:right-to-left (setf xn x1))
        (:top-to-bottom (setf yn y2))
        (:bottom-to-top (setf yn y1)))
      (ecase (stream-page-direction sheet)
        (:top-to-bottom (setf yn y2))
        (:bottom-to-top (setf yn y1))
        (:left-to-right (setf xn x2))
        (:right-to-left (setf xn x1)))
      (values xn yn))))

(defun stream-line-margin (sheet)
  (ecase (stream-line-direction sheet)
    ((:left-to-right :right-to-left)
     (bounding-rectangle-width (stream-page-region sheet)))
    ((:top-to-bottom :bottom-to-top)
     (bounding-rectangle-height (stream-page-region sheet)))))

(defun stream-text-offset (sheet cursor)
  (multiple-value-bind (cx cy) (cursor-position cursor)
    (with-bounding-rectangle* (x1 y1 x2 y2) (stream-page-region sheet)
      (ecase (stream-line-direction sheet)
        (:left-to-right (- cx x1))
        (:right-to-left (- x2 cx))
        (:top-to-bottom (- cy y1))
        (:bottom-to-top (- y2 cy))))))

(defun stream-line-offset (stream)
  "STREAM-TEXT-OFFSET of the cursor of STREAM. The left edge of the page does not depend on the size
of the sheet, so a line from left to right does not ask whether that has changed."
  (let ((layout (stream-page-layout stream))
        (cursor (stream-text-cursor stream)))
    (if (and (eq (layout-line-direction layout) :left-to-right)
             (not (eq (layout-last-viewport layout) +nowhere+)))
        (- (cursor-position cursor)
           (bounding-rectangle-min-x (slot-value layout 'page-region)))
        (stream-text-offset stream cursor))))

;;; To measure the text line metrics CLIM II defines the function TEXT-SIZE
;;; which returns values:
;;;
;;; - WIDTH, HEIGHT - total dimensions of the record. Not to be confused with
;;; the bounding rectangle, "a" and "A" have the same height under this metric
;;; - CURSOR-DX, CURSOR-DY - the final position of the cursor; CURSOR-DY is
;;; specified to be 0 unless there is a line break
;;; - HORIZONTAL-BASELINE - the horizontal baseline of the string
;;;
;;; That specification has a few problems. Most notably it assumes that the line
;;; and the page directions are :LEFT-TO-RIGHT and :TOP-TO-BOTTOM. HORIZONTAL
;;; baseline helps to understand where is the origin in horizontal lines, but
;;; there's no such indicator for vertical lines. Moreover it does not account
;;; for graphics that do not move the cursor (c.f WITH-ROOM-FOR-GRAPHICS).
;;;
;;; We change this specification to enable the multidirectional pages and
;;; graphics in a mostly compatible manner.
;;;
;;; - WIDTH, HEIGHT - total dimensions of the object (bearings included)
;;; - RIGHT, BOTTOM - distance from the origin to the right/bottom edge
;;; - CURSOR-DX, CURSOR-DY - cursor advancement on horizontal/vertical line
;;;
;;; Consider the following examples:
;;;
;;;   ;; metrics: (values 50 90 20 40 20 40)
;;;   (with-room-for-graphics (s :first-quadrant nil :move-cursor t)
;;;     (draw-rectangle* s -30 -50 20 40))
;;;
;;;   ;; metrics: (values 50 90 20 40 0 0)
;;;   (with-room-for-graphics (s :first-quadrant nil :move-cursor nil)
;;;     (draw-rectangle* s -30 -50 20 40))
;;;
;;; Metrics are used differently depending on the line orientation and
;;; direction. For example in horizontal lines CURSOR-DY is ignored.
(defgeneric text-metrics (sheet object &key &allow-other-keys))

(defmethod text-metrics (sheet item &key)
  (declare (ignore sheet))
  ;; Here we may decide on padding in the future.
  (with-bounding-rectangle* (:x2 x2 :y2 y2 :width w :height h) item
    (values w h x2 y2 x2 y2)))

(defmethod text-metrics (sheet (record string) &rest args)
  (multiple-value-bind (xmin ymin xmax ymax dx dy)
      (apply #'text-bounding-rectangle* sheet record args)
    (declare (ignore dy))
    (let ((w (- xmax xmin))
          (h (- ymax ymin)))
      (values w h xmax ymax (abs dx) h))))

;;; The main difference between graphics and LTR text recrods is that a graphic
;;; may extend in any direction - for example a circle C=[0,0], R=10. When the
;;; cursor does not move, then it should overlap with elements before and after
;;; the cursor; otherwise it should be added between them without any overlap.
;;; This behavior, when we implement text directions in paragraphs, should be
;;; generalized to text records too. -- jd 2026-03-18
(defmethod text-metrics (sheet (record output-record) &key)
  (declare (ignore sheet))
  ;; Here we may decide on padding in the future.
  (with-bounding-rectangle* (:x2 x2 :y2 y2 :width w :height h) record
    (multiple-value-bind (x0 y0) (output-record-offset record)
      (let ((after (- x2 x0))
            (below (- y2 y0)))
        (if (get-property record :move-cursor t)
            (values w h after below w h)
            (values 0 0 0 0 0 0))))))

(defmethod text-metrics (sheet (record draw-text-output-record) &rest args)
  (let ((string (slot-value record 'string))
        (text-style (graphics-state-text-style record)))
    (apply #'text-metrics sheet string :text-style text-style args)))

(defun tab-metrics (sheet record advance)
  "The values of TEXT-METRICS for the tab RECORD if it is ADVANCE wide."
  (multiple-value-bind (width height after below)
      (text-metrics sheet " " :text-style (graphics-state-text-style record))
    (ecase (graphics-state-line-direction record)
      (:left-to-right (values advance height advance below advance height))
      (:right-to-left (values advance height 0 below advance height))
      (:top-to-bottom (values width advance after advance 0 advance))
      (:bottom-to-top (values width advance after 0 0 advance)))))

(defmethod text-metrics (sheet (record tab-output-record) &key (start 0) end)
  (if (< start (or end 1))
      (tab-metrics sheet record (tab-advance record))
      (values 0 0 0 0 0 0)))

;;; The compound line size of multiple elements. This is tricky, because the
;;; embedded line may have a different direction from the parent. The page
;;; direction is irrelevant because we always return the same maximized values.
(defmethod text-metrics (sheet (object vector) &key start end line-direction)
  (orf start 0) (orf end (length object))
  (when (>= start end)
    (return-from text-metrics (values 0 0 0 0 0 0)))
  (orf line-direction :left-to-right)
  (let ((sum-w 0) (sum-h 0)
        (max-l 0) (max-t 0)
        (max-r 0) (max-b 0)
        (record-0 (aref object start))
        (record-1 (aref object (1- end)))
        r0-before r0-above
        r1-before r1-above)
    (flet ((add-record (record)
             (multiple-value-bind (width height after below)
                 (text-metrics sheet record)
               (let ((hbase (- height below))
                     (vbase (- width after)))
                 (incf sum-w width) (incf sum-h height)
                 (maxf max-l hbase) (maxf max-t vbase)
                 (maxf max-r after) (maxf max-b below)
                 (values hbase vbase)))))
      (multiple-value-setq (r0-before r0-above)
        (add-record record-0))
      (loop for idx from (1+ start) below (1- end)
            do (add-record (aref object idx)))
      (multiple-value-setq (r1-before r1-above)
        (add-record record-1)))
    (let ((ln-before max-l) (ln-above  max-t)
          (ln-after  max-r) (ln-below  max-b))
      (ecase line-direction
        (:left-to-right
         (setf ln-before r0-before)
         (setf ln-after (- sum-w ln-before)))
        (:right-to-left
         (setf ln-before r1-before)
         (setf ln-after (- sum-w ln-before)))
        (:top-to-bottom
         (setf ln-above r0-above)
         (setf ln-below (- sum-h ln-above)))
        (:bottom-to-top
         (setf ln-above r1-above)
         (setf ln-below (- sum-h ln-above))))
      (values sum-w sum-h ln-after ln-below ln-after ln-below))))

;;; Going generally over the text displayed output record is even more tricky,
;;; becaue neighboring chunks may be text records so that the kerning applies.
(defmethod text-metrics (sheet (record standard-text-displayed-output-record)
                         &key (start 0) end line-direction (line-offset 0))
  (orf line-direction :left-to-right)
  (let ((sum-w 0) (sum-h 0)
        (max-l 0) (max-t 0)
        (max-r 0) (max-b 0)
        (cur-x 0) (cur-y 0)
        r0-before r0-above
        r1-before r1-above
        ;; Combining neighbors
        current-string
        current-tstyle)
    (labels ((finish-string ()
               (when current-tstyle
                 (process current-string :start 0 :text-style current-tstyle)
                 (setf current-tstyle nil)
                 (setf (fill-pointer current-string) 0)))
             (process (chunk &rest args)
               (multiple-value-call #'add-metrics (apply #'text-metrics sheet chunk args)))
             (process-tab (chunk)
               (let ((distance (ecase (graphics-state-line-direction chunk)
                                 ((:left-to-right :right-to-left) cur-x)
                                 ((:top-to-bottom :bottom-to-top) cur-y))))
                 (multiple-value-call #'add-metrics
                   (tab-metrics sheet chunk
                                (tab-advance-at sheet chunk (+ line-offset distance))))))
             (add-metrics (width height after below dx dy)
               (let ((hbase (- height below))
                     (vbase (- width after)))
                 (incf cur-x dx)    (incf cur-y dy)
                 (incf sum-w width) (incf sum-h height)
                 (maxf max-l hbase) (maxf max-t vbase)
                 (maxf max-r after) (maxf max-b below)
                 (when (null r0-before)
                   (setf r0-before hbase)
                   (setf r0-above vbase))
                 (setf r1-before hbase)
                 (setf r1-above vbase)
                 (values hbase vbase)))
             (combine (chunk beg fin)
               (when (tab-output-record-p chunk)
                 (finish-string)
                 (return-from combine (process-tab chunk)))
               (if (typep chunk 'draw-text-output-record)
                   (let ((tstyle (graphics-state-text-style chunk))
                         (string (slot-value chunk 'string)))
                     (cond
                       ((null current-tstyle)
                        (setf current-tstyle tstyle
                              current-string (create-string string beg fin)))
                       ((equals current-tstyle tstyle)
                        (append-string current-string string beg fin))
                       (t
                        (finish-string)
                        (setf current-tstyle tstyle)
                        (append-string current-string string beg fin))))
                   (progn
                     (finish-string)
                     (process chunk)))))
      (map-over-text-chunks
       (lambda (chunk beg fin off)
         (declare (ignore off))
         (combine chunk beg fin))
       record :start start :end end)
      (finish-string))
    (unless r0-before
      (return-from text-metrics
        (values 0 0 0 0 0 0)))
    (let ((ln-before max-l) (ln-above  max-t)
          (ln-after  max-r) (ln-below  max-b))
      (ecase line-direction
        (:left-to-right
         (setf ln-before r0-before)
         (setf ln-after (- sum-w ln-before)))
        (:right-to-left
         (setf ln-before r1-before)
         (setf ln-after (- sum-w ln-before)))
        (:top-to-bottom
         (setf ln-above r0-above)
         (setf ln-below (- sum-h ln-above)))
        (:bottom-to-top
         (setf ln-above r1-above)
         (setf ln-below (- sum-h ln-above))))
      (values sum-w sum-h ln-after ln-below cur-x cur-y))))


(defvar *line-break-step* 128
  "How many characters are measured at first to find the end of a line.")

;;; FIXME plug UAX-14 here.
;;; FIXME trailing spaces should not count to the size.
(defun stream-text-break (sheet cursor record start fresh-line-p)
  (let ((margin (stream-line-margin sheet))
        (offset (stream-text-offset sheet cursor))
        (length (text-output-record-length record))
        (direction (stream-line-direction sheet))
        (strategy (line-break-strategy sheet)))
    (labels ((advance (index)
               (multiple-value-bind (ws hs after below dx dy)
                   (text-metrics sheet record :start start :end index :line-offset offset)
                 (declare (ignore ws hs after below))
                 (ecase direction
                   ((:left-to-right :right-to-left) dx)
                   ((:top-to-bottom :bottom-to-top) dy))))
             (break-after-p (elt)
               (if (listp strategy)
                   (member elt strategy)
                   (member elt '(#\space #\tab))))
             (last-word-break (end)
               (let ((word-break nil) (object-break nil))
                 (map-over-text-items
                  (lambda (elt index)
                    (cond ((break-after-p elt)
                           (setf word-break (1+ index)))
                          ((not (characterp elt))
                           (setf object-break (1+ index)))))
                  record :start start :end end)
                 (or word-break object-break)))
             (next-word-break (start)
               (map-over-text-items
                (lambda (elt index)
                  (when (or (break-after-p elt) (not (characterp elt)))
                    (return-from next-word-break (1+ index))))
                record :start start)))
      (let ((char-end (search-line-end start length *line-break-step*
                                       #'advance (- margin offset))))
        (cond
          ((and (eql (stream-end-of-line-action sheet) :wrap*)
                (last-word-break char-end)))
          ((not fresh-line-p)
           (if (eql (stream-end-of-line-action sheet) :wrap*)
               start
               char-end))
          ((listp strategy)
           (let ((next (next-word-break char-end)))
             (and next (< next length) next)))
          (t
           (max char-end (1+ start))))))))

;;; This function computes the cursor change after inserting the element while
;;; taking into account margins and the line and the page directions.
;;;
;;; - RECORD-ORIGIN - the pen position for drawing the record
;;; - CURSOR-FINISH - the final cursor position after inserting the element
;;; - CURSOR-OFFSET - new values of the horizontal and the vertical baseline
;;; - CURSOR-SIZE - the new cursor size (width and height)
;;;
;;; Moreover this function returns two flags signaling whether the object
;;; exceeds page margins:
;;;
;;; - END-OF-LINE-P - the record will exceed the line end
;;; - END-OF-PAGE-P - the record will exceed the page end
;;;
(defun stream-cursor-motion (sheet cursor record &rest args)
  (multiple-value-call #'stream-cursor-motion-by-metrics sheet cursor record
    (apply #'text-metrics sheet record args)))

(defun stream-cursor-motion-by-metrics (sheet cursor record w h r b dx dy)
  "The values of STREAM-CURSOR-MOTION for RECORD, whose TEXT-METRICS are W, H, R, B, DX and DY."
  (nest
   (let ((line-direction (stream-line-direction sheet))
         (page-direction (stream-page-direction sheet))
         (page-region (stream-page-region sheet))))
   (with-bounding-rectangle* (px1 py1 px2 py2) page-region)
   (multiple-value-bind (cx cy) (cursor-position cursor))
   (multiple-value-bind (bx by) (cursor-offset cursor))
   (multiple-value-bind (ex ey) (cursor-extent cursor))
   (let ((l (- w r))
         (a (- h b))
         (x0 cx) (y0 cy)
         (eol-p nil) (eop-p nil))
     ;; Text starts at the cursor even if its first glyph sticks out before it.
     (when (typep record 'draw-text-output-record)
       (ecase line-direction
         (:left-to-right (setf l 0))
         (:right-to-left (setf r 0))
         ((:top-to-bottom :bottom-to-top))))
     ;; The line direction determines the cursor advancement.
     (ecase line-direction
       (:left-to-right (setf x0 (+ cx l)) (incf cx dx) (setf eol-p (> cx px2)))
       (:right-to-left (setf x0 (- cx r)) (decf cx dx) (setf eol-p (< cx px1)))
       (:top-to-bottom (setf y0 (+ cy a)) (incf cy dy) (setf eol-p (> cy py2)))
       (:bottom-to-top (setf y0 (- cy b)) (decf cy dy) (setf eol-p (< cy py1))))
     ;; The page direction determines the baseline alignment.
     (ecase page-direction
       (:top-to-bottom
        (maxf by a)             (setf y0 (+ cy by))
        (maxf ey b)             (setf eop-p (> (+ cy by ey) py2)))
       (:bottom-to-top
        (minf by (- b))         (setf y0 (+ cy by))
        (minf ey (- a))         (setf eop-p (< (+ cy by ey) py1)))
       (:left-to-right
        (maxf bx l)             (setf x0 (+ cx bx))
        (maxf ex r)             (setf eop-p (> (+ cx bx ex) px2)))
       (:right-to-left
        (minf bx (- r))         (setf x0 (+ cx bx))
        (minf ex (- l))         (setf eop-p (< (+ cx bx ex) px1))))
     (values x0 y0 cx cy bx by ex ey eol-p eop-p))))

;;; Displays the text line without any wrapping.
(defun stream-display-text-items (stream cursor record start end place-p
                                  &aux (metrics '()))
  (labels ((tab-advance-here (chunk)
             (tab-advance-at stream chunk (stream-text-offset stream cursor)))
           (metrics-here (chunk kept)
             (if (tab-output-record-p chunk)
                 (multiple-value-list (tab-metrics stream chunk (tab-advance-here chunk)))
                 kept))
           (update-cursor (chunk beg fin off)
             (declare (ignore off))
             (push (multiple-value-list (text-metrics stream chunk :start beg :end fin)) metrics)
             (multiple-value-bind (dx dy fx fy bx by ex ey)
                 (apply #'stream-cursor-motion-by-metrics stream cursor chunk (first metrics))
               (declare (ignore dx dy fx fy))
               (setf (cursor-offset cursor) (values bx by)
                     (cursor-extent cursor) (values ex ey))))
           (process (chunk beg fin off)
             (declare (ignore off))
             (multiple-value-bind (dx dy fx fy)
                 (apply #'stream-cursor-motion-by-metrics stream cursor chunk
                        (metrics-here chunk (pop metrics)))
               (cond
                 ((not place-p))
                 ;; Reuse the output record.
                 ((or (not (typep chunk 'draw-text-output-record))
                      (and (= beg 0)
                           (or (null fin)
                               (= fin (length (slot-value chunk 'string))))))
                  (delete-output-record chunk record nil)
                  (when (tab-output-record-p chunk)
                    (setf (tab-advance chunk) (tab-advance-here chunk)))
                  (set-output-record-offset* chunk dx dy)
                  (add-output-record chunk record))
                 ;; Cons a new draw-text record based on part of the text chunk.
                 (t
                  (let* ((str (slot-value chunk 'string))
                         (sub (create-string str beg fin))
                         (gts (graphics-state-text-style chunk))
                         (ink (graphics-state-ink chunk))
                         (rec (make-draw-text-output-record stream sub dx dy gts ink)))
                    (add-output-record rec record))))
               (setf (cursor-position cursor) (values fx fy)))))
    (map-over-text-chunks #'update-cursor record :start start :end end)
    (setf metrics (nreverse metrics))
    (map-over-text-chunks #'process record :start start :end end)))

;;; A long text is not measured to its end for each of its lines.
(defun text-exceeds-line-p (stream cursor record start
                            &aux (offset (stream-text-offset stream cursor)))
  (flet ((exceeds-p (end)
           (nth-value 8 (stream-cursor-motion stream cursor record
                                              :start start :end end :line-offset offset))))
    (loop with length = (text-output-record-length record)
          for distance = *line-break-step* then (* 2 distance)
          for end = (+ start distance)
          while (< end length)
            thereis (exceeds-p end)
          finally (return (exceeds-p nil)))))

(defun stream-rewrap-text-record (stream cursor record &key (place-p t))
  (let ((break-line-p (member (stream-end-of-line-action stream) '(:wrap :wrap*)))
        (fresh-line-p (zerop (stream-text-offset stream cursor)))
        (start 0)
        (split nil)
        (step *line-break-step*))
    (unless break-line-p
      (return-from stream-rewrap-text-record
        (stream-display-text-items stream cursor record 0 nil place-p)))
    (tagbody
       (go :start-line)
     :break-line
       (stream-advance-one-line stream cursor t place-p)
       (when place-p
         (setf (text-output-record-last-line record)
               (length (output-record-children record))))
       ;; The next line is likely to be about as long.
       (when (< *line-break-step* (text-output-record-length record))
         (setf step (+ 2 (floor (* 9 (- split start)) 8))))
       (setf start split split nil)
       (setf fresh-line-p t)
       (go :start-line)
     :start-line
       (let ((*line-break-step* step))
         (when (text-exceeds-line-p stream cursor record start)
           (setf split (stream-text-break stream cursor record start fresh-line-p))))
       (stream-display-text-items stream cursor record start split place-p)
       (when split
         (go :break-line)))))
