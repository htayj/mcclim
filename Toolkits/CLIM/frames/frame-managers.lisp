;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2021 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Frame managers.
;;;

(in-package "CLIM-INTERNALS")

(defmethod frame-managers ((port basic-port))
  (port-properties port :frame-managers))

(defmethod (setf frame-managers) (new-value (port basic-port))
  (setf (port-properties port :frame-managers) new-value))

(defun port-frame-managers (port)
  (copy-list (frame-managers port)))

(defun (setf port-frame-managers) (managers port)
  (dolist (manager managers)
    (unless (eq port (port manager))
      (error "The frame manager ~S is not on the port ~S." manager port)))
  (dolist (manager (set-difference (frame-managers port) managers))
    (when (frame-manager-frames manager)
      (error "The frame manager ~S still has frames." manager)))
  (setf (frame-managers port) (copy-list managers))
  managers)

(defgeneric make-frame-manager (port &key palette &allow-other-keys)
  (:method :around ((port basic-port) &key)
    (let ((fm (call-next-method)))
      (appendf (frame-managers port) (list fm))
      fm))
  (:method ((port basic-port) &key palette)
    (make-instance-for-setup 'standard-frame-manager :port port :palette palette)))

(defun frame-manager-fits-p (manager port palette)
  "Whether MANAGER is on PORT, or on any port that was not destroyed or lost if PORT is NIL, and
has PALETTE, unless that is NIL."
  (let ((its-port (port manager)))
    (and (if port
             (eql port its-port)
             (or (null its-port) (port-takes-sheets-p its-port)))
         (or (null palette)
             (eq palette (frame-manager-palette manager))))))

(defun find-frame-manager (&rest options &key port palette &allow-other-keys)
  (declare (special *frame-manager*))
  (cond ((and (boundp '*frame-manager*)
              (frame-manager-fits-p *frame-manager* port palette))
         *frame-manager*)
        ((and *default-frame-manager*
              (frame-manager-p *default-frame-manager*)
              (frame-manager-fits-p *default-frame-manager* port palette))
         *default-frame-manager*)
        (t
         (with-keywords-removed (options (:port :palette))
           (let ((port (or port (apply #'find-port options))))
             (or (find-if (lambda (manager)
                            (frame-manager-fits-p manager port palette))
                          (frame-managers port))
                 (apply #'make-frame-manager port :palette palette options)))))))

(defmacro with-frame-manager ((frame-manager) &body body)
  `(let ((*frame-manager* ,frame-manager))
     (declare (special *frame-manager*))
     (locally ,@body)))

(defmacro with-look-and-feel-realization
    ((&optional (frame-manager '(frame-manager *application-frame*))
                (frame '*application-frame*))
     &body body)
  `(let ((*pane-realizer* ,frame-manager)
         (*application-frame* ,frame))
     (locally ,@body)))

(defun map-over-frames (function &key port frame-manager)
  (cond (frame-manager
         (map nil function (frame-manager-frames frame-manager)))
        (port
         (loop for manager in (frame-managers port)
               do (map-over-frames function :frame-manager manager)))
        (t (loop for p in *all-ports*
                 do (map-over-frames function :port p)))))


;;; HEADLESS-FRAME-MANAGER class

(defmethod note-frame-enabled (fm frame)
  (declare (ignore fm frame)))

(defmethod note-frame-disabled (fm frame)
  (declare (ignore fm frame)))

(defmethod note-frame-iconified (fm frame)
  (declare (ignore fm frame)))

(defmethod note-frame-deiconified (fm frame)
  (declare (ignore fm frame)))

(defmethod note-command-enabled (fm frame new-value)
  (declare (ignore fm frame new-value)))

(defmethod note-command-disabled (fm frame new-value)
  (declare (ignore fm frame new-value)))

(defmethod note-frame-pretty-name-changed (fm frame new-value)
  (declare (ignore fm frame new-value)))

(defmethod note-frame-icon-changed (fm frame new-value)
  (declare (ignore fm frame new-value)))

(defmethod note-frame-command-table-changed (fm frame new-value)
  (declare (ignore fm frame new-value)))

(defgeneric note-frame-layout-changed (frame-manager frame)
  (:method (frame-manager frame)
    (declare (ignore frame-manager frame))
    nil))

(defclass headless-frame-manager (frame-manager)
  ((frames
    :initform nil
    :reader frame-manager-frames)))

(defmethod adopt-frame :after
    ((fm headless-frame-manager) (frame application-frame))
  (sb-ext:atomic-push frame (slot-value fm 'frames)))

(defmethod disown-frame :before
    ((fm headless-frame-manager) (frame application-frame))
  (sb-ext:atomic-update (slot-value fm 'frames)
                        (lambda (frames) (remove frame frames))))

(defmethod adopt-frame
    ((fm headless-frame-manager) (frame application-frame))
  (declare (ignore fm frame)))

(defmethod disown-frame
    ((fm headless-frame-manager) (frame application-frame))
  (declare (ignore fm frame)))

(defmethod find-pane-for-frame
    ((fm headless-frame-manager) (frame application-frame))
  (declare (ignore fm frame)))

(defmethod make-pane-1
    ((fm headless-frame-manager) (frame application-frame) type &rest args)
  (declare (ignore fm frame type args)))

(defmethod generate-panes
    ((fm headless-frame-manager) (frame application-frame))
  (declare (ignore fm frame)))

;;; STANDARD-FRAME-MANAGER class

(defclass standard-frame-manager (headless-frame-manager)
  ((port
    :initarg :port
    :reader port)
   (dialog-view
    :initarg :dialog-view
    :initform +gadget-dialog-view+
    :accessor frame-manager-dialog-view)
   (palette
    :initarg :palette
    :initform nil
    :documentation "A palette, or NIL for the default palette of the port.")))

(defgeneric frame-manager-default-exit-boxes (frame-manager)
  (:method ((fm standard-frame-manager))
    '((:exit "Submit this form") (:abort "Abort this form"))))

(defgeneric frame-manager-exit-box-labels (frame-manager frame view)
  (:method ((fm standard-frame-manager) frame view)
    (declare (ignore frame view))
    '((:exit "OK") (:abort "Cancel"))))

(defgeneric frame-manager-display-help (frame-manager frame stream continuation)
  (:method (fm frame stream continuation)
    (declare (ignore fm frame))
    (funcall continuation stream)))

(defgeneric frame-manager-pointer-documentation-stream (frame-manager frame stream)
  (:method ((fm standard-frame-manager) frame stream)
    (declare (ignore frame))
    stream))

(defgeneric frame-manager-display-pointer-documentation
    (frame-manager frame presentation input-context window-context x y stream)
  (:method ((fm standard-frame-manager) frame presentation input-context
            window-context x y stream)
    (declare (ignore presentation))
    (when stream
      (let ((*pointer-documentation-output* stream))
        (update-pointer-documentation frame input-context window-context x y)))
    nil))

(defgeneric frame-manager-display-pointer-documentation-string
    (frame-manager frame stream string)
  (:method ((fm standard-frame-manager) frame stream string)
    (declare (ignore frame))
    (when stream
      (when (typep stream 'pointer-documentation-pane)
        (setf (pointer-documentation-state stream) string))
      (with-output-buffered (stream)
        (window-clear stream)
        (when string
          (write-string string stream)))
      (dispatch-repaint stream +everywhere+))
    nil))

(defmethod adopt-frame :around
    ((fm standard-frame-manager) (frame standard-application-frame))
  (check-port-takes-sheets (port fm))
  (let ((previous (frame-manager frame))
        (adopted nil))
    (unwind-protect
         (multiple-value-prog1 (call-next-method)
           ;; The port may have ended meanwhile and not have seen FRAME.
           (check-port-takes-sheets (port fm))
           (setf adopted t))
      (when (and (not adopted) (null previous) (eq fm (frame-manager frame)))
        (disown-frame fm frame)))))

(defmethod adopt-frame
    ((fm standard-frame-manager) (frame standard-application-frame))
  (when (frame-manager frame)
    (error "The frame ~S already has a frame manager." frame))
  (call-next-method)
  (setf (%frame-manager frame) fm)
  (with-look-and-feel-realization (fm frame)
    (setf (slot-value frame 'top-level-sheet)
          (find-pane-for-frame fm frame))
    (generate-panes fm frame)
    (setf (slot-value frame 'state) :disabled)
    frame))

(defmethod disown-frame
    ((fm standard-frame-manager) (frame standard-application-frame))
  (call-next-method)
  ;; The sheet leaves its graft before the frame is disowned when the port ends.
  (when-let* ((tpl-sheet (frame-top-level-sheet frame))
              (graft (sheet-parent tpl-sheet)))
    (sheet-disown-child graft tpl-sheet))
  (setf (frame-panes frame) nil)
  (setf (frame-panes-for-layout frame) nil)
  (setf (%frame-manager frame) nil)
  (setf (slot-value frame 'state) :disowned
        (frame-adopted-early-p frame) nil)
  (when (frame-top-level-sheet frame)
    (wake-ended-frame frame))
  frame)

(defmethod make-pane-1
    ((fm standard-frame-manager) (frame standard-application-frame) (type class) &rest args)
  (apply #'make-instance type :frame frame :manager fm args))

(defmethod make-pane-1
    ((fm standard-frame-manager) (frame standard-application-frame) type &rest args)
  (apply #'make-pane-1 fm frame (find-concrete-pane-class fm type) args))

(defgeneric frame-event-queue (frame)
  (:documentation "Returns the event queue for a new sheet of FRAME, or NIL when it makes its own,
and the top level sheet of FRAME if that is the owner of the queue.")
  (:method (frame)
    (let ((top-frame (or (frame-calling-frame frame) frame)))
      (when-let ((top-sheet (frame-top-level-sheet top-frame)))
        (values (sheet-event-queue top-sheet)
                (and (eq top-frame frame) top-sheet))))))

(defmethod make-pane-1 :around
    ((fm standard-frame-manager) (frame standard-application-frame)
     (type class) &rest args)
  (let ((*input-buffer* (frame-input-buffer frame)))
    (multiple-value-bind (queue top-sheet) (frame-event-queue frame)
      (when (null queue)
        (return-from make-pane-1 (call-next-method)))
      ;; KLUDGE :%EVENT-QUEUE and :%EVENT-QUEUE-OWNER-P are unspecified initargs
      ;; to STANDARD-SHEET-INPUT-MIXIN, a proper fix requires making non-window
      ;; BASIC-PANE instances to be instances of DELEGATE-SHEET-INPUT-MIXIN.  --
      ;; jd 2026-08-14
      (apply #'call-next-method fm frame type
             :%event-queue queue
             ;; The top-level sheet of a frame that is adopted again takes
             ;; over the queue, which an event loop may be reading.
             :%event-queue-owner-p (and top-sheet
                                        (not (sheet-grafted-p top-sheet))
                                        (subtypep type 'top-level-sheet-mixin))
             args))))

(defmethod find-pane-for-frame
    ((fm standard-frame-manager) (frame standard-application-frame))
  ;; TOP-LEVEL-SHEET-PANE is enabled from ENABLE-FRAME.
  (make-pane-1 fm frame 'top-level-sheet-pane
               :name (frame-name frame)
               :pretty-name (frame-pretty-name frame)
               :icon (frame-icon frame)
               :enabled-p nil))

(defun disown-frame-panes (fm frame)
  (declare (ignore fm))
  (when-let ((panes (frame-panes frame)))
    (labels ((disown-direct-child (ancestor sheet)
               (when-let ((parent (sheet-parent sheet)))
                 (if (eq ancestor parent)
                     (sheet-disown-child ancestor sheet)
                     (disown-direct-child ancestor parent)))))
      (disown-direct-child (frame-top-level-sheet frame) panes)))
  (loop for (nil . pane) in (frame-panes-for-layout frame)
        for parent = (sheet-parent pane)
        when parent
          do (sheet-disown-child parent pane)))

(defun adopt-frame-panes (fm frame layout)
  (declare (ignore layout))
  (flet ((maybe-add-auxiliary-panes (frame)
           (let ((root (frame-panes frame))
                 (menu (slot-value frame 'menu-bar))
                 (pdoc (slot-value frame 'pdoc-bar)))
             (when menu
               (setf (frame-menu-bar-pane frame)
                     (cond ((eq menu t)
                            (make-menu-bar (frame-command-table frame)
                                           frame 'hmenu-pane))
                           ((consp menu)
                            (let ((ct (make-command-table nil :menu menu)))
                              (setf (slot-value frame 'menu-bar) ct)
                              (make-menu-bar ct frame 'hmenu-pane)))
                           (menu
                            (make-menu-bar menu frame 'hmenu-pane))))
               (setf menu (frame-menu-bar-pane frame)))
             (when pdoc
               (multiple-value-bind (pane stream)
                   (make-clim-pointer-documentation-pane)
                 (setf pdoc pane
                       (frame-pointer-documentation-output frame) stream)))
             (if (or menu pdoc)
                 (make-pane-1 fm frame 'vrack-pane
                                :contents (remove nil (list menu
                                                             (list +fill+ root)
                                                             pdoc)))
                 root))))
    (let ((tpl-sheet (frame-top-level-sheet frame))
          (new-root (maybe-add-auxiliary-panes frame)))
      (setf (frame-panes frame) new-root)
      (sheet-adopt-child tpl-sheet new-root)
      (setf (pane-space-requirement tpl-sheet) nil)
      (unless (sheet-parent tpl-sheet)
        (sheet-adopt-child (find-graft :port (port fm)) tpl-sheet)
        (multiple-value-bind (w h x y) (frame-geometry* frame)
          (when (and x y)
            (move-sheet tpl-sheet x y))
          (%layout-sheet tpl-sheet w h))))))

(defvar *before-panes-are-shown* '()
  "Functions that GENERATE-PANES calls when it has built the layout, before that is grafted.")

(defun map-over-named-panes (function frame)
  "Call FUNCTION on every pane inside the named panes of FRAME, whatever its layout."
  (loop for (nil . pane) in (frame-panes-for-layout frame)
        do (map-over-sheets (lambda (sheet)
                              (when (typep sheet 'basic-pane)
                                (funcall function sheet)))
                            pane)))

(defun frame-drawing-panes (frame)
  "The panes that can take their colors and text style from FRAME: those of its layouts, whether
present or not, and those of the menus and dialogs that are open for it."
  (let ((panes '()))
    (labels ((collect (sheet)
               (when (typep sheet 'basic-pane)
                 (pushnew sheet panes :test #'eq)
                 (dolist (popup (pane-popup-panes sheet))
                   (map-over-sheets #'collect popup)))))
      (map-over-named-panes #'collect frame)
      (when-let ((manager (frame-manager frame)))
        (map-over-frames
         (lambda (other)
           (when (frame-called-from-p other frame)
             (map-over-named-panes #'collect other))
           (when-let ((sheet (frame-top-level-sheet other)))
             (map-over-sheets
              (lambda (sheet)
                (when (and (typep sheet 'basic-pane)
                           (frame-called-from-p (pane-frame sheet) frame))
                  (collect sheet)))
              sheet)))
         :frame-manager manager)))
    (nreverse panes)))

(defun frame-called-from-p (frame caller)
  (loop for waiting = frame then (frame-calling-frame waiting)
        while (typep waiting 'standard-application-frame)
          thereis (eq waiting caller)))

(defmethod generate-panes
    ((fm standard-frame-manager) (frame standard-application-frame))
  (map-over-named-panes (lambda (pane)
                          (setf (pane-awaits-layout-p pane) t))
                        frame)
  (disown-frame-panes fm frame)
  (map-over-named-panes #'note-pane-in-new-layout frame)
  (with-look-and-feel-realization (fm frame)
    (unless (frame-panes-for-layout frame)
      (setf (frame-panes-for-layout frame)
            (mapcar #'make-named-pane (frame-pane-definitions frame))))
    (funcall (frame-layout-constructor frame) fm frame)
    (mapc #'funcall (shiftf *before-panes-are-shown* '()))
    (adopt-frame-panes fm frame (frame-current-layout frame)))
  (map-over-named-panes (lambda (pane)
                          (setf (pane-awaits-layout-p pane) (not (sheet-grafted-p pane))))
                        frame)
  ;; Update frame-current-panes and the special pane slots.
  (update-frame-pane-lists frame))

(defun pane-settings-keeper (frame)
  "Return a function that gives the named panes of FRAME the sizes and the need for a redisplay
that they have now. A new layout resets them."
  (let ((functions '()))
    (map-over-named-panes
     (lambda (pane)
       (when (typep pane 'space-requirement-options-mixin)
         (let ((sizes (mapcar (curry #'slot-value pane) *size-option-slots*)))
           (push (lambda ()
                   (loop for slot in *size-option-slots*
                         for size in sizes
                         do (setf (slot-value pane slot) size)))
                 functions)))
       (when (typep pane 'clim-stream-pane)
         (let ((needs-redisplay (pane-needs-redisplay pane)))
           (push (lambda ()
                   (setf (pane-needs-redisplay pane) needs-redisplay))
                 functions))))
     frame)
    (lambda () (mapc #'funcall functions))))

(defun call-with-way-back (frame layout function undo)
  "Call FUNCTION, which puts other panes into the window of FRAME. If it does not return, call
UNDO and show LAYOUT with the panes that the frame has then, in a window of the old size."
  (let ((fm (frame-manager frame))
        (keeper (pane-settings-keeper frame))
        (donep nil))
    (multiple-value-bind (width height) (bounding-rectangle-size (frame-top-level-sheet frame))
      (unwind-protect
           (multiple-value-prog1 (funcall function)
             (setf donep t))
        (unless donep
          (disown-frame-panes fm frame)
          (setf (slot-value frame 'current-layout) layout)
          (funcall undo)
          (let ((*before-panes-are-shown* (list keeper)))
            (generate-panes fm frame))
          (layout-frame frame width height))))))

(defmethod note-frame-enabled
    ((fm standard-frame-manager) (frame standard-application-frame))
  (declare (ignore fm))
  (setf (sheet-enabled-p (frame-top-level-sheet frame)) t))

(defmethod note-frame-disabled
    ((fm standard-frame-manager) (frame standard-application-frame))
  (declare (ignore fm))
  (let ((top-level-sheet (frame-top-level-sheet frame)))
    (setf (sheet-enabled-p top-level-sheet) nil)))

(defmethod note-frame-iconified
    ((fm standard-frame-manager) (frame standard-application-frame))
  (declare (ignore fm))
  (shrink-sheet (frame-top-level-sheet frame)))

(defmethod note-frame-deiconified
    ((fm standard-frame-manager) (frame standard-application-frame))
  (declare (ignore fm))
  (setf (sheet-enabled-p (frame-top-level-sheet frame)) t))

(defmethod note-command-enabled
    ((fm standard-frame-manager) (frame standard-application-frame) command-name)
  (declare (ignore fm))
  (menu-bar-refresh-command frame command-name t))

(defmethod note-command-disabled
    ((fm standard-frame-manager) (frame standard-application-frame) command-name)
  (declare (ignore fm))
  (menu-bar-refresh-command frame command-name nil))

(defmethod note-frame-pretty-name-changed
    ((fm standard-frame-manager) (frame standard-application-frame) new-value)
  (declare (ignore fm))
  ;; If there is a top-level sheet, set its pretty name. The port can reflect
  ;; this change in the window title.
  (when-let ((top-level-sheet (frame-top-level-sheet frame)))
    (setf (sheet-pretty-name top-level-sheet) new-value)))

(defmethod note-client-settings-changed
    ((fm standard-frame-manager) (frame standard-application-frame) client-settings)
  (declare (ignore fm))
  (destructuring-bind (&key title width height &allow-other-keys) client-settings
    (when title
      (setf (frame-pretty-name frame) title))
    (when-let ((sheet (and (or width height) (frame-top-level-sheet frame))))
      (multiple-value-bind (old-width old-height) (bounding-rectangle-size (sheet-region sheet))
        (multiple-value-bind (min-width min-height max-width max-height)
            (window-size-limits sheet old-width old-height)
          (layout-frame frame
                        (clamp (or width old-width) min-width max-width)
                        (clamp (or height old-height) min-height max-height)))))))

(defmethod note-frame-icon-changed
    ((fm standard-frame-manager) (frame standard-application-frame) new-value)
  (declare (ignore fm))
  ;; If there is a top-level sheet, set its icon. The port can reflect
  ;; this change by telling the window manager which might display the
  ;; new icon somewhere.
  (when-let ((top-level-sheet (frame-top-level-sheet frame)))
    (setf (sheet-icon top-level-sheet) new-value)))

(defmethod note-frame-command-table-changed
    ((fm standard-frame-manager) (frame standard-application-frame) new-command-table)
  ;; Update the menu-bar even if its command-table doesn't change to ensure
  ;; that disabled commands are not active (and vice versa). -- jd 2020-12-12
  (when-let* ((menu-bar (frame-menu-bar-pane frame))
              (bar-command-table (slot-value frame 'menu-bar)))
    (if (eq bar-command-table t)
        (update-menu-bar (frame-menu-bar-pane frame) frame new-command-table)
        (update-menu-bar (frame-menu-bar-pane frame) frame bar-command-table))))

;;; Menu frame methods

(defmethod adopt-frame
    ((fm standard-frame-manager) (frame menu-frame))
  (call-next-method)
  (setf (%frame-manager frame) fm)
  (let* ((t-l-s (make-pane-1 fm *application-frame*
                             'menu-unmanaged-top-level-sheet-pane
                             :name 'top-level-sheet
                             ;; enabling should be left to enable-frame
                             :enabled-p nil))
         (panes (frame-panes frame))
         (port (port fm))
         (graft (find-graft :port port)))
    (setf (slot-value frame 'top-level-sheet) t-l-s)
    (sheet-adopt-child t-l-s panes)
    (sheet-adopt-child graft t-l-s)
    (let ((pre-space (compose-space t-l-s))
          (frame-min-width (slot-value frame 'min-width)))
      (multiple-value-bind (width min-width max-width height min-height max-height)
          (space-requirement-components pre-space)
        (flet ((foomax (x y) (max (or x 1) (or y 1))))
          (let* ((space (make-space-requirement
                         :min-width  (foomax frame-min-width min-width)
                         :width      (foomax frame-min-width width)
                         :max-width  (foomax frame-min-width max-width)
                         :min-height min-height
                         :height     height
                         :max-height max-height))
                 (ws (space-requirement-width space))
                 (hs (space-requirement-height space)))
            (with-slots (left top) frame
              (unless top
                (multiple-value-setq (left top)
                  (sheet-pointer-position graft (port-pointer port))))
              (move-and-resize-sheet t-l-s left top (ceiling ws) (ceiling hs)))))))))

(defmethod disown-frame
    ((fm standard-frame-manager) (frame menu-frame))
  (call-next-method)
  (let ((tps (frame-top-level-sheet frame)))
    (sheet-disown-child tps (frame-panes frame))
    (when-let ((graft (sheet-parent tps)))
      (sheet-disown-child graft tps)))
  (setf (%frame-manager frame) nil))
