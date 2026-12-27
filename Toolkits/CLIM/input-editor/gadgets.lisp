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
             :documentation "The scroller pane that was made with the gadget, or NIL."))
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
  (when (sheet-grafted-p gadget)
    (fix-cursors gadget)))

(defmethod note-sheet-grafted :after ((gadget text-editing-gadget))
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
  (internal-buffer-string (editor-buffer sheet)))

(defmethod gadget-current-selection ((gadget text-editing-gadget))
  (let ((slide (find-slide gadget :select)))
    (when (mark-attached-p slide)
      (let ((string (slide-string slide)))
        (unless (emptyp string)
          string)))))

(defmethod (setf gadget-value) (new-value (sheet text-editing-gadget) &rest args)
  (declare (ignore args))
  (let ((selection (find-slide sheet :select)))
    (when (mark-attached-p selection)
      (detach-mark selection)))
  (smooth-clean-buffer (editor-buffer sheet) (edit-cursor sheet))
  (insert-gadget-text sheet new-value)
  (change-space-requirements sheet)
  (dispatch-repaint sheet (sheet-region sheet)))

(defmethod handle-event :around ((sheet text-editing-gadget) event)
  (with-activation-gestures ((activation-gestures sheet) :override t)
    (if (and (sheet-grafted-p sheet) (activation-gesture-p event))
        (activate-callback sheet (gadget-client sheet) (gadget-id sheet))
        (call-next-method))))

(defun update-gadget (sheet)
  (change-space-requirements sheet)
  (dispatch-repaint sheet (sheet-region sheet))
  (let ((edit (edit-cursor sheet)))
    (scroll-extent* sheet edit)))

(defmethod note-input-editor-command-executed ((sheet text-editing-gadget) type)
  (case type
    ((:edit :kill :yank :push)
     (value-changed-callback sheet
                             (gadget-client sheet)
                             (gadget-id sheet)
                             (gadget-value sheet)))))

(defmethod handle-event ((sheet text-editing-gadget) (event key-press-event))
  (if (handle-input-editor-event sheet event)
      (update-gadget sheet)
      (call-next-method)))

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

(defmethod handle-repaint ((sheet text-editing-gadget) region)
  (declare (ignore region))
  (let* ((edit-cursor (edit-cursor sheet))
         (text-style (medium-text-style sheet))
         (line-height (text-style-height text-style sheet))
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
    (labels ((fix-cursor (line text)
               ;; Update the cursor.
               (when (and (cursor-active edit-cursor)
                          (eq line (cluffer:line edit-cursor)))
                 (let ((pos (cluffer:cursor-position edit-cursor)))
                   (setf (cursor-position edit-cursor)
                         (values (nth-value 2 (text-size sheet text :end pos))
                                 current-y))
                   pos)
                 (draw-design sheet edit-cursor)
                 (setf edit-cursor nil)))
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
                   (let* ((cur-i0 (+ i0 cursor-start))
                          (cur-i1 (+ i0 cursor-end))
                          (cx1 (text-size sheet string :start 0 :end cur-i0))
                          (cx2 (text-size sheet string :start 0 :end cur-i1)))
                     (unless (and (= cur-i1 i1) (= cur-i0 i0))
                       (draw-line* sheet cx1 underline-y cx2 underline-y
                                   :line-thickness 2))))))
             (draw-line (line)
               (let ((string (shown-line-string line)))
                 (and select-slide
                      (fix-select select-slide line string #'draw-rect))
                 (draw-text* sheet string 0 current-y :align-x :left :align-y :top)
                 (and pre-edit-slide
                      (fix-select pre-edit-slide line string #'draw-preedit-text))
                 (and edit-cursor (fix-cursor line string)))
               (incf current-y line-height)))
      (map-over-lines #'draw-line (editor-buffer sheet)))))

(defgeneric usual-text-size (gadget)
  (:documentation "The columns and lines of GADGET if it was given NIL for them.")
  (:method ((gadget text-editing-gadget))
    (values 20 1)))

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
