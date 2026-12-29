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
   (shown-lines :accessor shown-lines
                :initform '()
                :documentation "What the visible lines showed after the last event: a list
of (number . look), see LINE-LOOK.")
   (painted-line-count :accessor painted-line-count
                       :initform 0
                       :documentation "How many lines may be in the window, counted from the
first line of the buffer: those after the last event and those painted since."))
  (:default-initargs :allow-line-breaks t
                     :activation-gestures '()))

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
  (change-space-requirements sheet)
  (dispatch-repaint sheet (sheet-region sheet)))

(defmethod handle-event :around ((sheet text-editing-gadget) event)
  (with-activation-gestures ((activation-gestures sheet) :override t)
    (if (and (sheet-grafted-p sheet) (activation-gesture-p event))
        (activate-callback sheet (gadget-client sheet) (gadget-id sheet))
        (call-next-method))))

(defun editor-line-height (gadget)
  (text-style-height (medium-text-style gadget) gadget))

(defun map-over-lines-in-region (function gadget region)
  "Call FUNCTION with each line of GADGET that may draw in REGION, and its number. What a
line draws can reach into the line above and the line below."
  (let ((region (region-intersection region (sheet-region gadget))))
    (unless (region-equal region +nowhere+)
      (with-bounding-rectangle* (nil y1 nil y2) region
        (let ((buffer (editor-buffer gadget))
              (line-height (editor-line-height gadget)))
          (map-over-numbered-lines function buffer
                                   (max 0 (1- (floor y1 line-height)))
                                   (min (cluffer:line-count buffer)
                                        (1+ (ceiling y2 line-height)))))))))

(defun line-look (gadget line number)
  "What LINE shows, to be compared with EQUAL."
  (flet ((slide-part (slide)
           (when (mark-attached-p slide)
             (let ((first (cluffer:line-number (lcursor slide)))
                   (last (cluffer:line-number (rcursor slide))))
               (when (<= first number last)
                 (list (if (= first number) (cluffer:cursor-position (lcursor slide)) 0)
                       (if (= last number)
                           (cluffer:cursor-position (rcursor slide))
                           (cluffer:item-count line))))))))
    (let ((cursor (edit-cursor gadget))
          (pre-edit (find-slide gadget :pre-edit)))
      (list (shown-line-string line)
            (and (cursor-active cursor)
                 (eq line (cluffer:line cursor))
                 (cluffer:cursor-position cursor))
            (slide-part (find-slide gadget :select))
            (when-let ((part (slide-part pre-edit)))
              (append part (mark-properties pre-edit) '()))))))

(defun repaint-changed-lines (gadget)
  "Repaint the visible lines of GADGET that look different than after the last event."
  (let ((visible (sheet-visible-region gadget))
        (line-height (editor-line-height gadget))
        (old-lines (shown-lines gadget))
        (new-lines '())
        (line-count (cluffer:line-count (editor-buffer gadget)))
        (painted-count (painted-line-count gadget))
        (ranges '()))
    (map-over-lines-in-region
     (lambda (line number)
       (push (cons number (line-look gadget line number)) new-lines))
     gadget visible)
    (setf (shown-lines gadget) new-lines
          (painted-line-count gadget) line-count)
    (flet ((note-change (number)
             (if (and ranges (<= (- number (cdr (first ranges))) 2))
                 (setf (cdr (first ranges)) number)
                 (push (cons number number) ranges))))
      (loop for number in (sort (union (mapcar #'car old-lines) (mapcar #'car new-lines)) #'<)
            while (< number line-count)
            unless (equal (assoc number old-lines) (assoc number new-lines))
              do (note-change number))
      (when (< line-count painted-count)
        (note-change line-count)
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
      (setf (cursor-position cursor)
            (values (nth-value 2 (text-size gadget (shown-line-string (cluffer:line cursor))
                                            :end (cluffer:cursor-position cursor)))
                    (* (cluffer:line-number cursor) (editor-line-height gadget)))))))

(defun update-gadget (sheet)
  "Show what an event has changed in SHEET, unless a callback has taken it away."
  (when (sheet-grafted-p sheet)
    (change-space-requirements sheet)
    (place-edit-cursor sheet)
    (repaint-changed-lines sheet)
    (let ((edit (edit-cursor sheet)))
      (scroll-extent* sheet edit))))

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
         (current-y 0)
         ;; Selection
         (select-slide (find-slide sheet :select))
         ;; Pre-edit
         (pre-edit-slide (find-slide sheet :pre-edit)))
    (unless (mark-attached-p select-slide)
      (setf select-slide nil))
    (unless (and (mark-attached-p pre-edit-slide)
                 (getf (mark-properties pre-edit-slide) :active))
      (setf pre-edit-slide nil))
    (labels ((draw-cursor (line)
               (when (and (cursor-active edit-cursor)
                          (edited-gadget-p sheet)
                          (eq line (cluffer:line edit-cursor)))
                 (draw-design sheet edit-cursor)))
             (fix-select (slide line text draw-fun)
               (when (mark-attached-p slide)
                 (let ((select-i0 (cluffer:cursor-position (lcursor slide)))
                       (select-i1 (cluffer:cursor-position (rcursor slide))))
                   (case (slide-compare slide line)
                     (-3 #| [ ] L |#)
                     (-2 #| [ L ] L |#
                      (funcall draw-fun text 0 select-i1))
                     (-1 #| [ L ] |#
                      (funcall draw-fun text 0 (cluffer:item-count line)))
                     (0  #| [L] |#
                      (funcall draw-fun text 0 (cluffer:item-count line)))
                     (+1 #| L [ ] L |#
                      (funcall draw-fun text select-i0 select-i1))
                     (+2 #| L [ L ] |#
                      (funcall draw-fun text select-i0 (cluffer:item-count line)))
                     (+3 #| L [ ] |#)))))
             (draw-rect (string i0 i1)
               (let ((x1 (text-size sheet string :start 0 :end i0))
                     (x2 (text-size sheet string :start 0 :end i1))
                     (y2 (+ current-y line-height)))
                 (draw-rectangle* sheet x1 current-y x2 y2 :ink +light-blue+)))
             (draw-preedit-text (string i0 i1)
               (let ((x1 (text-size sheet string :start 0 :end i0))
                     (x2 (text-size sheet string :start 0 :end i1))
                     (underline-y (+ current-y line-height 2)))
                 ;; Draw dashed line for entire completion:
                 (draw-line* sheet x1 underline-y x2 underline-y :line-dashes #(5 3))
                 ;; Then draw solid line under a sub-selection
                 (if-let ((cursor-start (getf (mark-properties pre-edit-slide) :cursor-start))
                          (cursor-end (getf (mark-properties pre-edit-slide) :cursor-end)))
                   (let* ((cur-i0 (min i1 (+ i0 cursor-start)))
                          (cur-i1 (min i1 (+ i0 cursor-end)))
                          (cx1 (text-size sheet string :start 0 :end cur-i0))
                          (cx2 (text-size sheet string :start 0 :end cur-i1)))
                     (unless (and (= cur-i1 i1) (= cur-i0 i0))
                       (draw-line* sheet cx1 underline-y cx2 underline-y
                                   :line-thickness 2))))))
             (note-look (line number)
               ;; What this paints may be newer than what the last event left.
               (when-let ((shown (assoc number (shown-lines sheet))))
                 (unless (equal (cdr shown) (line-look sheet line number))
                   (setf (shown-lines sheet) (remove shown (shown-lines sheet))))))
             (draw-line (line number)
               (note-look line number)
               (maxf (painted-line-count sheet) (1+ number))
               (setf current-y (* number line-height))
               (let ((string (shown-line-string line)))
                 (and select-slide
                      (fix-select select-slide line string #'draw-rect))
                 (draw-text* sheet string 0 current-y :align-x :left :align-y :top)
                 (and pre-edit-slide
                      (fix-select pre-edit-slide line string #'draw-preedit-text))
                 (draw-cursor line))))
      (map-over-lines-in-region #'draw-line sheet region))))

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
    (let ((text-cursor (edit-cursor sheet)))
      (when (cursor-state text-cursor)
        (incf buffer-w (cursor-width text-cursor))))
    (let* ((text-style (medium-text-style sheet))
           (ts-w (text-style-width text-style sheet))
           (ts-h (text-style-height text-style sheet))
           (min-w (* ts-w (or (text-editor-ncolumns sheet) (usual-text-size sheet))))
           (min-h (* ts-h (or (text-editor-nlines sheet)
                              (nth-value 1 (usual-text-size sheet)))))
           (result-w (max min-w buffer-w))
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
                     :ncolumns 20
                     ;; :end-of-line-action :wrap*
   ))

(defmethod usual-text-size ((gadget text-editor-pane))
  (values 20 6))

(defmethod make-pane-1 :around
    (realizer frame (class (eql :text-editor)) &rest initargs)
  (declare (ignore frame initargs))
  (let ((pane (call-next-method)))
    (if (typep pane 'text-editor-pane)
        (wrap-text-gadget-pane realizer pane)
        pane)))
