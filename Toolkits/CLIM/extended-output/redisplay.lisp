;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2002 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) Copyright 2002-2004 by Tim Moore <moore@bricoworks.com>
;;;  (c) Copyright 2014 by Robert Strandh <robert.strandh@gmail.com>
;;;  (c) Copyright 2021-2025 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; This file contains the implementation of the redisplay including computation
;;; of the difference set and the macro UPDATING-OUTPUT.
;;;
(in-package #:clim-internals)

;;; Incremental Redisplay Theory of Operation
;;;
;;; Incremental redisplay compares the tree of output records before and after
;;; calling REDISPLAY and updates those parts of the screen that are different.
;;; UPDATING-OUTPUT forms in the code create UPDATING-OUTPUT-RECORDs in the record
;;; tree. These records hold the before and after snapshots of the tree.  When the
;;; display code is first run, the bodies of all the UPDATING-OUTPUT forms are
;;; captured as closures.
;;;
;;; Redisplay proceeds thus:
;;;
;;; 1. All the updating output records are saved in the OLD-MARKED slot. Their
;;; state is changed to :DELETE and the OLD-RECORD slot is set to the current
;;; record sub-tree.
;;;
;;; 2. The closure of the root updating output record is called[fn:1]. As
;;; UPDATING-OUTPUT forms are encountered, several things can happen:
;;;
;;; a) The cache value of the form compares to the value stored in the record.
;;; The state of the record, and all the updating output records below it, is
;;; changed to :SELECT or :MODIFY[fn:2]. The body of UPDATING-OUTPUT isn't run.
;;;
;;; b) The cache value of the form doesn't compare. The record is marked :UPDATE
;;; and the body is saved as the child new closure and is run.
;;;
;;; c) There isn't an existing UPDATING-OUTPUT-RECORD for this UPDATING-OUTPUT.
;;; One is created in state :CREATE. The body is run.
;;;
;;; [fn:1] None of the closures the child updating output records are called
;;; because any free variables captured in the UPDATING-OUTPUT forms need to see
;;; the fresh bindings from this run of the code.
;;;
;;; [fn:2] When the output record is moved, or when its children has changed
;;; positions due formatting - it is marked as :MODIFY. It means that the
;;; subtree identity did not change, but its contents may need to be repainted.
;;;
;;; Before the top level UPDATING-OUTPUT closure returns, various output records
;;; in the history tree might be mutated e.g., be moved. The most common case of
;;; this is in table layout, where the records for each cell are first created
;;; and then assigned a final location based on the dimensions of the table. But
;;; these nodes may be children of an updating output record that has been
;;; marked :SELECT. Therefore, they have to be treated specially so that the
;;; rest of incremental redisplay will consider them and not leave the screen in
;;; a trashed state. An around method on (SETF OUTPUT-RECORD-POSITION) for
;;; display records checks if incremental redisplay is in progress; if so, and
;;; the ancestor UPDATING-OUTPU-RECORD status is :SELECT, then it is changed to
;;; the new state :MODIFY.
;;;
;;; 3. COMPUTE-DIFFERENCE-SET compares the old and new trees. Output records may
;;; be removed, added or moved. Their region union must be erased and then
;;; replayed from the history to ensure the correctness. COMPUTE-DIFFERENCE-SET
;;; compares only UPDATING-OUTPUT-RECORDs and corresponding old and new subtree:
;;;
;;; Map over updating output records remembered in OLD-MARKED at start:
;;;
;;; - :UPDATE records have their old sub-tree added to the set ERASES
;;; - :DELETE records are removed from their corresponding parent cache
;;;
;;; Finally add the new sub-tree to the set DRAWS. Note that the root record is
;;; also mapped in the previous step, so its old children are also in ERASES.
;;;
;;; Note that with this implementation, the set of "moved" output records is
;;; always empty. Instead we expolit the fact that records that migrated from
;;; the old-subtree are not present there anymore, so deleted records will be in
;;; the old sub-tree while moving output records will be in the new sub-tree,
;;; hence will be part of "erase" and "draw" sets.
;;;
;;; Problems / Future work
;;;
;;; It is not possible to concurrently redisplay and replay the stream history,
;;; because the updating output record has a position that is relative to the
;;; stream and not to the output record parent. If we store relative coordinates
;;; and compute stream coordinates lazily, then we can move compound output
;;; records for free, and present old children for replay and new for redisplay.

(defvar *current-updating-output* nil)

(defvar *stream-to-flush* nil
  "The stream that is flushed after the current call of INCREMENTAL-REDISPLAY.")

(defvar *unnamed-output-count* 0
  "The number of bodies without a unique id that the current one contains so far.")

(defmethod compute-new-output-records
    ((record standard-updating-output-record) stream)
  (with-output-recording-options (stream :record t :draw nil)
    (with-stream-history-locked (stream :compute)
      (compute-new-output-records/mark-updating record stream)
      (compute-new-output-records/invoke-displayer record stream)
      (set-updating-output-status record :update))))

(defun set-updating-output-status (record tag)
  (ecase tag
    ((:create :update)
     (setf (output-record-dirty record) tag))
    ((:modify :select)
     (if *redisplay-comparison*
         (setf (output-record-dirty record) tag)
         (map-over-updating-output
          (lambda (r) (setf (output-record-dirty r) tag))
          record nil)))))

(defun mark-old-output (record root)
  "Remember what RECORD holds before the redisplay of ROOT."
  (setf (output-record-dirty record) :delete
        (old-record record) (sub-record record))
  (push record (old-marked root)))

(defun compute-new-output-records/mark-updating (record stream)
  "A redisplay that compares marks the records when the body around them runs."
  (declare (ignore stream))
  (setf (old-marked record) '()
        (new-record record) nil)
  (unless *redisplay-comparison*
    (map-over-updating-output (lambda (r) (mark-old-output r record)) record nil)))

(defun compute-new-output-records/update-parent (record stream &optional (dx 0) (dy 0))
  "Put RECORD in the current output record, moved by DX and DY."
  ;; Don't add this record repeatedly to a parent updating-output-record.
  (let ((old-parent (output-record-parent record))
        (new-parent (stream-current-output-record stream)))
    (unless (or (null old-parent) (eq old-parent new-parent))
      (open-bodies-around old-parent)
      (delete-output-record record old-parent))
    ;; A record that has no parent moves without computing the extent of a parent.
    (unless (= dx dy 0)
      (move-output-record record dx dy))
    (unless (eq old-parent new-parent)
      (add-output-record record new-parent)))
  ;; The cache may be redisplayed too, so always ensure the element to its map.
  (add-to-map (parent-cache record)
              record
              (output-record-unique-id record)
              (output-record-id-test record)))

(defun discard-old-contents (record stream)
  "Take the old contents out of RECORD, whose body runs next, when their place is remembered."
  (note-body-runs record)
  (unless (zerop (output-record-count record))
    (unless (compared-by-redisplay-p stream record)
      (stream-add-dirty-region stream record))
    (let ((sub-record (sub-record record)))
      (setf (rectangle-edges* (old-bounds record))
            (rectangle-edges* sub-record))
      (delete-output-record sub-record record)
      (push sub-record *discarded-output-records*))))

(defun leave-old-parent (record stream)
  "Discard the old contents of RECORD while it has no parent, if it gets another one. In the new
parent they would take part in its extent, and all children are read when they go."
  (let ((old-parent (output-record-parent record)))
    (unless (or (null old-parent)
                (eq old-parent (stream-current-output-record stream)))
      (open-bodies-around old-parent)
      (delete-output-record record old-parent)
      (discard-old-contents record stream))))

(defun compute-new-output-records/invoke-displayer (record stream)
  "Like compute-new-output-records with an explicit displayer function."
  (check-type record standard-updating-output-record)
  (update-record-page-layout record stream)
  ;; We need to ensure that there is no open text line so that
  ;; WITH-NEW-OUTPUT-RECORD won't add the line as a SUB-RECORD when the line.
  (stream-close-text-output-record stream)
  (let ((cursor (stream-text-cursor stream))
        (*unnamed-output-count* 0)
        (*discarded-output-records* *discarded-output-records*))
    (discard-old-contents record stream)
    (setf (output-record-complete-p record) nil
          (output-record-start-offset record) (stream-line-offset stream)
          (output-record-start-line record) (line-state stream))
    (let ((placed-p (shiftf (cursor-placed-p cursor) nil))
          (texts-before (rest (cursor-line-texts cursor)))
          (first-baseline (shiftf (cursor-first-baseline cursor) nil)))
      (unwind-protect
           (progn
             (tracking-cursor (stream cursor record)
               (with-stream-draw-record (stream record)
                 (with-new-output-record (stream 'standard-sequence-output-record r)
                   (setf (new-record record) r)
                   (funcall (output-record-displayer record) stream))))
             (setf (output-record-first-line-text record)
                   (first-line-text record (cursor-placed-p cursor))
                   (output-record-end-line-texts record)
                   (ldiff (rest (cursor-line-texts cursor))
                          (if (cursor-first-baseline cursor) nil texts-before))
                   (output-record-first-baseline record) (cursor-first-baseline cursor)))
        (when first-baseline
          (setf (cursor-first-baseline cursor) first-baseline))
        (when placed-p
          (setf (cursor-placed-p cursor) t)))))
  (setf (output-record-end-line record) (line-state stream)
        (output-record-complete-p record) t)
  (unless (or (line-break-p record) (only-line-known-p record stream))
    (setf (output-record-first-line-text record) nil)))

(defmethod compute-difference-set ((record standard-updating-output-record)
                                   &optional (check-overlapping t)
                                             offset-x offset-y old-offset-x old-offset-y)
  ;; Output records hold stream coordinates, so there is nothing to offset.
  (declare (ignore offset-x offset-y old-offset-x old-offset-y))
  (collect (erases draws)
    (ecase (output-record-dirty record)
      (:update
       (when-let ((sub-record (sub-record record)))
         (draws (list sub-record sub-record)))))
    (dolist (record-1 (old-marked record))
      (ecase (output-record-dirty record-1)
        ((:select :modify))
        (:update
         (when-let ((old-record (old-record record-1)))
           (erases (list old-record (old-bounds record-1)))))
        (:delete
         ;; RECORD-1 that is in the :DELETE was removed along with
         ;; RECORDs old children. We don't want to erase it twice.
         (map-over-updating-output
          (lambda (record) (delete-record-from-map (parent-cache record) record))
          record-1 nil))))
    (if (null check-overlapping)
        (values (erases) nil (draws)      nil nil)
        (values      nil nil (draws) (erases) nil))))

(defmethod augment-draw-set ((record output-record)
                             erases moves draws erase-overlapping move-overlapping
                             &optional x-offset y-offset old-x-offset old-y-offset)
  (declare (ignore x-offset y-offset old-x-offset old-y-offset))
  (labels ((erased-p (record)
             (some (lambda (erase)
                     (region-intersects-region-p record (second erase)))
                   erases))
           (visit (record)
             (when (and (displayed-output-record-p record)
                        (not (find record draws :key #'first))
                        (not (find record erases :key #'first))
                        (erased-p record))
               (push (list record (copy-bounding-rectangle record)) draws))
             (map-over-output-records #'visit record)))
    (visit record))
  (values erases moves draws erase-overlapping move-overlapping))

(defvar *no-unique-id* (cons nil nil))

;;; The ids are symbols, because the siblings may use any ID-TEST and the cache
;;; compares every id with it. Only the children of the current record are
;;; numbered: another cache may hold output of a body that does not run this time.
(defun generate-unique-id (parent-cache)
  (if (and *current-updating-output*
           (eq parent-cache *current-updating-output*))
      (intern (format nil "UNNAMED-OUTPUT-~D" (1- (incf *unnamed-output-count*)))
              "CLIM-INTERNALS")
      (gensym "UNIQUE-ID")))

(defmethod find-child-output-record
    ((cache updating-output-map-mixin) use-old-records record-type
     &key unique-id unique-id-test)
  (flet ((try (record)
           (when (typep record record-type)
             (return-from find-child-output-record record))))
    (if unique-id
        (try (get-from-map cache unique-id unique-id-test))
        (map-over-updating-output* #'try cache use-old-records))))

(defmethod find-child-output-record
    ((cache updating-output-record) use-old-records record-type
     &key unique-id unique-id-test)
  (let ((sub-tree (if use-old-records
                      (old-record cache)
                      (sub-record cache))))
    (flet ((try (record)
             (when (typep record record-type)
               (return-from find-child-output-record record))))
      (if unique-id
          (try (get-from-map sub-tree unique-id unique-id-test))
          (map-over-updating-output* #'try sub-tree use-old-records)))))

(defmethod find-cached-output-record
    ((cache updating-output-map-mixin) use-old-records record-type
     &rest args &key unique-id unique-id-test &allow-other-keys)
  (declare (ignore unique-id unique-id-test))
  (apply-with-keywords 'find-child-output-record
                       (list cache use-old-records record-type) args))

(defmethod cache-output-record ((cache updating-output-map-mixin)
                                (child updating-output-record)
                                unique-id
                                &optional (id-test (output-record-id-test child)))
  (let ((old (get-from-map cache unique-id id-test)))
    (unless (or (null old) (eq old child))
      (cerror "Put the new record in its place."
              "~S already holds a record with the unique id ~S." cache unique-id)))
  (add-to-map cache child unique-id id-test))

(defmethod decache-child-output-record ((cache updating-output-map-mixin)
                                        (child updating-output-record)
                                        use-old-elements)
  (when use-old-elements
    (delete-record-from-map cache child))
  nil)

;;; FIXME these are implemented without puting much thought into it. Sorry!
(progn
  (defmethod output-record-contents-ok ((record updating-output-record))
    ;; This is the test we actually use in INVOKE-UPDATING-OUTPUT. Note that we
    ;; refer CACHE-VALUE that is not passed to this function.
    #+ (or)
    (funcall (output-record-cache-test record)
             cache-value
             (output-record-cache-value record))
    ;; Technically the cache test may do something useful even when the cache
    ;; value does not change... I guess?
    #+ (or)
    (funcall (output-record-cache-test record)
             (output-record-cache-value record)
             (output-record-cache-value record))
    ;; Alternatively this may be a slot that is assigned when the cache value
    ;; changes but we skip the redisplay.. Why though? Let's stub it for now:
    t)

  ;; ditto
  (defmethod recompute-contents-ok ((record updating-output-record))
    (output-record-contents-ok record)))

(defmethod invoke-updating-output :around
    ((stream updating-output-stream-mixin) continuation record-type
     unique-id id-test cache-value cache-test &key &allow-other-keys)
    (declare (ignore continuation record-type unique-id id-test cache-value cache-test))
  (multiple-value-prog1
      (with-stream-history-locked (stream :updating-output)
        (call-next-method))
    (force-output stream)))

(defun removed-from-history-p (record stream)
  "Whether RECORD was in the output of STREAM and is gone, by itself or with a record around
it. The bodies that run inside another one take their records out and put them back."
  (and (null *current-updating-output*)
       (not (output-record-ancestor-p (stream-output-history stream) record))))

(defmethod clear-output-record :after ((record stream-output-history-mixin))
  (when-let ((stream (output-history-stream record)))
    (when (eq record (stream-output-history stream))
      (clear-map stream))))

(defmethod invoke-updating-output ((stream updating-output-stream-mixin)
                                   continuation
                                   record-type
                                   unique-id id-test cache-value cache-test
                                   &key (fixed-position nil) (all-new nil)
                                        (parent-cache nil))
  (setf parent-cache (or parent-cache *current-updating-output* stream))
  (when (or (eq unique-id *no-unique-id*)
            (null unique-id))
    (setq unique-id (generate-unique-id parent-cache)))
  (let ((record (get-from-map parent-cache unique-id id-test)))
    (when (and record (removed-from-history-p record stream))
      (setf record nil))
    (if (null record)
        (with-new-output-record
            (stream record-type *current-updating-output*
                    :unique-id unique-id
                    :id-test id-test
                    :cache-value cache-value
                    :cache-test cache-test
                    :fixed-position fixed-position
                    :displayer continuation
                    :parent-cache parent-cache
                    :stream stream
                    :layout (make-instance 'standard-page-layout :sheet stream)
                    :parent-updating-output *current-updating-output*)
          (setq record *current-updating-output*)
          (compute-new-output-records/invoke-displayer record stream)
          (set-updating-output-status record :create)
          (add-to-map parent-cache record  unique-id id-test))
        (progn
          (stream-close-text-output-record stream)
          ;; FIXME update ID-TEST and PARENT-UPDATING-OUTPUT? -- jd 2025-02-13
          (setf (output-record-displayer record)  continuation
                (parent-cache record)             parent-cache
                (output-record-cache-test record) cache-test
                (output-record-fixed-position record) fixed-position)
          (update-output-record record stream cache-value all-new)))
    record))

(defun update-record-page-layout (record stream)
  (let ((src-layout (stream-page-layout stream))
        (dst-layout (record-page-layout record)))
    (unless (eql src-layout dst-layout)
      (macrolet ((update (name)
                   `(setf (,name dst-layout) (,name src-layout))))
        (update layout-text-margins)
        (update layout-line-direction)
        (update layout-page-direction)
        (update layout-end-of-line-action)
        (update layout-end-of-page-action)
        (update layout-vertical-spacing)
        (update layout-horizontal-spacing)))))

(defun line-break-p (record)
  (< 1/100 (abs (- (nth-value 1 (output-record-end-cursor-position record))
                   (nth-value 1 (output-record-start-cursor-position record))))))

(defun text-with-tab-p (record)
  "Whether a tab in RECORD counts from the margin of the page. Tables and graphs lay out their
parts by themselves."
  (labels ((visit (record)
             (cond ((typep record 'draw-text-output-record)
                    (when (tab-output-record-p record)
                      (return-from text-with-tab-p t)))
                   ((not (or (table-output-record-p record)
                             (item-list-output-record-p record)
                             (graph-output-record-p record)))
                    (map-over-output-records #'visit record)))))
    (visit record)
    nil))

(defgeneric shown-gadget-record (record)
  (:documentation "The record of the gadget that RECORD shows, maybe in borders, or NIL if RECORD
shows something else or something besides. A line break is a text without extent.")
  (:method ((record output-record))
    (let ((shown nil))
      (map-over-output-records
       (lambda (child)
         (unless (and (null-bounding-rectangle-p child)
                      (not (text-displayed-output-record-p child)))
           (when shown
             (return-from shown-gadget-record nil))
           (setf shown (or (shown-gadget-record child)
                           (return-from shown-gadget-record nil)))))
       record)
      shown)))

(defun one-gadget-p (record)
  "Whether the body of RECORD wrote one gadget from the cursor on and left the cursor at its right
edge. Nothing in it starts at the margin, so it can move as a whole."
  (let ((shown (sub-record record)))
    (when (shown-gadget-record shown)
      (with-bounding-rectangle* (left nil right nil) shown
        (and (<= (abs (- left (output-record-start-cursor-position record))) 1)
             (<= (abs (- right (output-record-end-cursor-position record))) 1))))))

(defun ends-on-same-line-p (record stream)
  "Whether the last line of RECORD, which shows one gadget, is as high as it would be now. Behind a
high border it depends on the text before the border."
  (let ((size (fifth (output-record-end-line record))))
    (or (zerop size)
        (not (line-break-p record))
        (<= (abs (- size (height-of-last-line (sub-record record) stream))) 1/100))))

(defun gadget-at-cursor-p (record)
  "Whether the body of RECORD put a gadget at the cursor, and not on the baseline of the line."
  (when-let ((shown (and (one-gadget-p record)
                         (shown-gadget-record (sub-record record)))))
    (multiple-value-bind (start-x start-y) (output-record-start-cursor-position record)
      (with-bounding-rectangle* (left top nil nil) shown
        (and (<= (abs (- left start-x)) 1/100)
             (<= (abs (- top start-y)) 1/100))))))

(defun starts-at-another-column-p (record stream)
  (< 1/100 (abs (- (stream-line-offset stream) (output-record-start-offset record)))))

(defun bound-to-its-column-p (record stream)
  "Whether RECORD has a line break or a tab. Its other lines start at the margin and its tabs count
from there, so it can not move sideways as a whole."
  (and (not (and (one-gadget-p record) (ends-on-same-line-p record stream)))
       (or (line-break-p record)
           (text-with-tab-p record))))

(defun first-line-text (record placed-p)
  "The text record that is the whole first line of the body that has just run, or NIL. Everything
in the body is text that was written from its start on, and with PLACED-P that is not so."
  (flet ((characters-p (child)
           (and (typep child 'standard-text-displayed-output-record)
                (every (lambda (chunk) (typep chunk 'draw-text-output-record))
                       (text-output-record-chunks child)))))
    (let ((children (output-record-children (sub-record record))))
      (when (and (not placed-p)
                 (not (emptyp children))
                 (every #'characters-p children))
        (let ((text (elt children 0)))
          (when (and (not (text-output-record-wrapped-p text))
                     (or (text-output-record-closed text) (= 1 (length children))))
            text))))))

(defun first-line-metrics (record stream)
  "The ascent and the descent of the first line of RECORD, or NIL if they are not known."
  (when-let ((text (output-record-first-line-text record)))
    (let ((ascent (text-output-record-opening-ascent text))
          (descent (text-output-record-opening-descent text)))
      (map-over-text-chunks
       (lambda (chunk start end index)
         (declare (ignore start end index))
         (multiple-value-bind (width height after below) (text-metrics stream chunk)
           (declare (ignore width after))
           (maxf ascent (- height below))
           (maxf descent below)))
       text)
      (values ascent descent))))

(defun line-with-text (state ascent descent)
  "The baseline of a line that was in STATE before text with ASCENT and DESCENT, its height, what
is below the baseline, and what a line break passes at least."
  (destructuring-bind (offset-x offset-y extent-x extent-y size) state
    (declare (ignore offset-x extent-x))
    (let ((baseline (max offset-y ascent)) (below (max extent-y descent)))
      (values baseline (max size (+ baseline below)) below size))))

(defun only-line-known-p (record stream)
  "Whether the line of the body that has just run is what its first line text makes of it."
  (multiple-value-bind (ascent descent) (first-line-metrics record stream)
    (when ascent
      (multiple-value-bind (baseline height below size)
          (line-with-text (output-record-start-line record) ascent descent)
        (declare (ignore height))
        (every (lambda (a b) (<= (abs (- a b)) 1/100))
               (list 0 baseline 0 below size)
               (output-record-end-line record))))))

(defun first-line-shift (record stream)
  "How far RECORD moves down because its first line has another baseline than before, or NIL if
its lines do not move by the same distance."
  (let ((old (output-record-start-line record))
        (new (line-state stream)))
    (cond
      ((every (lambda (a b) (<= (abs (- a b)) 1/100)) old new)
       0)
      ((not (eq (stream-page-direction stream) :top-to-bottom))
       nil)
      ((gadget-at-cursor-p record)
       (setf (output-record-start-line record) new)
       ;; The gadget ends the line, whose texts stand on its new baseline.
       (when (output-record-first-baseline record)
         (setf (output-record-first-baseline record) (second new)))
       0)
      (t
       (multiple-value-bind (ascent descent) (first-line-metrics record stream)
         (when ascent
           (flet ((line (state)
                    (line-with-text state ascent descent)))
             (multiple-value-bind (old-baseline old-height) (line old)
               (multiple-value-bind (baseline height below size) (line new)
                 (let ((shift (- baseline old-baseline)))
                   (cond
                     ((not (line-break-p record))
                      (setf (output-record-start-line record) new
                            (output-record-end-line record) (list 0 baseline 0 below size))
                      shift)
                     ((<= (abs (- height old-height shift)) 1/100)
                      (setf (output-record-start-line record) new)
                      shift))))))))))))

(defun restore-line-texts (record stream shift)
  "The lines of the kept RECORD have moved by SHIFT. Return what is on the line where it ends
besides its own texts, and the baseline of the first line that has ended."
  (let* ((cursor (stream-text-cursor stream))
         (before (shiftf (cursor-line-texts cursor) '())))
    (cond ((output-record-first-baseline record)
           (let ((baseline (incf (output-record-first-baseline record) shift)))
             (dolist (text (rest before))
               (move-last-line stream text baseline))
             (values '() (or (cursor-first-baseline cursor) baseline))))
          (t
           (dolist (text (output-record-end-line-texts record))
             (incf (cursor-offset-y (record-text-cursor text)) shift))
           (values before (cursor-first-baseline cursor))))))

(defun restore-end-cursor (record stream &optional (shift 0))
  (let ((used-p (line-used-p stream))
        (cursor (stream-text-cursor stream)))
    (multiple-value-bind (before first-baseline) (restore-line-texts record stream shift)
      (setf (stream-cursor-position stream) (output-record-end-cursor-position record))
      (setf (cursor-line-texts cursor) before
            (cursor-first-baseline cursor) first-baseline))
    (restore-line-state stream (output-record-end-line record))
    (add-line-texts stream cursor (output-record-end-line-texts record))
    (when (and used-p (notevery #'zerop (output-record-end-line record)))
      (note-line-used stream))))

(defun update-output-record (record stream cache-value all-new)
  (let ((fixed-position (output-record-fixed-position record))
        (sideways-p nil)
        (shift 0))
    ;; INV when there is a sub-record then it is not the first invocation. During
    ;; REDISPLAY a body that runs continues at the cursor, as in CLIM on Genera.
    (when (and fixed-position (sub-record record)
               (not (stream-redisplaying-p stream)))
      (setf (stream-cursor-position stream)
            (output-record-start-cursor-position record))
      (restore-line-state stream (output-record-start-line record)))
    (cond
      ((or all-new
           (not (output-record-complete-p record))
           (eq cache-value 'no-cache-value)
           (not (funcall (output-record-cache-test record)
                         cache-value
                         (output-record-cache-value record)))
           (and (not fixed-position)
                (or (and (setf sideways-p (starts-at-another-column-p record stream))
                         (bound-to-its-column-p record stream))
                    (null (setf shift (first-line-shift record stream))))))
       (let ((*current-updating-output* record)
             (*discarded-output-records* *discarded-output-records*))
         (setf (output-record-cache-value record) cache-value)
         (leave-old-parent record stream)
         (compute-new-output-records/update-parent record stream)
         (compute-new-output-records/invoke-displayer record stream)
         (set-updating-output-status record :update)))
      ;; It doesn't need to be updated, but it does go into the parent's
      ;; sequence of records.
      (fixed-position
       (set-updating-output-status record :select)
       (compute-new-output-records/update-parent record stream)
       (settle-line stream (stream-text-cursor stream))
       (restore-end-cursor record stream))
      ;; It doesn't need to be updated, but it does go into the parent's
      ;; sequence of records. The record also needs to be moved.
      (t
       (nest
        (multiple-value-bind (cx cy) (stream-cursor-position stream))
        (multiple-value-bind (sx sy) (output-record-start-cursor-position record))
        (let* ((dx (- cx sx))
               (dy (- cy sy)))
          (set-updating-output-status record (if (= dx dy shift 0) :select :modify))
          (when sideways-p
            (setf (output-record-start-offset record) (stream-line-offset stream)))
          ;; The distance is that of the start. The origin of a row of a table is at its
          ;; cells, which the table has put somewhere else.
          (let ((lines-p (line-break-p record)))
            (compute-new-output-records/update-parent record stream dx (+ dy shift))
            (unless (= shift 0)
              (setf (output-record-start-position-y record) cy)
              (unless lines-p
                (setf (output-record-end-position-y record) cy))))
          (restore-end-cursor record stream shift)))))))

;;; The Franz user guide says that updating-output does &allow-other-keys, and
;;; some code I've encountered does mention other magical arguments, so we'll
;;; do the same. -- moore
(defmacro updating-output
    ((stream &key (unique-id '*no-unique-id*) (id-test '#'eql)
                  (cache-value ''no-cache-value) (cache-test '#'eql)
                  (fixed-position nil fixed-position-p)
                  (all-new nil all-new-p)
                  (parent-cache nil parent-cache-p)
                  (record-type ''standard-updating-output-record)
             &allow-other-keys)
     &body body)
  (when (eq stream t)
    (setq stream '*standard-output*))
  (let ((func (gensym "UPDATING-OUTPUT-CONTINUATION")))
    `(flet ((,func (,stream)
              (declare (ignorable ,stream))
              ,@body))
       (invoke-updating-output ,stream (function ,func) ,record-type ,unique-id
                               ,id-test ,cache-value ,cache-test
                               ,@(and fixed-position-p
                                      `(:fixed-position ,fixed-position))
                               ,@(and all-new-p `(:all-new ,all-new))
                               ,@(and parent-cache-p
                                      `(:parent-cache ,parent-cache))))))

;;; What a redisplay paints
;;;
;;; The difference set speaks of whole records, and that of the outermost one is
;;; always in it. To paint less, the records that draw are compared before and after:
;;; which of them are new, gone or in another place. The rectangle around these is
;;; painted. If the comparison may miss something, all of the record is painted.
;;;
;;; A record that a program changes in place is not noticed. The program has to
;;; report it with NOTE-OUTPUT-RECORD-CHILD-CHANGED, or to repaint it.

(defparameter *container-replay-classes*
  '(compound-output-record block-output-record-mixin standard-table-output-record
    standard-text-displayed-output-record)
  "The classes whose methods of REPLAY-OUTPUT-RECORD draw the children and nothing else.")

(defparameter *drawing-option-classes*
  '(gs-ink-mixin gs-line-style-mixin gs-text-style-mixin gs-transformation-mixin
    gs-layout-mixin))

(defun replay-kind (record stream)
  "How RECORD is drawn: :CONTAINER if only its children are, :DRAWING if it is drawn by
itself in a way that depends on nothing else, or :UNKNOWN. A container may set the ink,
because every record that is drawn sets its own."
  (let ((container-p (typep record 'compound-output-record)))
    (flet ((known-method-p (method)
             (let* ((specializer (first (c2mop:method-specializers method)))
                    (class (and (typep specializer 'class) (class-name specializer)))
                    (qualifiers (method-qualifiers method)))
               (cond ((equal qualifiers '(:after))
                      (eq class 'output-record))
                     ((equal qualifiers '(:around))
                      (if container-p
                          (eq class 'gs-ink-mixin)
                          (member class *drawing-option-classes*)))
                     (qualifiers nil)
                     (container-p (member class *container-replay-classes*))
                     (t (and (not (eq class 'gadget-output-record))
                             (eq (symbol-package class)
                                 (load-time-value (find-package '#:clim-internals)))))))))
      (let ((methods (compute-applicable-methods #'replay-output-record (list record stream))))
        (cond ((or (null methods) (notevery #'known-method-p methods)) :unknown)
              (container-p :container)
              ((typep record 'gs-ink-mixin) :drawing)
              (t :unknown))))))

(defun invisible-record-p (record)
  "Whether RECORD only takes up space, as the gutter of a cell does."
  (and (typep record 'gs-ink-mixin)
       (eq (graphics-state-ink record) +transparent-ink+)))

;;; The body of an UPDATING-OUTPUT record that does not run is one unit: its records are not
;;; looked at, only the place of the whole. The unit is opened, and its records are compared one
;;; by one, before its body runs and before a record inside of it moves by itself, is added or is
;;; deleted. So the work grows with what changes and not with all that is shown.
;;;
;;; Whether a unit has records of an unknown kind is found out once after its body has run. A
;;; program that adds such a record to it by hand, outside of a redisplay, has to repaint it.

(defstruct (old-output (:copier nil))
  "The records of the opened bodies as they were before the redisplay."
  (places (make-hash-table :test #'eq) :read-only t)
  (kinds (make-hash-table :test #'eq) :read-only t)
  (opened (make-hash-table :test #'eq) :read-only t)
  (marked (make-hash-table :test #'eq) :read-only t))

(defvar *moving-with-its-parent* nil
  "Whether the records that move now belong to one that moves as a whole.")

(defun updating-body-p (record)
  (typep record 'standard-updating-output-record))

(defun record-place (record &optional (dx 0) (dy 0))
  (with-bounding-rectangle* (x1 y1 x2 y2) record
    (list (- x1 dx) (- y1 dy) (- x2 dx) (- y2 dy))))

(defun map-over-body (function record stream kinds)
  "Call FUNCTION with each record in the body of RECORD and its REPLAY-KIND, but not with the
records inside of another UPDATING-OUTPUT record."
  (labels ((visit (record)
             (let ((kind (alexandria:ensure-gethash (class-of record) kinds
                                                    (replay-kind record stream))))
               (funcall function record kind)
               (when (and (holds-records-p record)
                          (not (updating-body-p record)))
                 (map-over-output-records #'visit record)))))
    (declare (dynamic-extent #'visit))
    (when-let ((body (sub-record record)))
      (visit body))))

(defun body-known-p (record stream kinds)
  "Whether every record inside of RECORD is of a known kind."
  (eq :known
      (or (get-property record :contents)
          (let ((contents :known))
            (map-over-body (lambda (inner kind)
                             (unless (and (not (eq kind :unknown))
                                          (or (not (updating-body-p inner))
                                              (body-known-p inner stream kinds)))
                               (setf contents :unknown)))
                           record stream kinds)
            (set-property record :contents contents)
            contents))))

(defun open-body (record comparison runs-p)
  "Remember the records in the body of RECORD as they were before the redisplay, once, and mark
the UPDATING-OUTPUT records among them if RUNS-P."
  (let* ((old (redisplay-comparison-places comparison))
         (root (redisplay-comparison-record comparison))
         (stream (redisplay-comparison-stream comparison))
         (places (old-output-places old))
         (marked (old-output-marked old))
         (entry (gethash record places))
         (new-p (not (gethash record (old-output-opened old))))
         (compare-p (and new-p (or entry (eq record root))))
         (index -1))
    (setf (gethash record (old-output-opened old)) (if runs-p :ran :looked-at))
    (when (or compare-p runs-p)
      (destructuring-bind (x1 y1 &rest corner) (record-place record)
        (declare (ignore corner))
        (destructuring-bind (&optional path (old-x1 x1) (old-y1 y1) &rest corner) entry
          (declare (ignore corner))
          (let ((dx (- x1 old-x1)) (dy (- y1 old-y1)))
            (flet ((note-outline (record)
                     (when-let ((outline (get-property record :highlight)))
                       (push (list record (outline-before outline dx dy)
                                   (record-place record dx dy))
                             (redisplay-comparison-highlighted comparison)))))
              (when (and compare-p (eq record root))
                (note-outline record))
              (map-over-body
               (lambda (inner kind)
                 (when compare-p
                   (note-outline inner)
                   (when (or (eq kind :unknown)
                             (and (updating-body-p inner)
                                  (not (body-known-p inner stream (old-output-kinds old)))))
                     (setf (redisplay-comparison-known-p comparison) nil))
                   (when (or (updating-body-p inner)
                             (and (eq kind :drawing) (not (invisible-record-p inner))))
                     (setf (gethash inner places)
                           (cons (cons (incf index) path) (record-place inner dx dy)))))
                 (when (and runs-p (updating-body-p inner) (not (gethash inner marked)))
                   (setf (gethash inner marked) t)
                   (mark-old-output inner root)))
               record stream (old-output-kinds old)))))))
    (when new-p
      (remhash record places)
      (rem-property record :contents))))

(defun note-body-runs (record)
  (loop for around = record then (output-record-parent around)
        while around
        when (updating-body-p around)
          do (rem-property around :contents))
  (when-let ((comparison *redisplay-comparison*))
    (let* ((root (redisplay-comparison-record comparison))
           (old (redisplay-comparison-places comparison))
           (marked (old-output-marked old)))
      ;; A record that was in a unit is not marked. One of another stream has no old place.
      (when (and (not (gethash record marked))
                 (or (eq record root) (gethash record (old-output-places old))))
        (setf (gethash record marked) t)
        (mark-old-output record root))
      (unless (eq :ran (gethash record (old-output-opened old)))
        (open-body record comparison t)))))

(defun open-bodies-around (record)
  "Something in RECORD changes by itself."
  (when-let ((comparison *redisplay-comparison*))
    (let ((opened (old-output-opened (redisplay-comparison-places comparison))))
      (labels ((open-around (record)
                 (loop for around = record then (output-record-parent around)
                       while around
                       when (updating-body-p around)
                         do (unless (gethash around opened)
                              (open-around (output-record-parent around))
                              (open-body around comparison nil))
                            (return))))
        (open-around record)))))

(defmethod add-output-record :before (child (record output-record))
  (declare (ignore child))
  (open-bodies-around record))

(defmethod delete-output-record :before (child (record output-record) &optional errorp)
  (declare (ignore child errorp))
  (open-bodies-around record))

(defmethod clear-output-record :before ((record output-record))
  (open-bodies-around record))

(defun call-moving-in-redisplay (function record nx ny)
  "Call FUNCTION, which moves RECORD to NX and NY. The bodies around it have to be compared then."
  (cond ((or (null *redisplay-comparison*) *moving-with-its-parent*)
         (funcall function))
        (t
         (multiple-value-bind (x y) (output-record-position record)
           (unless (and (= x nx) (= y ny))
             (open-bodies-around (output-record-parent record))))
         (let ((*moving-with-its-parent* t))
           (funcall function)))))

(defun call-moving-own-record (function record nx ny)
  "Call FUNCTION, which moves the RECORD of a program to NX and NY, with all that follows from it.
A record without a parent may get its first place now, so it is not asked for the old one."
  (let ((*record-that-moves* record))
    (if (output-record-parent record)
        (call-moving-in-redisplay (lambda () (call-moving-record function record nx ny))
                                  record nx ny)
        (funcall function))))

(defmethod* (setf output-record-position) :around (nx ny (record output-record))
  (cond ((typep record 'basic-output-record)
         (call-moving-in-redisplay #'call-next-method record nx ny))
        ((eq record *record-that-moves*)
         (call-next-method))
        (t
         (call-moving-own-record #'call-next-method record nx ny)
         (values nx ny))))

(defmethod output-record-set-position :around ((record output-record) x y)
  (cond ((or (typep record 'basic-output-record) (eq record *record-that-moves*))
         (call-next-method))
        (t
         (call-moving-own-record #'call-next-method record x y)
         (values x y))))

(defun shown-places (root stream old)
  "The place and the number in the drawing order of each record below ROOT that draws or that is
a unit, the outlines and places of the highlighted records, and whether every record is of a
known kind."
  (let ((places (make-hash-table :test #'eq))
        (kinds (old-output-kinds old))
        (highlighted '())
        (index -1))
    (labels ((note-outline (record)
               (when-let ((outline (get-property record :highlight)))
                 (push (list record outline (record-place record)) highlighted)))
             (note-place (record)
               (setf (gethash record places) (cons (incf index) (record-place record))))
             (visit-body (record)
               (let ((contents :known))
                 (map-over-body
                  (lambda (inner kind)
                    (note-outline inner)
                    (when (eq kind :unknown)
                      (setf contents :unknown))
                    (cond ((updating-body-p inner)
                           (unless (if (gethash inner (old-output-opened old))
                                       (visit-body inner)
                                       (progn (note-place inner)
                                              (body-known-p inner stream kinds)))
                             (setf contents :unknown)))
                          ((and (eq kind :drawing) (not (invisible-record-p inner)))
                           (note-place inner))))
                  record stream kinds)
                 (set-property record :contents contents)
                 (eq contents :known))))
      (note-outline root)
      (let ((known-p (visit-body root)))
        (values places highlighted known-p)))))

(defun same-place-p (old new)
  "Moving a record adds and subtracts offsets, which costs the last digits."
  (and old new
       (every (lambda (a b) (< (abs (- a b)) 1/1000)) old new)))

(defun drawn-place (record place)
  "The rectangle that RECORD draws in when it is at PLACE, or NIL if it draws nothing."
  (if (not (updating-body-p record))
      place
      (let ((edges '()))
        (labels ((visit (inner)
                   (cond ((holds-records-p inner)
                          (map-over-output-records #'visit inner))
                         ((not (invisible-record-p inner))
                          (push (record-place inner) edges)))))
          (visit record))
        (when edges
          (destructuring-bind (x1 y1 &rest corner) (record-place record)
            (declare (ignore corner))
            (let ((dx (- (first place) x1)) (dy (- (second place) y1)))
              (loop for (left top right bottom) in edges
                    minimize left into min-x
                    minimize top into min-y
                    maximize right into max-x
                    maximize bottom into max-y
                    finally (return (list (+ min-x dx) (+ min-y dy)
                                          (+ max-x dx) (+ max-y dy))))))))))

(defun changed-places (old-places places)
  "The old and the new places of the records that are new, gone or somewhere else."
  (flet ((changed (places other-places)
           (loop for record being each hash-key of places using (hash-value entry)
                 for place = (unless (same-place-p (rest entry)
                                                   (rest (gethash record other-places)))
                               (drawn-place record (rest entry)))
                 when place collect place)))
    (append (changed old-places places) (changed places old-places))))

(defun earlier-path-p (path next)
  "Whether PATH comes before NEXT in the drawing order. A path begins with the number of a record
in its body, then comes that of the body in the one around it."
  (if (eq (rest path) (rest next))
      (< (first path) (first next))
      (loop for a in (reverse path)
            for b in (reverse next)
            unless (= a b)
              return (< a b))))

(defun drawing-order-kept-p (old-places places)
  "Whether the records that stay in their place are still drawn in the same order."
  (let ((numbers (loop for record being each hash-key of places using (hash-value new)
                       for old = (gethash record old-places)
                       when (same-place-p (rest new) (rest old))
                         collect (cons (first new) (first old)))))
    (loop for ((nil . path) (nil . next)) on (sort numbers #'< :key #'car)
          always (or (null next) (earlier-path-p path next)))))

(defun outline-before (outline dx dy)
  "The rectangle around OUTLINE before its record has moved by DX and DY."
  (with-bounding-rectangle* (x1 y1 x2 y2) outline
    (make-bounding-rectangle (- x1 dx) (- y1 dy) (- x2 dx) (- y2 dy))))

(defun renew-outline (record)
  (unless (get-property record :highlight-record)
    (set-property record :highlight (highlight-repaint-region record))))

(defun repaint-highlight (stream region)
  (if (and *redisplay-comparison*
           (eq stream (redisplay-comparison-stream *redisplay-comparison*)))
      (stream-add-dirty-region stream region)
      (dispatch-repaint stream region)))

(defun carry-highlight (record dx dy)
  "RECORD has moved by DX and DY. Its outline, or the record of what its type has drawn to
highlight it, goes with it."
  (renew-outline record)
  (when-let ((drawing (get-property record :highlight-record)))
    (let ((old-region (get-property record :highlight))
          (parent (output-record-parent drawing)))
      (set-property record :highlight (outline-before old-region (- dx) (- dy)))
      (unless (or (null parent) (moves-its-children-p parent))
        (move-output-record drawing dx dy)
        (when-let ((stream (find-output-record-sheet drawing)))
          (repaint-highlight stream old-region)
          (repaint-highlight stream (get-property record :highlight)))))))

(defun drop-highlight-record (record)
  "Take what the type of RECORD has drawn to highlight it out of the output."
  (when-let ((drawing (get-property record :highlight-record)))
    (rem-property record :highlight-record)
    (rem-property record :highlight)
    (when-let ((parent (output-record-parent drawing)))
      (let ((stream (find-output-record-sheet drawing))
            (region (copy-bounding-rectangle drawing)))
        (delete-output-record drawing parent)
        (when stream
          (repaint-highlight stream region))))))

(defun outlines-inside (old-places places)
  "The highlighted records inside of the units that are gone or somewhere else, as in
LEFT-OUTLINES, and those of them that are still shown."
  (let ((old '()) (shown '()))
    (loop for unit being each hash-key of old-places using (hash-value entry)
          for new = (gethash unit places)
          when (and (updating-body-p unit)
                    (not (same-place-p (rest entry) (rest new))))
            do (destructuring-bind (x1 y1 &rest corner) (record-place unit)
                 (declare (ignore corner))
                 (let ((dx (- x1 (second entry))) (dy (- y1 (third entry))))
                   (labels ((visit (record)
                              (when-let ((outline (get-property record :highlight)))
                                (push (list record (outline-before outline dx dy)
                                            (record-place record dx dy))
                                      old)
                                (when new
                                  (push (list record outline (record-place record)) shown)))
                              (when (holds-records-p record)
                                (map-over-output-records #'visit record))))
                     (map-over-output-records #'visit unit)))))
    (values old shown)))

(defun left-outlines (old-highlighted highlighted)
  "The outlines of the highlighted records that are gone or somewhere else, and the new ones of
those that are somewhere else."
  (loop for (record outline place) in old-highlighted
        for new-place = (third (assoc record highlighted))
        unless (same-place-p place new-place)
          collect outline
          and if new-place
                collect (progn (renew-outline record) (get-property record :highlight))
              else
                do (drop-highlight-record record)))

(defun rectangle-around (places)
  (if (null places)
      +nowhere+
      (loop for (x1 y1 x2 y2) in places
            minimize x1 into left
            minimize y1 into top
            maximize x2 into right
            maximize y2 into bottom
            finally (return (make-bounding-rectangle left top right bottom)))))

(defun compared-region (comparison)
  "The rectangle around what is new, gone or in another place, or NIL if that is not certain."
  (multiple-value-bind (places highlighted known-p)
      (shown-places (redisplay-comparison-record comparison)
                    (redisplay-comparison-stream comparison)
                    (redisplay-comparison-places comparison))
    (let* ((old-places (old-output-places (redisplay-comparison-places comparison)))
           (outlines (multiple-value-bind (old shown) (outlines-inside old-places places)
                       (left-outlines
                        (append old (redisplay-comparison-highlighted comparison))
                        (append shown highlighted)))))
      (dolist (outline outlines)
        (stream-add-dirty-region (redisplay-comparison-stream comparison)
                                 (bounding-rectangle outline)))
      (when (and known-p
                 (redisplay-comparison-known-p comparison)
                 (null outlines)
                 (drawing-order-kept-p old-places places))
        (rectangle-around (changed-places old-places places))))))

(defun surrounded-by-layout-p (record)
  "Whether a record around RECORD may move it when it hears of the change."
  (loop for parent = (output-record-parent record) then (output-record-parent parent)
        while parent
          thereis (typep parent '(or table-output-record item-list-output-record
                                  graph-output-record text-displayed-output-record))))

;;; A body that is redisplayed by itself changes the extents of the records around it while it
;;; runs. When these hear of the change, only what was noted before tells the old extents.

(defvar *extents-before-redisplay* nil
  "NIL or a hash table from records to their extents before the current redisplay.")

(defun note-extent-before (record)
  (when (and *extents-before-redisplay*
             (not (nth-value 1 (gethash record *extents-before-redisplay*))))
    (setf (gethash record *extents-before-redisplay*) (copy-bounding-rectangle record))))

(defun extent-before (record)
  (or (and *extents-before-redisplay*
           (gethash record *extents-before-redisplay*))
      (copy-bounding-rectangle record)))

(defun formatted-around-p (record)
  "Whether a record around RECORD may move or draw something when RECORD changes."
  (loop for parent = (output-record-parent record) then (output-record-parent parent)
        while parent
          thereis (typep parent '(or table-output-record item-list-output-record
                                  bordered-output-record))))

(defun extents-around (record)
  (when (formatted-around-p record)
    (let ((extents (make-hash-table :test #'eq)))
      (loop for parent = (output-record-parent record) then (output-record-parent parent)
            while parent
            do (setf (gethash parent extents) (copy-bounding-rectangle parent)))
      extents)))

(defun note-cell-moves (cell)
  "Note the extents of CELL and of the borders between it and its table before it moves."
  (when *extents-before-redisplay*
    (note-extent-before cell)
    (loop for parent = (output-record-parent cell) then (output-record-parent parent)
          until (typep parent '(or null table-output-record item-list-output-record))
          when (typep parent 'bordered-output-record)
            do (note-extent-before parent))))

(defconstant +most-painted-rectangles+ 8)

(defun few-rectangles (places)
  "At most +MOST-PAINTED-RECTANGLES+ rectangles that cover PLACES, lists of edges. Those that lie
close together share one, as a region of hundreds of parts costs more than what it saves."
  (let ((rectangles '()))
    (flet ((area (place)
             (destructuring-bind (x1 y1 x2 y2) place
               (* (- x2 x1) (- y2 y1))))
           (around (a b)
             (mapcar #'funcall '(min min max max) a b)))
      (declare (inline area around))
      (dolist (place places rectangles)
        (let ((best nil) (least nil) (own (area place)))
          (loop for rest on rectangles
                for loss = (- (area (around (first rest) place)) (area (first rest)) own)
                when (or (null least) (< loss least))
                  do (setf best rest least loss))
          (if (and best
                   (or (<= least own)
                       (= (length rectangles) +most-painted-rectangles+)))
              (setf (first best) (around (first best) place))
              (push place rectangles)))))))

(defun paint-what-moved-around (record stream)
  "Paint the cells and borders outside of RECORD that its redisplay has moved."
  (when *extents-before-redisplay*
    (let ((places '()))
      (flet ((note-place (rectangle)
               (unless (null-bounding-rectangle-p rectangle)
                 (push (multiple-value-list (bounding-rectangle* rectangle)) places))))
        (maphash (lambda (moved extent)
                   (when (and (typep moved '(or cell-output-record bordered-output-record))
                              (not (region-equal moved extent))
                              (not (record-inside-p moved record)))
                     (note-place extent)
                     (note-place moved)))
                 *extents-before-redisplay*))
      (loop for (x1 y1 x2 y2) in (few-rectangles places)
            do (stream-add-dirty-region stream (make-bounding-rectangle x1 y1 x2 y2))))))

(defun record-inside-p (record around)
  (loop for parent = record then (output-record-parent parent)
        while parent
          thereis (eq parent around)))

(defun note-compared-sets (&rest sets)
  (when-let ((comparison *redisplay-comparison*))
    (let ((region (compared-region comparison)))
      (setf (redisplay-comparison-sets comparison) sets
            (redisplay-comparison-region comparison)
            (if (surrounded-by-layout-p (redisplay-comparison-record comparison))
                nil
                region)))))

(defun invoke-with-redisplay-comparison (continuation record stream)
  (let ((old-extent (copy-bounding-rectangle record))
        (finished-p nil))
    (unwind-protect
         (let ((*redisplay-comparison*
                 (make-redisplay-comparison :record record :stream stream
                                            :places (make-old-output) :known-p t)))
           (multiple-value-prog1 (funcall continuation)
             (setf finished-p t)))
      (unless finished-p
        (stream-add-dirty-region stream old-extent)
        (stream-add-dirty-region stream record)))))

(defmacro with-redisplay-comparison ((record stream) &body body)
  `(flet ((compare () ,@body))
     (declare (dynamic-extent #'compare))
     (invoke-with-redisplay-comparison #'compare ,record ,stream)))

(defun compared-sets-region (stream &rest sets)
  "What to paint for SETS if they are those of the current redisplay, or NIL."
  (when-let ((comparison *redisplay-comparison*))
    (and (eq stream (redisplay-comparison-stream comparison))
         (every #'eq sets (redisplay-comparison-sets comparison))
         (redisplay-comparison-region comparison))))

(defun redisplay (record stream &key (check-overlapping t))
  (redisplay-output-record record stream check-overlapping))

(defmethod redisplay-output-record :around ((record updating-output-record)
                                            (stream updating-output-stream-mixin)
                                            &optional check-overlapping
                                                      x y parent-x parent-y)
  "What REDISPLAY writes does not scroll STREAM. Output that waited before it still does."
  (declare (ignore check-overlapping x y parent-x parent-y))
  (if (stream-redisplaying-p stream)
      (call-next-method)
      (let ((scroll-p (or (needs-scroll-p stream)
                          (stream-current-text-output-record stream))))
        (multiple-value-prog1 (let ((*stream-keeping-place* stream))
                                (call-next-method))
          (when scroll-p
            (setf (needs-scroll-p stream) t)
            (force-output stream))))))

(defun ending-of-body (record)
  "Where the cursor stands at the end of RECORD, counted from its start, and the line there."
  (multiple-value-bind (start-x start-y) (output-record-start-cursor-position record)
    (multiple-value-bind (end-x end-y) (output-record-end-cursor-position record)
      (list* (- end-x start-x) (- end-y start-y) (output-record-end-line record)))))

(defun run-bodies-around-again (record)
  "RECORD has run by itself and ends somewhere else, so what comes after it in the bodies around it
is not where a new display would put it. A cell is laid out by its table, whatever ends in it."
  (loop for parent = (output-record-parent record) then (output-record-parent parent)
        until (or (null parent) (typep parent 'cell-output-record))
        when (updating-body-p parent)
          do (setf (output-record-complete-p parent) nil)))

(defmethod redisplay-output-record ((record updating-output-record)
                                    (stream updating-output-stream-mixin)
                                    &optional (check-overlapping t)
                                              x y parent-x parent-y)
  (with-stream-page-layout (stream (record-text-cursor record)
                                   (record-page-layout record))
    (let ((*current-updating-output* record)
          (stream-cursor (stream-text-cursor stream))
          (extents (unless (stream-redisplaying-p stream) (extents-around record))))
      (empty-stream-cursor stream stream-cursor)
      (setf (cursor-position stream-cursor)
            (redisplay-start-position record x y parent-x parent-y))
      (restore-line-state stream (output-record-start-line record))
      (when (stream-redisplaying-p stream)
        (compute-new-output-records/invoke-displayer record stream)
        (set-updating-output-status record :update)
        (return-from redisplay-output-record))
      (with-deferred-stream-changes (stream)
        (with-redisplay-comparison (record stream)
          (let ((end-line (output-record-end-line record))
                (ending (ending-of-body record)))
            (with-stream-redisplaying (stream)
              (compute-new-output-records record stream)
              (unless (equal ending (ending-of-body record))
                (run-bodies-around-again record))
              ;; Later output outside of RECORD may have moved text of an unchanged line.
              (if (equal end-line (output-record-end-line record))
                  (setf (cursor-line-texts stream-cursor) '())
                  (settle-line stream stream-cursor))))
          (multiple-value-bind (erases moves draws erase-overlapping move-overlapping)
              (compute-difference-set record check-overlapping)
            (note-compared-sets erases moves draws erase-overlapping move-overlapping)
            (let ((*stream-to-flush* stream)
                  (*extents-before-redisplay* extents))
              (note-output-record-child-changed
               (output-record-parent record) record :change
               nil (old-bounds record) stream
               erases moves draws erase-overlapping move-overlapping)
              (paint-what-moved-around record stream)))))))
  (force-output stream))

(defmethod redisplay-output-record ((record output-record)
                                    (stream updating-output-stream-mixin)
                                    &optional check-overlapping x y parent-x parent-y)
  (declare (ignore check-overlapping x y parent-x parent-y))
  (replay record stream)
  (force-output stream))

;;; X and Y are relative to the parent of the record. PARENT-X and PARENT-Y stand in
;;; for the position of the parent.
(defun redisplay-start-position (record x y parent-x parent-y)
  (multiple-value-bind (start-x start-y) (output-record-start-cursor-position record)
    (multiple-value-bind (old-parent-x old-parent-y)
        (if-let ((parent (output-record-parent record)))
          (output-record-position parent)
          (values 0 0))
      (flet ((start (given start parent old-parent)
               (if (or given parent)
                   (+ (or given (- start old-parent))
                      (or parent old-parent))
                   start)))
        (values (start x start-x parent-x old-parent-x)
                (start y start-y parent-y old-parent-y))))))

;;; Suppress the got-sheet/lost-sheet notices during redisplay.

(defmethod note-output-record-lost-sheet :around
    (record (sheet updating-output-stream-mixin))
  (declare (ignore record))
  (unless (stream-redisplaying-p sheet)
    (call-next-method)))

(defmethod note-output-record-got-sheet :around
    (record (sheet updating-output-stream-mixin))
  (declare (ignore record))
  (unless (stream-redisplaying-p sheet)
    (call-next-method)))

(defun kept-in-place-p (record stream)
  "Whether RECORD is a unit of the current redisplay of STREAM that has not moved."
  (when-let ((comparison *redisplay-comparison*))
    (when (eq stream (redisplay-comparison-stream comparison))
      (when-let ((entry (gethash record (old-output-places
                                         (redisplay-comparison-places comparison)))))
        (same-place-p (rest entry) (record-place record))))))

(defmethod note-output-record-got-sheet :around
    ((record standard-updating-output-record) (sheet updating-output-stream-mixin))
  "What has neither run nor moved still has its sheet."
  (unless (kept-in-place-p record sheet)
    (call-next-method)))

;;; Support for explicitly changing output records.
;;; Example where the child of a :SELECT output record may be moved:
#+ (or)
(formatting-item-list (stream)
  (formatting-cell (stream)
    (draw-rectangle* stream 0 0 *size* *size*))
  (updating-output (stream :cache-value t)
    (formatting-cell (stream)
      (draw-rectangle* stream 0 0 30 30 :ink +red+))))

(defun mark-updating-output-changed (record)
  (when (and (not (eq record *current-updating-output*))
             (eq (output-record-dirty record) :select))
    (setf (output-record-dirty record) :modify)
    (let ((parent (parent-updating-output record)))
      (assert (not (null parent)) () "parent of ~S null." record)
      (mark-updating-output-changed parent))))

(defgeneric propagate-to-updating-output (record child mode)
  (:method ((record standard-updating-output-record) child mode)
    (declare (ignore child))
    (when (and (eq mode :move)
               (eq (output-record-dirty record) :select))
      (mark-updating-output-changed record)))
  (:method ((record output-record) child mode)
    (when-let ((parent (output-record-parent record)))
      (propagate-to-updating-output parent child mode))))

(defmethod* (setf output-record-position) :around
  (nx ny (record displayed-output-record))
  ;; Without a parent there is nobody to tell, and the record may have no place yet.
  (if (null (output-record-parent record))
      (call-next-method)
      (with-bounding-rectangle* (x1 y1) record
        (multiple-value-prog1 (call-next-method)
          (unless (and (coordinate= x1 nx) (coordinate= y1 ny))
            (when-let* ((stream (and (slot-exists-p record 'stream)
                                     (slot-value  record 'stream)))
                        (parent (output-record-parent record)))
              (when (stream-redisplaying-p stream)
                (propagate-to-updating-output parent record :move))))))))

(defun paint-redisplayed-region (stream region)
  "Show what changed in REGION, or leave it to the flush of STREAM that follows."
  (if (eq stream *stream-to-flush*)
      (stream-add-dirty-region stream region)
      (dispatch-repaint stream region)))

;;; INCREMENTAL-REDISPLAY takes as input the difference set computed by
;;; COMPUTE-DIFFERENCE-SET and updates the screen. The 5 kinds of updates are
;;; not very well defined in the spec. I understand their semantics thus:
;;;
;;; ERASES, MOVES, and DRAWS refer to records that don't overlap *with other
;;; records that survive in the current rendering*. In other words, they don't
;;; overlap with records that were not considered by COMPUTE-DIFFRENCE-SET,
;;; either because they are children of a clean updating output node or they
;;; are in another part of the output history that is not being redisplayed.
;;;
;;; Another way to think about erases, moves and draws is in terms of a
;;; possible implementation:
;;;
;;; - ERASES regions would be erased
;;; - MOVES regions would be blitted
;;; - DRAWS records would be replayed
;;;
;;; Records in ERASE-OVERLAPPING and MOVE-OVERLAPPING might overlap with any
;;; other record. They need to be implemented by erasing their region on the
;;; screen and then replaying the output history for that region. Thus, any
;;; ordering issues implied by overlapping records is handled correctly. Note
;;; that DRAWS records may be drawn without concern for the history because
;;; they additive. -- jd 2021-12-01
(defmethod incremental-redisplay ((stream updating-output-stream-mixin) position
                                  erases moves draws erase-overlapping move-overlapping)
  (declare (ignore position))
  (let ((regions +nowhere+))
    (flet ((add-region (region)
             (setf regions (region-union regions region))))
      (loop for (record bbox) in erases
            do (note-output-record-lost-sheet record stream)
               (add-region bbox))
      (loop for (record old-bbox) in moves
            do (add-region old-bbox)
               (add-region record))
      (loop for (record bbox) in draws
            do (note-output-record-got-sheet record stream)
               (add-region bbox))
      (loop for (record bbox) in erase-overlapping
            do (note-output-record-lost-sheet record stream)
               (add-region bbox))
      (loop for (nil bbox) in move-overlapping
            do (add-region bbox)))
    (paint-redisplayed-region
     stream (or (compared-sets-region stream erases moves draws
                                      erase-overlapping move-overlapping)
                regions))))


;;; Notification protocol for the record change propagation. The function
;;; NOTE-OUTPUT-RECORD-CHILD-CHANGED propagates changes upwards.

(defun moves-cells-p (record)
  "Whether RECORD is or holds cells of a table or an item list around it, whose places it cannot
know. New cells are at 0, 0, and columns can change in a row that keeps its extent."
  (loop for part = record then (output-record-parent part)
        until (typep part '(or null cell-output-record))
        do (typecase part
             ((or row-output-record column-output-record)
              (return t))
             ((or table-output-record item-list-output-record)
              (return (not (eq part record)))))))

(defmethod propagate-output-record-changes-p
    (record child mode
     &optional old-position
               (old-bounding-rectangle (and (typep child 'standard-updating-output-record)
                                            (old-bounds child))))
  (declare (ignore mode old-position))
  (and record
       (or (null old-bounding-rectangle)
           (not (region-equal child old-bounding-rectangle))
           (moves-cells-p child))))

(defmethod propagate-output-record-changes
    (record child mode &optional old-position old-bounding-rectangle
                                 erases moves draws erase-overlapping move-overlapping)
  (declare (ignore old-position))
  (ecase mode
    (:none
     nil)
    (:add
     (recompute-extent-for-new-child record child))
    (:delete
     (with-bounding-rectangle* (x1 y1 x2 y2) child
       (recompute-extent-for-changed-child record child x1 y1 x2 y2)))
    ((:change :move :clear)
     (with-bounding-rectangle* (x1 y1 x2 y2) old-bounding-rectangle
       (recompute-extent-for-changed-child record child x1 y1 x2 y2))))
  (values :change erases moves draws erase-overlapping move-overlapping))

(defmethod note-output-record-child-changed
    (record child mode old-position old-bounding-rectangle stream
     &optional erases moves draws erase-overlapping move-overlapping)
  (when (stream-redisplaying-p stream)
    (return-from note-output-record-child-changed))
  (if (propagate-output-record-changes-p
       record child mode old-position old-bounding-rectangle)
      (let ((old-bbox (extent-before record)))
        (multiple-value-bind (mode erases moves draws
                              erase-overlapping move-overlapping)
            (with-stream-history-locked (stream :propagate)
              (propagate-output-record-changes
               record child mode old-position old-bounding-rectangle
               erases moves draws erase-overlapping move-overlapping))
          (note-output-record-child-changed
           (output-record-parent record) record mode nil old-bbox stream
           erases moves draws erase-overlapping move-overlapping)))
      (incremental-redisplay stream nil erases moves draws
                             erase-overlapping move-overlapping)))
