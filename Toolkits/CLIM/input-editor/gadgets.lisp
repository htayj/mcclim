(in-package #:clim-internals)

;;;
;;; TEXT-EDITING-GADGET implements all behavior (and initargs) expected from
;;; TEXT-FIELD-PANE and TEXT-EDITOR-PANE. Both classes differ by default
;;; initarg values (i.e TEXT-FIELD-PANE does not allow line breaks).
;;;
;;; TODO ("nice to have" extensions)
;;;
;;;   (end-of-line-action :initarg :end-of-line-action)
;;;   (end-of-page-action :initarg :end-of-page-action)
;;;
;;; FIXME a lot of functionality here duplicates computations for editing
;;; streams. Consider making generic gadgets also clim stream panes.

(defclass text-editing-gadget (edward-mixin text-editor)
  ((allow-line-breaks
    :reader allow-line-breaks
    :initarg :allow-line-breaks) ; single line?
   (activation-gestures :accessor activation-gestures
                        :initarg :activation-gestures)
   (scroller :accessor text-gadget-scroller
             :initform nil
             :documentation "The scroller pane that was made with the gadget, or NIL.")
   (end-of-line-action :reader gadget-end-of-line-action
                       :initarg :end-of-line-action
                       :type (member :allow :wrap*)
                       :documentation "What happens to a line that is wider than the view: it
goes on beyond it, or it is shown in several rows that end behind blanks.")
   (view-size :accessor view-size
              :initform nil
              :documentation "The width and the height of what is seen of the gadget, or NIL
before it is laid out.")
   (row-count-changed-callback :reader gadget-row-count-changed-callback
                               :initarg :row-count-changed-callback)
   (told-row-count :accessor told-row-count
                   :initform 1
                   :documentation "The last number for ROW-COUNT-CHANGED-CALLBACK. An empty
gadget has one row.")
   (shown-rows :accessor shown-rows
               :initform '()
               :documentation "What the visible rows showed after the last event: a list of
(number . look), see ROW-LOOK.")
   (painted-row-count :accessor painted-row-count
                      :initform 0
                      :documentation "How many rows may be in the window, counted from the
first row of the buffer: those after the last event and those painted since."))
  (:default-initargs :allow-line-breaks t
                     :end-of-line-action :allow
                     :row-count-changed-callback nil
                     :activation-gestures '()))

(defmethod shared-initialize :before
    ((gadget text-editing-gadget) slot-names &key (end-of-line-action :allow))
  (declare (ignore slot-names))
  (check-type end-of-line-action (member :allow :wrap*)))

(defun edit-cursor-width (gadget)
  (let ((cursor (edit-cursor gadget)))
    (if (cursor-state cursor)
        (cursor-width cursor)
        0)))

(defmethod editor-row-width ((gadget text-editing-gadget))
  (when (eq (gadget-end-of-line-action gadget) :wrap*)
    (let ((width (if-let ((size (view-size gadget)))
                   (first size)
                   (* (text-style-width (medium-text-style gadget) gadget)
                      (or (text-editor-ncolumns gadget) (usual-text-size gadget))))))
      (max 1 (- width (edit-cursor-width gadget))))))

(defmethod gadget-row-count ((gadget text-editing-gadget))
  (editor-row-count gadget))

(defmethod row-count-changed-callback ((gadget text-editing-gadget) client gadget-id count)
  (declare (ignore client gadget-id))
  (invoke-callback gadget (gadget-row-count-changed-callback gadget) count))

(defun tell-row-count (gadget)
  "Call ROW-COUNT-CHANGED-CALLBACK if GADGET has another number of rows than it told last."
  (when (view-size gadget)
    (let ((count (gadget-row-count gadget)))
      (unless (= count (told-row-count gadget))
        (setf (told-row-count gadget) count)
        (row-count-changed-callback gadget (gadget-client gadget) (gadget-id gadget) count)))))

(defun ask-for-text-space (gadget)
  "Ask for the space that the text needs. A program that is told the number of rows sets the
height itself, and then only the part of GADGET that can be scrolled gets another size."
  (when (or (pane-viewport gadget)
            (null (gadget-row-count-changed-callback gadget)))
    (change-space-requirements gadget))
  (tell-row-count gadget))

(defmethod pane-default-colors ((pane text-editing-gadget))
  (values +black+ +white+))

(defmethod pane-frame-colors ((pane text-editing-gadget))
  (values nil nil))

(defmethod ie-insert-newline :around
    ((sheet text-editing-gadget) buffer event numarg)
  (declare (ignore buffer event numarg))
  (if (allow-line-breaks sheet)
      (call-next-method)
      (beep sheet)))

(defmethod ie-insert-newline-after-cursor :around
    ((sheet text-editing-gadget) buffer event numarg)
  (declare (ignore buffer event numarg))
  (if (allow-line-breaks sheet)
      (call-next-method)
      (beep sheet)))

;;; A gadget without line breaks keeps the newlines of a text inside its line.
(defun insert-gadget-text (gadget items)
  (let ((cursor (edit-cursor gadget)))
    (if (allow-line-breaks gadget)
        (smooth-insert-input cursor items)
        (smooth-insert-line cursor items))))

(defmethod ie-yank-kill-ring
    ((sheet text-editing-gadget) (buffer cluffer:buffer) event numarg)
  (declare (ignore event numarg))
  (when (editable-p sheet)
    (find-slide sheet :yank (edit-cursor sheet))
    (insert-gadget-text sheet (edward-yank-kill sheet))))

(defmethod ie-yank-next-item
    ((sheet text-editing-gadget) (buffer cluffer:buffer) event numarg)
  (declare (ignore event numarg))
  (when (editable-p sheet)
    (when-let ((items (edward-yank-next sheet)))
      (let ((slide (find-slide sheet :yank)))
        (assert (mark-attached-p slide))
        (if (allow-line-breaks sheet)
            (smooth-replace-input slide items)
            (smooth-replace-line  slide items))))))

(defmethod ie-cut ((sheet text-editing-gadget) (buffer cluffer:buffer) event numarg)
  (declare (ignore event numarg))
  (when (editable-p sheet)
    (call-next-method)))

(defmethod ie-paste ((sheet text-editing-gadget) (buffer cluffer:buffer) event numarg)
  (declare (ignore event numarg))
  (cond ((not (editable-p sheet))
         (beep sheet))
        ((allow-line-breaks sheet)
         (call-next-method))
        ((let ((slide (find-slide sheet :select))
               (string (clime:request-selection sheet :clipboard 'string)))
           (unless (emptyp string)
             (if (mark-attached-p slide)
                 (smooth-replace-line slide string)
                 (insert-gadget-text sheet string)))))))

(defmethod ie-request-primary
    ((sheet text-editing-gadget) (buffer cluffer:buffer) event numeric-argument)
  (declare (ignore numeric-argument))
  (cond ((not (editable-p sheet))
         (beep sheet))
        ((allow-line-breaks sheet)
         (call-next-method))
        (t
         (when (typep event 'pointer-event)
           (multiple-value-bind (line position)
               (edward-cursor-position-from-coordinates sheet
                                                        (pointer-event-x event)
                                                        (pointer-event-y event))
             (smooth-set-position (edit-cursor sheet) line position)))
         (if-let ((string (climb:request-selection sheet :primary 'string)))
           (insert-gadget-text sheet string)
           (beep sheet)))))

(defun fix-cursors (gadget)
  (let* ((ts (medium-text-style gadget))
         (as (text-style-ascent ts gadget))
         (ds (text-style-descent ts gadget))
         (editable (editable-p gadget)))
    (do-cursors (cursor gadget)
      (when (typep cursor 'standard-text-cursor)
        (setf (cursor-sheet cursor) gadget)
        (setf (cursor-offset cursor) (values 0 as))
        (setf (cursor-extent cursor) (values 0 ds))
        (setf (cursor-visibility cursor) editable)))))

(defmethod forget-text-measures ((gadget text-editing-gadget))
  (setf (measured-style gadget) nil)
  (when (sheet-grafted-p gadget)
    (fix-cursors gadget)))

(defmethod note-sheet-grafted :after ((gadget text-editing-gadget))
  (setf (measured-style gadget) nil)
  (fix-cursors gadget))

(defmethod initialize-instance :after ((gadget text-editing-gadget) &key value)
  (setf (gadget-value gadget) value))

(defmethod (setf editable-p) :around (new-value (object text-editing-gadget))
  (let ((old-value (editable-p object)))
    (multiple-value-prog1 (call-next-method)
      (unless (eq (not old-value) (not new-value))
        (setf (cursor-visibility (edit-cursor object)) (and new-value t))
        (note-pane-contents-changed object)))))

(defmethod gadget-value ((sheet text-editing-gadget))
  (copy-seq (internal-buffer-string (editor-buffer sheet))))

(defmethod gadget-current-selection ((gadget text-editing-gadget))
  (let ((slide (find-slide gadget :select)))
    (when (mark-attached-p slide)
      (let ((string (slide-string slide)))
        (unless (emptyp string)
          string)))))

(defmethod (setf gadget-value) (new-value (sheet text-editing-gadget) &rest args)
  (declare (ignore args))
  (forget-last-commands sheet)
  (smooth-clean-buffer (editor-buffer sheet) (edit-cursor sheet))
  (insert-gadget-text sheet new-value)
  (ask-for-text-space sheet)
  (dispatch-repaint sheet (sheet-region sheet)))

(defmethod handle-event :around ((sheet text-editing-gadget) event)
  (with-activation-gestures ((activation-gestures sheet) :override t)
    (if (and (sheet-grafted-p sheet) (activation-gesture-p event))
        (activate-callback sheet (gadget-client sheet) (gadget-id sheet))
        (call-next-method))))

(defun editor-line-height (gadget)
  (text-style-height (medium-text-style gadget) gadget))

(defun row-part (row-start &optional start end)
  "START and END counted from ROW-START, or NIL without them."
  (when start
    (list (- start row-start) (- end row-start))))

(defun map-over-rows-in-region (function gadget region)
  "Call FUNCTION with each row of GADGET that may draw in REGION: its line, its number, its start,
its end and the number of the line. What a row draws can reach into the row above and the row below."
  (let ((region (region-intersection region (sheet-region gadget))))
    (unless (region-equal region +nowhere+)
      (with-bounding-rectangle* (nil y1 nil y2) region
        (let ((line-height (editor-line-height gadget)))
          (map-over-rows function gadget
                         (max 0 (1- (floor y1 line-height)))
                         (min (editor-row-count gadget)
                              (1+ (ceiling y2 line-height)))))))))

(defun slide-extent (slide)
  "The line number and the position of the start of SLIDE, and those of its end, or NIL."
  (when (mark-attached-p slide)
    (list (cluffer:line-number (lcursor slide)) (cluffer:cursor-position (lcursor slide))
          (cluffer:line-number (rcursor slide)) (cluffer:cursor-position (rcursor slide)))))

(defun extent-part (extent line-number start end)
  "The start and the end of what EXTENT has between START and END of a line, or NIL."
  (when extent
    (destructuring-bind (first first-position last last-position) extent
      (when (<= first line-number last)
        (let ((start (if (= first line-number) (max start first-position) start))
              (end (if (= last line-number) (min end last-position) end)))
          (when (< start end)
            (values start end)))))))

(defun marked-pre-edit-part (gadget extent line line-number)
  "The part of the pre-edited text in LINE that the input method marks, or NIL for all of it."
  (let ((properties (mark-properties (find-slide gadget :pre-edit))))
    (when-let ((mark-start (getf properties :cursor-start))
               (mark-end (getf properties :cursor-end)))
      (multiple-value-bind (start end)
          (extent-part extent line-number 0 (cluffer:item-count line))
        (when start
          (let ((mark-start (min end (+ start mark-start)))
                (mark-end (min end (+ start mark-end))))
            (unless (and (= mark-start start) (= mark-end end))
              (values mark-start mark-end))))))))

(defun row-look (gadget line line-number start end selection pre-edit)
  "What the row of LINE from START to END shows, to be compared with EQUAL. SELECTION and
PRE-EDIT are the extents of these slides."
  (let ((cursor (edit-cursor gadget))
        (string (shown-line-string line))
        (pre-edit-part (multiple-value-call #'row-part start
                         (extent-part pre-edit line-number start end))))
    (list (if (and (zerop start) (= end (length string)))
              string
              (subseq string start end))
          (and (cursor-active cursor)
               (eq line (cluffer:line cursor))
               (position-in-row-p line (cluffer:cursor-position cursor) start end)
               (- (cluffer:cursor-position cursor) start))
          (multiple-value-call #'row-part start (extent-part selection line-number start end))
          (when pre-edit-part
            (list pre-edit-part
                  (multiple-value-call #'row-part start
                    (marked-pre-edit-part gadget pre-edit line line-number))
                  (getf (mark-properties (find-slide gadget :pre-edit)) :active))))))

(defun repaint-changed-rows (gadget)
  "Repaint the visible rows of GADGET that look different than after the last event."
  (let ((visible (sheet-visible-region gadget))
        (line-height (editor-line-height gadget))
        (old-rows (shown-rows gadget))
        (new-rows '())
        (row-count (editor-row-count gadget))
        (painted-count (painted-row-count gadget))
        (selection (slide-extent (find-slide gadget :select)))
        (pre-edit (slide-extent (find-slide gadget :pre-edit)))
        (ranges '()))
    (map-over-rows-in-region
     (lambda (line number start end line-number)
       (push (cons number (row-look gadget line line-number start end selection pre-edit))
             new-rows))
     gadget visible)
    (setf (shown-rows gadget) new-rows
          (painted-row-count gadget) row-count)
    (flet ((note-change (number)
             (if (and ranges (<= (- number (cdr (first ranges))) 2))
                 (setf (cdr (first ranges)) number)
                 (push (cons number number) ranges))))
      (loop for number in (sort (union (mapcar #'car old-rows) (mapcar #'car new-rows)) #'<)
            while (< number row-count)
            unless (equal (assoc number old-rows) (assoc number new-rows))
              do (note-change number))
      (when (< row-count painted-count)
        (note-change row-count)
        (setf (cdr (first ranges)) (1- painted-count))))
    (unless (region-equal visible +nowhere+)
      (with-bounding-rectangle* (x1 nil x2 nil) visible
        (loop for (first . last) in ranges
              do (dispatch-repaint gadget
                                   (make-rectangle* x1 (floor (* (1- first) line-height))
                                                    x2 (ceiling (* (+ last 2) line-height)))))))))

(defun place-edit-cursor (gadget)
  (let ((cursor (edit-cursor gadget)))
    (when (cursor-active cursor)
      (multiple-value-bind (x y) (editor-cursor-place gadget cursor)
        (setf (cursor-position cursor) (values x y))))))

(defun update-gadget (sheet)
  "Show what an event has changed in SHEET, unless a callback has taken it away."
  (when (sheet-grafted-p sheet)
    (ask-for-text-space sheet))
  (when (sheet-grafted-p sheet)
    (place-edit-cursor sheet)
    (repaint-changed-rows sheet)
    (let ((edit (edit-cursor sheet)))
      (scroll-extent* sheet edit))))

;;; The view is the viewport of the gadget, or the gadget itself if it has none.

(defmethod note-view-size ((gadget text-editing-gadget) width height)
  (let ((old-width (first (view-size gadget))))
    (setf (view-size gadget) (list width height))
    (when (and (eq (gadget-end-of-line-action gadget) :wrap*)
               (not (eql old-width width)))
      (setf (pane-space-requirement gadget) nil)
      (dispatch-repaint gadget +everywhere+))))

(defun show-edit-cursor (gadget)
  "Scroll GADGET, whose view has another size, so far that its cursor is seen."
  (when (and (pane-viewport gadget) (cursor-active (edit-cursor gadget)))
    (place-edit-cursor gadget)
    (with-bounding-rectangle* (x1 y1 x2 y2) (pane-viewport-region gadget)
      (with-bounding-rectangle* (left top right bottom) (edit-cursor gadget)
        (scroll-extent gadget
                       (snap-viewport x1 x2 left right)
                       (snap-viewport y1 y2 top bottom))))))

(defmethod note-view-laid-out ((gadget text-editing-gadget) new-size-p)
  (when (and new-size-p
             (or (eq (gadget-end-of-line-action gadget) :wrap*)
                 (gadget-row-count-changed-callback gadget)))
    (show-edit-cursor gadget))
  (tell-row-count gadget))

(defmethod allocate-space :after ((gadget text-editing-gadget) width height)
  (unless (pane-viewport gadget)
    (let ((old-size (view-size gadget)))
      (note-view-size gadget width height)
      (if (and (eq (gadget-end-of-line-action gadget) :wrap*)
               (not (eql (first old-size) width)))
          (ask-for-text-space gadget)
          (tell-row-count gadget)))))

;;; The place for the input method is told after the command, and before the gadget is painted.
(defmethod note-input-editor-command-executed :before ((sheet text-editing-gadget) type)
  (declare (ignore type))
  (when (editor-row-width sheet)
    (place-edit-cursor sheet)))

(defmethod note-input-editor-command-executed ((sheet text-editing-gadget) type)
  (case type
    ((:edit :kill :yank :push)
     (value-changed-callback sheet
                             (gadget-client sheet)
                             (gadget-id sheet)
                             (gadget-value sheet)))))

(defvar *unused-key-sheet* nil
  "The sheet that gets the keys that a text gadget inside of it does not use, or NIL.")

(defmethod handle-event ((sheet text-editing-gadget) (event key-press-event))
  (cond ((handle-input-editor-event sheet event)
         (update-gadget sheet))
        ((and *unused-key-sheet* (sheet-ancestor-p sheet *unused-key-sheet*))
         (handle-event *unused-key-sheet* event))
        (t
         (call-next-method))))

(defmethod handle-event ((sheet text-editing-gadget) (event pointer-event))
  (if (handle-input-editor-event sheet event)
      (update-gadget sheet)
      (call-next-method)))

(defmethod handle-event ((sheet text-editing-gadget)
                         (event window-manager-focus-event))
  (when (editable-p sheet)
    (stream-set-input-focus sheet)))

(defmethod handle-event
    ((sheet text-editing-gadget) (event window-ime-preedit-event))
  (if (handle-input-editor-event sheet event)
      (update-gadget sheet)
      (call-next-method)))

(defmethod handle-event
    ((sheet text-editing-gadget) (event window-ime-commit-event))
  (if (handle-input-editor-event sheet event)
      (update-gadget sheet)
      (call-next-method)))

(defmethod handle-event :after
    ((sheet text-editing-gadget) (event window-ime-commit-event))
  ;; enable and update cursor rectangle
  (when-let ((port (port sheet)))
    (set-mirror-ime port sheet t)
    (setf (ime-composing-p port) nil)))

(defmethod note-input-focus-changed ((sheet text-editing-gadget) state)
  (declare (ignore state))
  (dispatch-repaint sheet (sheet-region sheet)))

(defun edited-gadget-p (gadget)
  "Whether the keys go to GADGET, or will when the keyboard comes back from another program."
  (when-let ((port (port gadget)))
    (eq gadget (port-keyboard-input-focus port))))

(defmethod handle-repaint ((sheet text-editing-gadget) region)
  (place-edit-cursor sheet)
  (let* ((edit-cursor (edit-cursor sheet))
         (line-height (editor-line-height sheet))
         (selection (slide-extent (find-slide sheet :select)))
         (pre-edit (slide-extent (find-slide sheet :pre-edit)))
         (pre-edit-active-p (getf (mark-properties (find-slide sheet :pre-edit)) :active)))
    (labels ((draw-rect (string start i0 i1 y)
               (draw-rectangle* sheet
                                (text-size sheet string :start start :end i0) y
                                (text-size sheet string :start start :end i1) (+ y line-height)
                                :ink +light-blue+))
             (draw-underline (string start i0 i1 y &rest options)
               (let ((underline-y (+ y line-height 2)))
                 (apply #'draw-line* sheet
                        (text-size sheet string :start start :end i0) underline-y
                        (text-size sheet string :start start :end i1) underline-y
                        options)))
             (draw-pre-edit (line line-number string start end y)
               (multiple-value-bind (i0 i1) (extent-part pre-edit line-number start end)
                 (when i0
                   (draw-underline string start i0 i1 y :line-dashes #(5 3))
                   (multiple-value-bind (mark-start mark-end)
                       (marked-pre-edit-part sheet pre-edit line line-number)
                     (when mark-start
                       (let ((mark-start (max i0 mark-start))
                             (mark-end (min i1 mark-end)))
                         (when (<= mark-start mark-end)
                           (draw-underline string start mark-start mark-end y
                                           :line-thickness 2))))))))
             (note-look (line number start end line-number)
               ;; What this paints may be newer than what the last event left.
               (when-let ((shown (assoc number (shown-rows sheet))))
                 (unless (equal (cdr shown) (row-look sheet line line-number start end
                                                            selection pre-edit))
                   (setf (shown-rows sheet) (remove shown (shown-rows sheet))))))
             (draw-row (line number start end line-number)
               (note-look line number start end line-number)
               (maxf (painted-row-count sheet) (1+ number))
               (let ((string (shown-line-string line))
                     (y (* number line-height)))
                 (multiple-value-bind (i0 i1) (extent-part selection line-number start end)
                   (when i0
                     (draw-rect string start i0 i1 y)))
                 (draw-text* sheet string 0 y :start start :end end :align-x :left :align-y :top)
                 (when pre-edit-active-p
                   (draw-pre-edit line line-number string start end y))
                 (when (and (cursor-active edit-cursor)
                            (edited-gadget-p sheet)
                            (eq line (cluffer:line edit-cursor))
                            (position-in-row-p line (cluffer:cursor-position edit-cursor)
                                               start end))
                   (draw-design sheet edit-cursor)))))
      (map-over-rows-in-region #'draw-row sheet region))))

(defgeneric usual-text-size (gadget)
  (:documentation "The columns and lines of GADGET if it was given NIL for them.")
  (:method ((gadget text-editing-gadget))
    (values 20 1)))

(defmethod spacing-value-to-device-units ((gadget text-editing-gadget) x)
  (let ((unit (and (consp x) (second x))))
    (flet ((size (function)
             (* (first x) (funcall function (medium-text-style gadget) gadget))))
      (case unit
        (:character (size #'text-style-width))
        (:line (size #'text-style-height))
        (t (call-next-method))))))

(defmethod compose-space ((sheet text-editing-gadget) &key width height)
  (declare (ignore width height))
  (multiple-value-bind (buffer-w buffer-h)
      (edward-buffer-extent sheet)
    (incf buffer-w (edit-cursor-width sheet))
    (let* ((text-style (medium-text-style sheet))
           (ts-w (text-style-width text-style sheet))
           (ts-h (text-style-height text-style sheet))
           (min-w (* ts-w (or (text-editor-ncolumns sheet) (usual-text-size sheet))))
           (min-h (* ts-h (or (text-editor-nlines sheet)
                              (nth-value 1 (usual-text-size sheet)))))
           (result-w (cond ((null (editor-row-width sheet)) (max min-w buffer-w))
                           ((and (view-size sheet) (pane-viewport sheet)) buffer-w)
                           (t min-w)))
           (result-h (max min-h buffer-h)))
      (make-space-requirement
       :width  result-w :min-width  min-w :max-width  +fill+
       :height result-h :min-height min-h :max-height +fill+))))

(defclass text-field-pane (text-editing-gadget)
  ()
  (:default-initargs :nlines 1
                     :ncolumns 20
                     ;; :end-of-line-action :scroll
                     :allow-line-breaks nil
                     :activation-gestures *standard-activation-gestures*))

(defun text-gadget-scroller-sizes (realizer pane)
  (with-sheet-medium-bound (pane (allocate-medium (port realizer) pane))
    (let ((space (compose-space pane)))
      (list :min-width (space-requirement-min-width space)
            :min-height (space-requirement-min-height space)
            :width (space-requirement-min-width space)
            :height (space-requirement-min-height space)
            :max-width (space-requirement-max-width space)
            :max-height (space-requirement-max-height space)))))

(defun wrap-text-gadget-pane (realizer pane)
  (let ((scroller (wrap-clim-pane pane nil :scroll-bars
                                  (list* nil (text-gadget-scroller-sizes realizer pane)))))
    (setf (text-gadget-scroller pane) scroller)))

(defun resize-text-gadget-scroller (pane)
  (when-let ((scroller (text-gadget-scroller pane))
             (manager (frame-manager (pane-frame pane))))
    (apply #'change-space-requirements scroller (text-gadget-scroller-sizes manager pane))
    (note-first-size-options scroller)))

(defmethod (setf gadget-columns) :after (columns (gadget text-editing-gadget))
  (declare (ignore columns))
  (setf (pane-space-requirement gadget) nil)
  (resize-text-gadget-scroller gadget))

(defmethod (setf gadget-lines) :after (lines (gadget text-editing-gadget))
  (declare (ignore lines))
  (setf (pane-space-requirement gadget) nil)
  (resize-text-gadget-scroller gadget))

(defmethod make-pane-1 :around
    (realizer frame (type (eql :text-field)) &rest initargs)
  (declare (ignore frame initargs))
  (let ((pane (call-next-method)))
    (if (typep pane 'text-field-pane)
        (wrap-text-gadget-pane realizer pane)
        pane)))

(defclass text-editor-pane (text-editing-gadget)
  ()
  (:default-initargs :nlines 6
                     :ncolumns 20))

(defmethod usual-text-size ((gadget text-editor-pane))
  (values 20 6))

(defmethod make-pane-1 :around
    (realizer frame (class (eql :text-editor)) &rest initargs)
  (declare (ignore frame initargs))
  (let ((pane (call-next-method)))
    (if (typep pane 'text-editor-pane)
        (wrap-text-gadget-pane realizer pane)
        pane)))
