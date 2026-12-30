;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998,1999,2000 by Michael McDonald (mikemac@mikemac.com)
;;;  (c) copyright 2000 by Iban Hatchondo (hatchond@emi.u-bordeaux.fr)
;;;  (c) copyright 2000 by Julien Boninfante (boninfan@emi.u-bordeaux.fr)
;;;  (c) copyright 2000, 2014 by Robert Strandh (robert.strandh@gmail.com)
;;;  (c) copyright 2004 by Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;  (c) copyright 2019, 2020 Jan Moringen <jmoringe@techfak.uni-bielefeld.de>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Application frame classes and implementations of related protocol.
;;;

(in-package #:clim-internals)

;; *application-frame* is in decls.lisp

(declaim (type (or null pattern) *default-icon-large* *default-icon-small*))
(defvar *default-icon-large* nil)
(defvar *default-icon-small* nil)
(defvar *default-frame-manager* nil)

(defclass frame-geometry-mixin ()
  ((geometry-left :initarg :left :initform nil)
   (geometry-right :initarg :right :initform nil)
   (geometry-top :initarg :top :initform nil)
   (geometry-bottom :initarg :bottom :initform nil)
   (geometry-width :initarg :width :initform nil)
   (geometry-height :initarg :height :initform nil)
   (user-specified-position :initarg :user-specified-position-p :initform :unspecified)
   (user-specified-size :initarg :user-specified-size-p :initform :unspecified)))

(defmethod frame-user-specified-position-p ((frame frame-geometry-mixin))
  (with-slots (user-specified-position geometry-left geometry-top) frame
    (if (and geometry-left geometry-top (eq user-specified-position :unspecified))
        t
        user-specified-position)))

(defmethod frame-user-specified-size-p ((frame frame-geometry-mixin))
  (with-slots (user-specified-size) frame
    (if (and (eq user-specified-size :unspecified) (frame-size-given-p frame))
        t
        user-specified-size)))

(defun frame-geometry* (frame)
  "(values width height &optional top left). The width and the height are whole numbers."
  (check-type frame frame-geometry-mixin)
  (let ((pane (frame-top-level-sheet frame)))
    (with-slots (geometry-left geometry-top geometry-right
                 geometry-bottom geometry-width geometry-height)
        frame
      ;; Find width and height from looking at the respective options first,
      ;; then at left/right and top/bottom and finally at what compose-space
      ;; says.
      (let* ((width (or geometry-width
                        (and geometry-left geometry-right
                             (- geometry-right geometry-left))
                        (space-requirement-width (compose-space pane))))
             (height (or geometry-height
                         (and geometry-top geometry-bottom
                              (- geometry-bottom geometry-top))
                         (space-requirement-height (compose-space pane))))
             ;; See if a position is wanted and return left, top.
             (left (or geometry-left
                       (and geometry-right (- geometry-right geometry-width))))
             (top (or geometry-top
                      (and geometry-bottom (- geometry-bottom geometry-height)))))
        (values (ceiling width) (ceiling height) left top)))))

(defun layout-size-limits (pane width height)
  "The smallest width and height and the largest ones that the layout of the top-level sheet PANE
allows."
  (let ((space (compose-space pane :width width :height height)))
    (values (space-requirement-min-width space) (space-requirement-min-height space)
            (space-requirement-max-width space) (space-requirement-max-height space))))

(defun limits-with-size (width height min-width min-height max-width max-height)
  (let ((largest 65535))
    (values (min width min-width)
            (min height min-height)
            (min largest (max width max-width))
            (min largest (max height max-height)))))

(defun window-size-limits (pane width height)
  "The smallest width and height and the largest ones that the user can give to the window of
the top-level sheet PANE. They include WIDTH and HEIGHT, the size that the program asks for,
because a window manager may refuse any other size."
  (multiple-value-call #'limits-with-size width height (layout-size-limits pane width height)))

(defun window-size-limits-to-tell (sheet width height
                                   &optional (asked-width width) (asked-height height))
  "The limits for the window manager when SHEET gets WIDTH and HEIGHT. A window manager can read
them before it hears of the new size and force the window into them. So they include the size that
the window still has, until the new one is reported. The window manager may report other sizes before
or instead of it, and those count only as long as the window has them. ASKED-WIDTH and ASKED-HEIGHT
were asked for before, and the window may get them on the way."
  (flet ((same-p (x y) (< (abs (- x y)) 1)))
    (destructuring-bind (&optional (old-width width) (old-height height)) (reported-size sheet)
      (multiple-value-bind (min-width min-height max-width max-height)
          (layout-size-limits sheet width height)
        (cond ((not (and (same-p width old-width) (same-p height old-height)))
               (setf (wider-limits-p sheet) t))
              ((and (< (1- min-width) width (1+ max-width))
                    (< (1- min-height) height (1+ max-height)))
               (setf (wider-limits-p sheet) nil)))
        (values-list
         (setf (told-limits sheet)
               (multiple-value-list
                (multiple-value-call #'limits-with-size old-width old-height
                  (multiple-value-call #'limits-with-size asked-width asked-height
                    (limits-with-size width height
                                      min-width min-height max-width max-height))))))))))

(defclass standard-application-frame (application-frame
                                      properties-mixin
                                      frame-geometry-mixin
                                      presentation-history-mixin)
  ((name
    :initarg :name
    :accessor frame-name)
   (pretty-name
    :initarg :pretty-name
    :accessor frame-pretty-name)
   (icon
    :accessor frame-icon
    :documentation "If non-NIL, an array pattern or a sequence of array patterns
                    that should be used by the host's window manager to
                    represent the frame, for example when it is iconified.")
   (menu-bar
    :initarg :menu-bar
    :initform nil
    :accessor frame-menu-bar)
   (pdoc-bar
    :initarg :pointer-documentation
    :initform t)
   (command-table
    :initarg :command-table
    :initform nil
    :accessor frame-command-table)
   (table-under-dialog
    :initform nil
    :accessor frame-table-under-dialog)
   ;; Panes and layout constructors are stored in the frame instance to ensure
   ;; that after redefining the frame class the existing frames are not changed.
   ;; Previously setting panes and layout was implemented directly in the method
   ;; generate-panes defined by the define-application-frame. -- jd 2021-06-01
   (pane-definitions
    :initarg :pane-definitions
    :initform '()
    :accessor frame-pane-definitions
    :documentation "What the panes in panes-for-layout are made from.")
   (layout-constructor
    :initarg :layout-constructor
    :accessor frame-layout-constructor
    :documentation "A function responsible for constructing the layout.")
   (panes-for-layout
    :initform nil
    :accessor frame-panes-for-layout
    :documentation "alist of names and panes (as returned by make-pane).")
   (panes
    :initarg :panes
    :initform nil
    :accessor frame-panes
    :documentation "The tree of panes in the current layout.")
   (current-panes
    :initform nil
    :accessor frame-current-panes
    :documentation "The sorted list of named panes in the current layout.")
   (layouts
    :initform nil
    :initarg :layouts
    :reader frame-layouts)
   (current-layout
    :initform nil
    :initarg :current-layout
    :accessor frame-current-layout)
   (resize-frame
    :initarg :resize-frame
    :initform nil
    :accessor frame-resize-frame)
   (output-pane
    :initform nil
    :accessor frame-standard-output)
   (error-pane
    :initform nil
    :writer (setf frame-error-output))
   (input-pane
    :initform nil
    :accessor frame-standard-input)
   (documentation-pane
    :initform nil
    :accessor frame-pointer-documentation-output)
   (top-level-sheet
    :initform nil
    :reader frame-top-level-sheet)
   (menu-bar-pane
    :initform nil
    :accessor frame-menu-bar-pane)
   (state
    :initarg :state
    :initform :disowned
    :reader frame-state)
   (manager
    :initform nil
    :reader frame-manager
    :accessor %frame-manager)
   (top-level-lambda
    :initarg :top-level-lambda
    :reader frame-top-level-lambda)
   (highlited-presentation
    :initform nil
    :initarg :highlited-presentation
    :accessor frame-highlited-presentation)
   (maker
    :initform nil
    :accessor frame-maker
    :documentation "While the frame is initialized, a function that gives it its panes.")
   (adopted-early-p
    :initform nil
    :accessor frame-adopted-early-p
    :documentation "Whether its initialization asked for the panes of a frame that nobody adopts.")
   (process
    :writer (setf frame-process)
    :initform nil)
   (queue-reader
    :accessor frame-queue-reader
    :initform nil)
   (runner
    :accessor frame-runner
    :initform nil
    :documentation "The process in RUN-FRAME-TOP-LEVEL, also while it closes the frame.")
   (ending-p
    :accessor frame-ending-p
    :initform nil
    :documentation "True when the top level must return, whatever it does now. It
disowns the frame if the value is :DESTROY.")
   (palette
    :initarg :palette
    :initform nil
    :documentation "A palette, or NIL for the palette of the frame manager.")
   ;; The panes ask the internal readers, so that a program can have an accessor with the
   ;; name of an exported one for a purpose of its own.
   (drawing-foreground
    :initarg :foreground
    :initform nil
    :reader frame-foreground
    :reader %frame-foreground
    :documentation "The foreground of the panes that have no color of their own, or NIL.")
   (drawing-background
    :initarg :background
    :initform nil
    :reader frame-background
    :reader %frame-background
    :documentation "The background of the panes that have no color of their own, or NIL.")
   (drawing-text-style
    :initarg :text-style
    :initform nil
    :reader frame-text-style
    :reader %frame-text-style
    :documentation "The text style of the panes that have none of their own, or NIL.")
   (client-settings
    :accessor client-settings
    :initform nil)
   (input-buffer
    :initarg :frame-input-buffer
    :initform (make-instance 'concurrent-queue :port nil)
    :accessor frame-input-buffer
    :documentation "The input buffer queue that, by default, will be shared by
                    all input streams in the frame.")
   ;; This slot is true during the execution of the FRAME-READ-COMMAND. It is
   ;; used by the EXECUTE-FRAME-COMMAND to decide, whether the synchronous[1]
   ;; command execution should be performed immedietely or enqueued in the event
   ;; queue. This is to ensure advancement of the top level loop and redisplay
   ;; of panes after the command execution.
   ;;
   ;; The frame-command-queue is used to schedule a command for the next
   ;; iteration of the frame top level when the input context inside the call to
   ;; FRAME-READ-COMMAND is different than the command (that may happen i.e when
   ;; the frame has a temporarily amended command table or is waiting for an
   ;; argument of the command that is currently parsed).
   ;;
   ;; [1] A synchronous execution is a call of the EXECUTE-FRAME-COMMAND in the
   ;; frame's process.
   ;;
   ;; -- jd 2020-12-10
   (reading-command-p
    :initform nil
    :accessor frame-reading-command-p)
   (command-queue
    :initform (make-instance 'concurrent-queue :port nil)
    :reader frame-command-queue)
   (command-timers
    :initform '()
    :accessor frame-command-timers
    :documentation "The timers that execute a command of this frame and are not stopped.")
   (documentation-state
    :accessor frame-documentation-state
    :initform nil
    :documentation "Used to keep of track of what needs to be rendered in the
                    pointer documentation frame.")
   (calling-frame
    :reader frame-calling-frame
    :initarg :calling-frame
    :initform nil
    :documentation "The frame that is the parent of this frame, if any.")
   (disabled-commands
    :accessor disabled-commands
    :accessor frame-disabled-commands
    :initarg :disabled-commands
    :initform nil
    :documentation "A list of command names that have been disabled in this frame.")))

;;; A frame is adopted when it has been initialized, because its panes can depend on what the
;;; methods of the program set. A method that asks for the panes gets them at once.
(defvar *next-frame-maker* nil
  "NIL, or a function of the frame that MAKE-APPLICATION-FRAME is about to make.")

(defun take-next-frame-maker (frame)
  (when-let ((maker (shiftf *next-frame-maker* nil)))
    (setf (frame-maker frame) maker)))

(defmethod frame-panes :before ((frame standard-application-frame))
  (when-let ((maker (shiftf (frame-maker frame) nil)))
    (funcall maker frame)))

(defmethod port ((frame standard-application-frame))
  (if-let ((manager (frame-manager frame)))
    (port manager)
    nil))

(defmethod graft ((frame application-frame))
  (let ((sheet (frame-top-level-sheet frame))
        (manager (frame-manager frame)))
    (or (and sheet (graft sheet))
        (and manager (find-graft :port (port manager))))))

(defmethod (setf frame-manager)
    (new-manager (frame standard-application-frame))
  (let ((old-manager (frame-manager frame))
        (old-state (frame-state frame)))
    (unless (eq new-manager old-manager)
      (when old-manager
        (disown-frame old-manager frame))
      (when new-manager
        (adopt-frame new-manager frame)
        (setf (%frame-manager frame) new-manager)
        (case old-state
          (:enabled (enable-frame frame))
          (:shrunk (shrink-frame frame)))))))

(defmethod frame-parent ((frame standard-application-frame))
  (or (frame-calling-frame frame)
      (frame-manager frame)))

(defmethod frame-drawing-colors ((frame standard-application-frame))
  (let ((foreground (%frame-foreground frame))
        (background (%frame-background frame)))
    (if (or foreground background)
        (values foreground background)
        (frame-drawing-colors (frame-calling-frame frame)))))

(defmethod frame-drawing-text-style ((frame standard-application-frame))
  (let ((text-style (%frame-text-style frame))
        (calling-style (frame-drawing-text-style (frame-calling-frame frame))))
    (cond ((null text-style) calling-style)
          ((null calling-style) (parse-text-style text-style))
          (t (merge-text-styles text-style calling-style)))))

;;; A pane cannot be drawn with every ink, and then every repaint would signal an error. So
;;; the frame refuses these inks before it changes anything.
(defun check-frame-ink (ink ground-p)
  (unless (or (null ink)
              (and (designp ink)
                   (not (flipping-ink-p ink))
                   (not (member ink (list +foreground-ink+ +background-ink+)))
                   (or ground-p
                       (not (typep ink '(or opacity region))))))
    (error "~S cannot be the ~:[foreground~;background~] of the panes of a frame." ink ground-p)))

(defmethod shared-initialize :before
    ((frame standard-application-frame) slot-names &key foreground background)
  (declare (ignore slot-names))
  (check-frame-ink foreground nil)
  (check-frame-ink background t))

(defun change-frame-drawing (frame slot value)
  (changing-space-requirements ()
    (call-with-pane-drawing-change
     (lambda () (setf (slot-value frame slot) value))
     (lambda () (frame-drawing-panes frame))))
  value)

(defmethod (setf frame-foreground) (ink (frame standard-application-frame))
  (check-frame-ink ink nil)
  (change-frame-drawing frame 'drawing-foreground ink))

(defmethod (setf frame-background) (ink (frame standard-application-frame))
  (check-frame-ink ink t)
  (change-frame-drawing frame 'drawing-background ink))

(defmethod (setf frame-text-style) (text-style (frame standard-application-frame))
  (when text-style
    (parse-text-style text-style))
  (change-frame-drawing frame 'drawing-text-style text-style))

(defmethod frame-query-io ((frame standard-application-frame))
  (or (frame-standard-input frame)
      (frame-standard-output frame)))

(defmethod shared-initialize :after
    ((obj standard-application-frame) slot-names
     &key (icon nil icon-supplied-p) &allow-other-keys)
  (declare (ignore slot-names))
  (labels ((coerce-to-icon (thing)
             (typecase thing
               ((or string pathname)
                (make-pattern-from-bitmap-file thing))
               (sequence
                (map 'list #'coerce-to-icon thing))
               (t
                thing))))
    (setf (slot-value obj 'icon)
          (cond ((not icon-supplied-p)
                 (remove nil (list *default-icon-large* *default-icon-small*)))
                ((null icon)
                 nil)
                (t
                 (coerce-to-icon icon)))))
  (take-next-frame-maker obj))

(defgeneric reinitialize-panes-and-layouts (frame)
  (:method (frame)
    (declare (ignore frame))
    nil))

(defmethod reinitialize-instance :after
    ((frame standard-application-frame)
     &key (icon nil ip) (pretty-name nil pp) (command-table nil cp))
  (reinitialize-panes-and-layouts frame)
  (let ((fm (frame-manager frame)))
    (and ip (note-frame-icon-changed fm frame icon))
    (and pp (note-frame-pretty-name-changed fm frame pretty-name))
    (and cp (note-frame-command-table-changed fm frame command-table))))

(defvar *take-back-frame-options* (constantly nil)
  "A function that undoes what REINITIALIZE-INSTANCE did to the slots of a frame.")

(defun frame-options-keeper (frame initargs)
  "Return a function that gives the slots of FRAME that INITARGS set the values they have now."
  (let ((functions '()))
    (dolist (slot (c2mop:class-slots (class-of frame)))
      (let ((name (c2mop:slot-definition-name slot)))
        (when (or (eq name 'icon)
                  (loop for key in initargs by #'cddr
                          thereis (member key (c2mop:slot-definition-initargs slot))))
          (push (if (slot-boundp frame name)
                    (let ((value (slot-value frame name)))
                      (lambda () (setf (slot-value frame name) value)))
                    (lambda () (slot-makunbound frame name)))
                functions))))
    (lambda () (mapc #'funcall functions))))

(defmethod reinitialize-instance :around
    ((frame standard-application-frame) &rest initargs &key)
  (with-synchronization (frame-top-level-sheet frame)
      (let ((process (frame-process frame)))
        (or (null process) (eq process (current-process))))
    (let ((*take-back-frame-options* (frame-options-keeper frame initargs)))
      (call-with-pane-drawing-change
       #'call-next-method
       (lambda ()
         (when (intersection initargs '(:foreground :background :text-style))
           (frame-drawing-panes frame)))))))

(defmethod (setf frame-pretty-name) :after (new-value frame)
  (note-frame-pretty-name-changed (frame-manager frame) frame new-value))

(defmethod (setf frame-icon) :after (new-value frame)
  (note-frame-icon-changed (frame-manager frame) frame new-value))

(defmethod frame-all-layouts ((frame application-frame))
  (mapcar #'car (frame-layouts frame)))

(define-condition frame-layout-changed (condition)
  ((frame :initarg :frame :reader frame-layout-changed-frame)))

(defmethod (setf frame-current-layout) :around (name (frame application-frame))
  (let ((old-name (frame-current-layout frame))
        (fm (frame-manager frame))
        (tls (frame-top-level-sheet frame)))
    (unless (eql name old-name)
      (flet ((change ()
               (call-next-method)
               (when fm
                 (generate-panes fm frame)
                 (if (or (null tls) (frame-resize-frame frame))
                     (layout-frame frame)
                     (multiple-value-call #'layout-frame frame (bounding-rectangle-size tls))))))
        (if (and fm tls)
            (call-with-way-back frame old-name #'change (constantly nil))
            (change)))
      (when fm
        (note-frame-layout-changed fm frame)
        (signal 'frame-layout-changed :frame frame)))
    name))

(defmethod (setf frame-command-table) :after (new-table frame)
  (note-frame-command-table-changed (frame-manager frame) frame new-table))

(defmethod (setf frame-menu-bar) :after (new-table frame)
  (note-frame-command-table-changed (frame-manager frame) frame new-table))

(defun update-frame-pane-lists (frame)
  (let ((all-panes     (frame-panes frame))
        (named-panes   (mapcar #'cdr (frame-panes-for-layout frame)))
        (current-panes '()))
    ;; Find intersection of named panes and current layout panes.
    (map-over-sheets (lambda (sheet)
                       (when-let ((index (position sheet named-panes)))
                         (push (cons sheet index) current-panes)))
                     all-panes)
    (setf current-panes (mapcar #'car (sort current-panes #'< :key #'cdr)))
    ;; Populate current-pane list and special pane slots.
    (let* ((interactor (find-pane-of-type current-panes 'interactor-pane))
           (application (find-pane-of-type current-panes 'application-pane))
           (output-pane (or application interactor))
           (input-pane (or interactor
                           application
                           (find-pane-of-type all-panes 'accept-values-pane)
                           (find-pane-of-type all-panes 'clim-stream-pane)))
           (pdoc-pane (find-pane-of-type all-panes 'pointer-documentation-pane)))
      (setf (frame-current-panes frame) current-panes
            (frame-standard-output frame) output-pane
            (frame-standard-input frame) input-pane
            (frame-pointer-documentation-output frame) pdoc-pane))))

(defun note-panes-exchanged (parent old new)
  "NEW took the place of OLD inside PARENT. Output to OLD is recorded until it is shown again. A
new layout finds the panes of the frame anew; here that is done only if they are concerned, as the
program may have set the streams of the frame."
  (flet ((set-waiting (pane waiting-p)
           (map-over-sheets (lambda (sheet)
                              (when (typep sheet 'basic-pane)
                                (setf (pane-awaits-layout-p sheet) waiting-p)))
                            pane))
         (concerned-p (pane)
           (and (sheetp pane)
                (or (sheet-ancestor-p pane old) (sheet-ancestor-p pane new)))))
    (set-waiting new (pane-awaits-layout-p parent))
    (when (sheet-grafted-p parent)
      (set-waiting old t)
      (let ((frame (pane-frame parent)))
        (when (and (typep frame 'standard-application-frame)
                   (or (concerned-p (frame-standard-output frame))
                       (concerned-p (frame-standard-input frame))
                       (some #'concerned-p (mapcar #'cdr (frame-panes-for-layout frame)))))
          (update-frame-pane-lists frame))))))

(defun display-stream-panes (frame root)
  "Run the display functions of the stream panes in ROOT that need it. A pane that the command
loop displays each time keeps the output that it has until then."
  (let ((*application-frame* frame))
    (map-over-sheets (lambda (sheet)
                       (when (typep sheet 'clim-stream-pane)
                         (force-output sheet)
                         (when (or (not (member (pane-needs-redisplay sheet)
                                                '(:command-loop :no-clear)))
                                   (zerop (output-record-count (stream-output-history sheet))))
                           (redisplay-frame-pane frame sheet))))
                     root)))

(defgeneric relayout-frame (frame)
  (:method ((frame standard-application-frame))
    (when-let ((sheet (frame-top-level-sheet frame)))
      (multiple-value-call #'layout-frame
        frame (bounding-rectangle-size sheet)))
    nil))

(defun set-viewport-size (stream width height)
  (let* ((frame (pane-frame stream))
         (sheet (frame-top-level-sheet frame)))
    (multiple-value-bind (old-width old-height)
        (bounding-rectangle-size (or (pane-viewport stream) stream))
      (multiple-value-bind (frame-width frame-height)
          (bounding-rectangle-size sheet)
        (layout-frame frame
                      (+ frame-width (- width old-width))
                      (+ frame-height (- height old-height)))))))

(defun size-frame-from-contents (stream &key width height
                                             (right-margin 10) (bottom-margin 10)
                                             (size-setter #'set-viewport-size))
  (with-bounding-rectangle* (nil nil x2 y2) (stream-output-history stream)
    (flet ((limited (size limit)
             (if limit (min size limit) size)))
      (funcall size-setter stream
               (limited (+ (or width x2) right-margin) (graft-width (graft stream)))
               (limited (+ (or height y2) bottom-margin) (graft-height (graft stream)))))
    (when (pane-viewport stream)
      (scroll-extent stream 0 0)))
  nil)

(defmethod layout-frame ((frame application-frame) &optional width height)
  (when (alexandria:xor width height)
    (error "LAYOUT-FRAME must be called with both WIDTH and HEIGHT or neither"))
  (let ((sheet (frame-top-level-sheet frame)))
    (%layout-sheet sheet width height)
    (when (and (sheet-direct-mirror sheet) (not (typep sheet 'unmanaged-sheet-mixin)))
      (note-size-limits-changed (port sheet) sheet))))

(defun find-pane-of-type (parent type)
  "Returns a pane of `type' in the forest growing from `parent'."
  (map-over-sheets #'(lambda (p)
                       (when (typep p type)
                         (return-from find-pane-of-type p)))
                   parent)
  nil)

(defmethod get-frame-pane ((frame application-frame) pane-name)
  (let ((pane (find-pane-named frame pane-name)))
    (find-pane-of-type pane 'clim-stream-pane)))

(defmethod find-pane-named ((frame application-frame) pane-name &optional (errorp t))
  (map-over-sheets #'(lambda (p)
                       (when (eql pane-name (pane-name p))
                         (return-from find-pane-named p)))
                   (frame-panes frame))
  (when errorp
    (error "There is no pane named ~S in frame ~S" pane-name frame)))


(defun shows-nothing-p (frame sheet)
  "Whether SHEET, such as a rack or a scroll bar, has no output of its own, and no method of the
program displays it."
  (and (typep sheet 'pane)
       (not (typep sheet 'clim-stream-pane))
       (methods-of-classes-p #'redisplay-frame-pane (list frame sheet)
                             '(application-frame pane))))

;;; SBCL compiles the check of the keywords of REDISPLAY-FRAME-PANE for each class of sheet, and
;;; each call asks the window system for the pointer. Most sheets of a frame show nothing.
(defmethod redisplay-frame-panes ((frame application-frame) &key force-p)
  (let ((passed-over nil))
    (map-over-sheets (lambda (sheet)
                       (setf passed-over nil)
                       (cond ((not (shows-nothing-p frame sheet))
                              (redisplay-frame-pane frame sheet :force-p force-p))
                             ((or force-p (pane-needs-redisplay sheet))
                              (redisplay-pane-of-frame frame sheet force-p (constantly nil)))
                             (t
                              (setf (pane-displayed-ahead-p sheet) nil
                                    passed-over sheet))))
                     (frame-top-level-sheet frame))
    (when passed-over
      (highlight-applicable-presentation frame passed-over *input-context*))))

(defmethod frame-replay (frame stream &optional region)
  (declare (ignore frame))
  (stream-replay stream region))

(defmethod frame-properties ((frame application-frame)
                             &optional (property nil propertyp))
  (if propertyp
      (get-property frame property)
      (slot-value frame 'properties)))

(defmethod (setf frame-properties) (value (frame application-frame)
                                    &optional (property nil propertyp))
  (if propertyp
      (set-property frame property value)
      (setf (slot-value frame 'properties) value)))

;;; Command loop interface

(define-condition frame-exit (condition)
  ((frame :initarg :frame :reader frame-exit-frame)))

(define-event-class frame-ended-event (window-manager-event)
  ())

(defun process-running-p (process)
  (and process
       (or (eq process (current-process))
           (process-state process))))

(defmethod frame-process ((frame standard-application-frame))
  (let ((process (slot-value frame 'process)))
    (and (process-running-p process) process)))

(defmethod (setf frame-process) :before (process (frame standard-application-frame))
  (when-let* ((reader (frame-queue-reader frame))
              (sheet (frame-top-level-sheet frame)))
    (retire-queue-reader (sheet-event-queue sheet) reader))
  (setf (frame-queue-reader frame) (and process (make-queue-reader process))))

(defun frame-ended-p (frame)
  "True if the top level of FRAME must return. A frame ends with the frame that called
it."
  (loop with process = (frame-process frame)
        for waiting = frame then (frame-calling-frame waiting)
        while (and process waiting (eq (frame-process waiting) process))
          thereis (or (frame-ending-p waiting)
                      (eq (frame-state waiting) :disowned))))

(defun leave-ended-frame (frame)
  (when (and (frame-ended-p frame)
             (eq (frame-process frame) (current-process)))
    (signal 'frame-exit :frame frame)))

(defmethod handle-event ((sheet top-level-sheet-mixin) (event frame-ended-event))
  (leave-ended-frame (pane-frame sheet)))

(defun wake-ended-frame (frame)
  (when-let ((reader (frame-queue-reader frame)))
    (when (frame-process frame)
      (let ((sheet (frame-top-level-sheet frame)))
        (wake-queue-reader (sheet-event-queue sheet) reader
                           (make-instance 'frame-ended-event :sheet sheet))))))

(defmethod frame-error-output ((frame application-frame))
  (or (slot-value frame 'error-pane)
      (frame-standard-output frame)))

(defmethod frame-exit ((frame standard-application-frame))
  (signal 'frame-exit :frame frame)
  (cond ((frame-process frame)
         (orf (frame-ending-p frame) t)
         (wake-ended-frame frame))
        ((frame-manager frame)
         (disown-frame (frame-manager frame) frame))))

(define-condition frame-port-terminated (error)
  ((frame :initarg :frame :reader frame-port-terminated-frame)
   (cause :initarg :cause :reader frame-port-terminated-cause))
  (:report (lambda (condition stream)
             (format stream "Port for frame ~A has died: ~A"
                     (frame-port-terminated-frame condition)
                     (frame-port-terminated-cause condition)))))

(defun frame-port-alive-p (frame)
  (let* ((manager (frame-manager frame))
         (port (and manager (port manager))))
    (or (null port) (port-alive-p port))))

(defgeneric end-frame-with-port (frame condition)
  (:documentation "Disown FRAME, whose port was destroyed or lost because of CONDITION. If a process
runs FRAME, make its top level end instead and return that process.")
  (:method ((frame application-frame) condition)
    (declare (ignore condition))
    nil)
  (:method ((frame standard-application-frame) condition)
    (let ((runner (frame-runner frame)))
      (cond ((eq (frame-state frame) :disowned)
             nil)
            ((process-running-p runner)
             (when (and (null condition) (not (eq (frame-ending-p frame) :destroy)))
               (setf (frame-ending-p frame) :destroy)
               (wake-ended-frame frame))
             runner)
            ((frame-manager frame)
             (disown-frame (frame-manager frame) frame)
             nil)))))

(defmethod note-port-ending ((sheet top-level-sheet-mixin) condition)
  (or (when-let ((frame (and (typep sheet 'basic-pane) (pane-frame sheet))))
        (end-frame-with-port frame condition))
      (call-next-method)))

(defgeneric frame-terminated (frame cause)
  (:documentation "Report in the process of FRAME that its port has died because of CAUSE,
and leave FRAME and the frames that called it."))

(defmethod frame-terminated ((frame standard-application-frame) cause)
  (let ((outermost frame))
    (loop for waiting = frame then (frame-calling-frame waiting)
          while (and waiting (eq (frame-process waiting) (current-process)))
          do (if (frame-port-alive-p waiting)
                 (orf (frame-ending-p waiting) t)
                 (setf (frame-ending-p waiting) :destroy))
             (setf outermost waiting))
    (restart-case
        ;; Handlers can write about an error before the debugger does, as that of LOAD.
        (let ((*error-output* (error-output-outside)))
          (error 'frame-port-terminated :frame frame :cause cause))
      (abort ()
        :report (lambda (stream)
                  (format stream "Exit ~A" (frame-pretty-name outermost)))))
    (leave-ended-frame outermost)))

(defmethod handle-event ((sheet top-level-sheet-mixin) (event port-terminated-event))
  ;; A frame that met the lost connection itself leaves the event, and may run on another port now.
  (let ((frame (pane-frame sheet)))
    (unless (and (frame-manager frame) (frame-port-alive-p frame))
      (frame-terminated frame (port-terminated-condition event)))))

(defmethod redisplay-frame-pane ((frame application-frame) pane &key force-p)
  (declare (ignore pane force-p))
  nil)

;;; What the display function clears, draws and erases, and a new size or place of the pane,
;;; makes the pane dirty. It is painted once at the end, and when the display function calls
;;; FINISH-OUTPUT. Our own code calls FORCE-OUTPUT there, which does not paint.
(defgeneric do-redisplay-pane (pane cont clearp)
  (:method ((pane pane) cont clearp)
    (with-output-buffered (pane)
      (when clearp
        (window-clear pane))
      (funcall cont)))
  (:method ((pane clim-stream-pane) cont clearp)
    (let ((*error-output* (error-output-beside pane)))
      (with-output-buffered (pane)
        (with-painting-later (pane)
          (with-output-recording-options (pane :record t :draw nil)
            (changing-space-requirements ()
              (when clearp
                (stream-clear-output-history pane)
                (reset-stream-cursor pane (stream-text-cursor pane))
                (scroll-to-origin pane))
              (funcall cont))))
        (seos-paint-now pane)))))

(defun redisplay-pane-of-frame (frame pane force-p display)
  "Call DISPLAY if PANE needs it, and take care of what is highlighted and of the restarts."
  (let ((pane-object (if (typep pane 'pane)
                         pane
                         (find-pane-named frame pane))))
    (restart-case
        (multiple-value-bind (redisplayp clearp)
            (if (and (shiftf (pane-displayed-ahead-p pane-object) nil) (not force-p))
                (values nil nil)
                (pane-needs-redisplay pane-object))
          (when (displayed-by-nothing-p frame pane-object)
            (setf clearp nil))
          (if (or force-p clearp)
              (unhighlight-highlighted-presentation pane)
              (highlight-applicable-presentation frame pane *input-context*))
          (when (or force-p redisplayp)
            (when (and (typep pane-object 'clim-stream-pane)
                       (or force-p (not (painted-by-stream-methods-p pane-object))))
              (stream-add-dirty-region pane-object +everywhere+))
            (do-redisplay-pane pane-object display clearp)
            (unless (or (eq redisplayp :command-loop) (eq redisplayp :no-clear))
              (setf (pane-needs-redisplay pane-object) nil))))
      (clear-pane-try-again ()
        :report "Clear the output history of the pane and reattempt forceful redisplay."
        (window-clear pane)
        (redisplay-frame-pane frame pane :force-p t))
      (clear-pane ()
        :report "Clear the output history of the pane, but don't redisplay."
        (window-clear pane))
      (skip-redisplay ()
        :report "Skip this redisplay."))))

(defmethod redisplay-frame-pane :around ((frame application-frame) pane &key force-p)
  (redisplay-pane-of-frame frame pane force-p #'call-next-method))

(defmethod run-frame-top-level ((frame application-frame)
                                &key &allow-other-keys)
  (funcall (frame-top-level-lambda frame) frame))

;;; The frame whose top level is running. INVOKE-CALLBACK binds *APPLICATION-FRAME* to
;;; the frame of a gadget, which may be a frame that waits for this one.
(defvar *top-level-frame* nil)

(defun invoke-with-exit-restart (frame continuation)
  (with-simple-restart (exit-frame "Exit ~A" (frame-pretty-name frame))
    (funcall continuation)))

(defun invoke-with-top-level-restart (frame continuation)
  (with-simple-restart (return-to-top-level "~A top level" (frame-pretty-name frame))
    (funcall continuation)))

;;; The size of a window comes from the output of the panes whose size is :COMPUTE, so
;;; they are displayed before it opens. The normal display then finds that done.

(defgeneric pane-size-awaits-output-p (pane)
  (:documentation "Whether PANE computes its size from output that it does not have yet.")
  (:method (pane)
    (declare (ignore pane))
    nil))

(defun frame-given-size (frame)
  "(values width height), with NIL for one that FRAME leaves to its panes."
  (with-slots (geometry-left geometry-top geometry-right geometry-bottom
               geometry-width geometry-height)
      frame
    (values (or geometry-width
                (and geometry-left geometry-right (- geometry-right geometry-left)))
            (or geometry-height
                (and geometry-top geometry-bottom (- geometry-bottom geometry-top))))))

(defun frame-size-given-p (frame)
  (multiple-value-bind (width height) (frame-given-size frame)
    (and width height)))

(defun frame-size-on-screen (frame)
  "The size of FRAME, where a dimension that it does not give is at most that of the graft."
  (flet ((limited (size given limit)
           (if (or given (null limit)) size (min size limit))))
    (let ((graft (graft (frame-top-level-sheet frame))))
      (multiple-value-bind (width height) (frame-geometry* frame)
        (multiple-value-bind (given-width given-height) (frame-given-size frame)
          (values (limited width given-width (graft-width graft))
                  (limited height given-height (graft-height graft))))))))

(defun pane-given-size (pane)
  "The width and the height of PANE, with NIL for one that is :COMPUTE."
  (multiple-value-bind (width height) (bounding-rectangle-size pane)
    (list (unless (eq (pane-user-width pane) :compute) width)
          (unless (eq (pane-user-height pane) :compute) height))))

(defun call-with-panes-ahead (panes continuation)
  "Call CONTINUATION, and leave PANES as they were before if it does not return."
  (let ((needs (mapcar #'pane-redisplay-needed panes))
        (returned nil))
    (unwind-protect (multiple-value-prog1 (funcall continuation)
                      (setf returned t))
      (unless returned
        (loop for pane in panes
              for need in needs
              do (stream-clear-output-history pane)
                 (setf (pane-needs-redisplay pane) need))))))

(defun display-panes-ahead (frame panes)
  (flet ((display (pane)
           (invoke-at-command-level frame (lambda () (redisplay-frame-pane frame pane)))
           (setf (pane-displayed-ahead-p pane) (and (pane-needs-redisplay pane) t)))
         (lay-out ()
           (forget-space-requirements (frame-top-level-sheet frame))
           (multiple-value-bind (width height) (frame-size-on-screen frame)
             (layout-frame frame width height))))
    (let ((sizes (mapcar #'pane-given-size panes))
          (needs (mapcar #'pane-redisplay-needed panes)))
      (changing-space-requirements ()
        (mapc #'display panes)
        (lay-out))
      (when-let ((changed (loop for pane in panes
                                for size in sizes
                                for need in needs
                                unless (equal size (pane-given-size pane))
                                  collect (cons pane need))))
        (changing-space-requirements ()
          (loop for (pane . need) in changed
                do (window-clear pane)
                   (setf (pane-needs-redisplay pane) need)
                   (display pane))
          (lay-out))))))

(defgeneric frame-owner-window (frame)
  (:documentation "The window that the window manager is told the window of FRAME belongs to, or
NIL. A window manager puts a dialog over its owner, whatever place the program wants.")
  (:method (frame)
    (when-let ((caller (frame-calling-frame frame)))
      (frame-top-level-sheet caller))))

(defgeneric open-frame (frame)
  (:documentation "Enable FRAME, which is adopted, when its window has its size."))

(defmethod open-frame (frame)
  (let ((panes '()))
    (unless (or (not (typep frame 'frame-geometry-mixin)) (frame-size-given-p frame))
      (map-over-sheets (lambda (sheet)
                         (when (pane-size-awaits-output-p sheet)
                           (push sheet panes)))
                       (frame-top-level-sheet frame)))
    (when panes
      (block display
        (handler-bind ((frame-exit
                         (lambda (condition)
                           (when (eq (frame-exit-frame condition) frame)
                             (orf (frame-ending-p frame) t)
                             (return-from display)))))
          (loop
            (invoke-with-top-level-restart
             frame
             (lambda ()
               (call-with-panes-ahead
                panes
                (lambda ()
                  (invoke-with-frame-streams
                   frame (lambda () (display-panes-ahead frame (reverse panes))))))
               (return-from display)))))))
    (unless (frame-ended-p frame)
      (enable-frame frame))))

(defvar *unopened-frame* nil
  "The frame whose top level is about to run and whose window has not been shown, or NIL.")

(defmethod enable-frame :around ((frame application-frame))
  (cond ((and (eq frame *unopened-frame*) (eq (frame-state frame) :disabled))
         (let ((*unopened-frame* nil))
           (open-frame frame))
         (frame-state frame))
        (t
         (call-next-method))))

(defvar *before-top-level* (constantly nil)
  "A function of a frame that is called between the :BEFORE methods of RUN-FRAME-TOP-LEVEL and
its primary method.")

;;; The :BEFORE method for the most general class is the last one.
(defmethod run-frame-top-level :before ((frame application-frame) &key)
  (funcall *before-top-level* frame))

(defgeneric frame-stays-open-p (frame)
  (:documentation "Whether the window of FRAME stays when its top level returns.")
  (:method (frame)
    (declare (ignore frame))
    nil))

(defvar *frame-runner-lock* (make-lock "runners of frames"))

(defun take-frame (frame)
  "Make the current process the runner of FRAME, and return NIL if one that is alive runs it."
  (with-lock-held (*frame-runner-lock*)
    (unless (process-running-p (frame-runner frame))
      (setf (frame-runner frame) (current-process)))))

(defun frame-focused-sheet (frame)
  "The sheet with the keyboard, if it is in the window of FRAME."
  (when-let* ((window (frame-top-level-sheet frame))
              (port (port window))
              (sheet (port-keyboard-input-focus port)))
    (when (sheet-ancestor-p sheet window)
      sheet)))

(defun leave-frame-without-port (frame condition)
  "Leave FRAME if CONDITION comes from a request that failed because its port was destroyed or lost.
Another error stays with the program, but the window that shows errors is gone with the port."
  (when-let* ((manager (frame-manager frame))
              (port (port manager)))
    (let ((lost (port-connection-lost-p port condition)))
      (when lost
        (port-terminated port condition))
      (unless (port-alive-p port)
        (setf *error-output* (error-output-outside)))
      (cond ((not (port-destroyed-p port))
             (cond ((not lost))
                   ;; The cleanup of a frame that leaves can meet the lost connection again.
                   ((frame-ended-p frame)
                    (leave-ended-frame frame))
                   (t
                    (frame-terminated frame condition))))
            ((or lost
                 (and (typep condition 'port-is-terminated)
                      (eq (port-is-terminated-port condition) port)))
             (signal 'frame-exit :frame frame))))))

(defun call-until-port-ends (frame function)
  "Call FUNCTION, which opens and runs FRAME, until it returns, FRAME exits or its port has ended."
  (block nil
    (handler-bind ((frame-exit (lambda (condition)
                                 (when (eq (frame-exit-frame condition) frame)
                                   (return)))))
      ;; A handler does not see the others of its own HANDLER-BIND, and this one signals FRAME-EXIT.
      (handler-bind ((error (lambda (condition)
                              (leave-frame-without-port frame condition))))
        (funcall function)))))

(defun leave-destroyed-port (frame)
  "Leave FRAME if its port was destroyed before the top level could note that."
  (let ((manager (frame-manager frame)))
    (when (and manager (port manager) (port-destroyed-p (port manager)))
      (setf (frame-ending-p frame) :destroy)
      (leave-ended-frame frame))))

(defmacro until-port-ends ((frame) &body body)
  `(call-until-port-ends ,frame (lambda () ,@body)))

;; A nested event loop can receive a command or its wakeup while the caller's
;; input context is suspended. Remember the types until the dialog returns.
(defvar *suspended-command-readers* nil)

(defun run-taken-frame (frame port continuation)
  "Open FRAME, call CONTINUATION until the top level returns, and close FRAME."
  (let* ((caller (frame-calling-frame frame))
         (waiting (and caller (eq (current-process) (frame-process caller))
                       (frame-reading-command-p caller) (list caller)))
         (*suspended-command-readers* (if waiting
                                         (cons waiting *suspended-command-readers*)
                                         *suspended-command-readers*)))
    (unwind-protect (run-frame-with-input-context frame port continuation)
      (when (cdr waiting)
        (when-let ((reader (frame-queue-reader caller)))
          (wake-command-reader caller reader (cdr waiting)))))))

(defun run-frame-with-input-context (frame port continuation)
  (let ((*application-frame* frame)
        (*top-level-frame* frame)
        (*input-context* nil)
        (*input-wait-test* #'input-context-wait-test)
        (*input-wait-handler* #'input-context-wait-handler)
        (*pointer-button-press-handler* #'input-context-button-press-handler)
        (original-state (progn
                          (unless (frame-port-alive-p frame)
                            (disown-frame (frame-manager frame) frame))
                          (if (frame-adopted-early-p frame)
                              :disowned
                              (frame-state frame))))
        (focus-before nil))
    (declare (special *input-context* *input-wait-test* *input-wait-handler*
                      *pointer-button-press-handler*))
    (letf (((frame-process frame) (current-process))
           ((frame-ending-p frame) nil))
      (invoke-with-exit-restart
       frame
       (lambda ()
         (unwind-protect
              (until-port-ends (frame)
                (leave-destroyed-port frame)
                (when (eq (frame-state frame) :disowned)
                  (adopt-frame (or (frame-manager frame)
                                   (find-frame-manager :port port))
                               frame))
                (loop named run-frame-loop
                      with focused = nil
                      with opening = nil
                      for *default-frame-manager* = (frame-manager frame)
                      until (frame-ended-p frame)
                      do (block run-frame-iter
                           (handler-bind
                               ((frame-layout-changed
                                  (lambda (condition)
                                    (when (and (not opening)
                                               (eq (frame-layout-changed-frame condition) frame)
                                               (eq *top-level-frame* frame))
                                      (setf focused (frame-focused-sheet frame))
                                      (return-from run-frame-iter))))
                                (frame-exit
                                  (lambda (condition)
                                    (when (eq (frame-exit-frame condition) frame)
                                      (return-from run-frame-loop)))))
                             (invoke-with-top-level-restart
                              frame
                              (lambda ()
                                (flet ((take-keyboard ()
                                         (when-let ((sheet (or (shiftf focused nil)
                                                               (frame-query-io frame))))
                                           (let ((present (frame-focused-sheet frame)))
                                             (unless (eq sheet present)
                                               (let ((before (stream-set-input-focus sheet)))
                                                 (unless present
                                                   (orf focus-before before))))))))
                                  (let* ((shown (not (eq (frame-state frame) :disabled)))
                                         (*unopened-frame* (if shown nil frame))
                                         (present (frame-focused-sheet frame))
                                         (*before-top-level*
                                           (lambda (opened)
                                             (when (and (eq opened frame) (not shown))
                                               (setf shown t)
                                               (when (eq (frame-state frame) :disabled)
                                                 (setf opening t)
                                                 (unwind-protect (enable-frame frame)
                                                   (setf opening nil)))
                                               (setf *unopened-frame* nil)
                                               (when (frame-ended-p frame)
                                                 (return-from run-frame-loop))
                                               (when (member (frame-focused-sheet frame)
                                                             (list nil present))
                                                 (take-keyboard))))))
                                    (when shown
                                      (take-keyboard))
                                    (return-from run-frame-loop
                                      (funcall continuation))))))))))
           (when-let ((port (and focus-before (port focus-before))))
             (when-port-alive (port)
               (stream-set-input-focus focus-before)))
           (setf (frame-process frame) nil)
           (if (or (eq original-state :disowned)
                   (eq (frame-ending-p frame) :destroy))
               (when-let ((fm (frame-manager frame)))
                 (disown-frame fm frame))
               (unless (and (frame-stays-open-p frame)
                            (member original-state '(:enabled :shrunk)))
                 (disable-frame frame)))))))))

(defmethod run-frame-top-level :around ((frame application-frame) &key port)
  (when (take-frame frame)
    (unwind-protect (run-taken-frame frame port (lambda () (call-next-method)))
      (setf (frame-runner frame) nil))))

(defparameter +default-prompt-style+ (make-text-style nil :bold nil))

(defun invoke-at-command-level (frame continuation)
  (restart-case (values (funcall continuation) nil)
    (abort ()
      :report (lambda (stream)
                (format stream "Return to ~A command level" (frame-pretty-name frame)))
      (values nil t))))

(define-keyword-generic default-frame-top-level/process-command (frame stream &key prompt)
  (:method :around ((frame application-frame) stream  &key prompt)
    (declare (ignore stream prompt))
    (multiple-value-bind (value abortedp)
        (invoke-at-command-level frame (lambda () (call-next-method)))
      (when abortedp
        ;; FRAME-QUERY-IO could have changed while executing the command.
        (let ((stream (frame-query-io frame)))
          (if (typep stream 'interactor-pane)
              (format stream "~&Command aborted.~&")
              (beep stream))))
      ;; The command may have changed what the panes show before it was aborted.
      (or value abortedp)))
  (:method ((frame application-frame) stream &key prompt)
    (declare (ignore prompt))
    (when-let ((command (read-frame-command frame :stream stream)))
      (execute-frame-command frame command)
      t))
  (:method ((frame application-frame) (stream interactor-pane) &key prompt)
    (let ((cursor (stream-text-cursor stream)))
      (flet ((update-prompt-p ()
               (if-let ((record (interactor-last-prompt-record stream)))
                 (multiple-value-bind (x y)
                     (output-record-end-cursor-position record)
                   (multiple-value-bind (cx cy)
                       (cursor-position cursor)
                     (not (and (= x cx) (= y cy)))))
                 t))
             (prompt-for-command ()
               (with-text-style (stream +default-prompt-style+)
                 (if (stringp prompt)
                     (write-string prompt stream)
                     (funcall prompt stream frame)))
               (finish-output stream)))
        (when (and prompt (update-prompt-p))
          (fresh-line stream)
          (setf (interactor-last-prompt-record stream)
                (updating-output (stream)
                  (prompt-for-command))))
        ;; These cursor sheningans are to ensure that the cursor position does
        ;; not change when command is not printed (:echo nil) and when the
        ;; command does not output to the stream itself. The cursor position
        ;; is later checked by update-prompt-p to decide whether we need to
        ;; print a new line and the prompt again or not. -- jd 2026-01-19
        (when-let ((command (read-frame-command frame :stream stream)))
          (multiple-value-bind (prev-cx prev-cy) (cursor-position cursor)
            (fresh-line stream)
            (multiple-value-bind (next-cx next-cy) (cursor-position cursor)
              (execute-frame-command frame command)
              (fresh-line stream)
              (finish-output stream)
              (multiple-value-bind (last-cx last-cy) (cursor-position cursor)
                (when (and (= next-cx last-cx) (= next-cy last-cy))
                  (setf (cursor-position cursor) (values prev-cx prev-cy))))))
          t)))))

(defun invoke-with-debugger-outside (continuation)
  "Call CONTINUATION. If *ERROR-OUTPUT* is a window then, the debugger does not write to it."
  (let ((outer-hook sb-ext:*invoke-debugger-hook*))
    (flet ((debug-outside (condition hook)
             (declare (ignore hook))
             (let ((sb-ext:*invoke-debugger-hook* outer-hook)
                   (*error-output* (error-output-outside)))
               (invoke-debugger condition))))
      ;; A command may install another debugger, which stays.
      (let ((installed #'debug-outside))
        (unwind-protect
             (let ((sb-ext:*invoke-debugger-hook* #'debug-outside))
               (unwind-protect (funcall continuation)
                 (setf installed sb-ext:*invoke-debugger-hook*)))
          (unless (eq installed #'debug-outside)
            (setf sb-ext:*invoke-debugger-hook* installed)))))))

(defun invoke-with-frame-streams (frame continuation)
  "Call CONTINUATION with the standard streams of FRAME."
  (let* ((*outer-error-output* (error-output-outside))
         (*standard-input*  (or (frame-standard-input frame)  *standard-input*))
         (*standard-output* (or (frame-standard-output frame) *standard-output*))
         (*query-io* (or (frame-query-io frame) *query-io*))
         (*error-output* (or (frame-error-output frame) *error-output*))
         (*pointer-documentation-output* (frame-pointer-documentation-output frame)))
    (invoke-with-debugger-outside continuation)))

(defmethod default-frame-top-level
    ((frame application-frame)
     &key command-parser command-unparser partial-command-parser
          (prompt "Command: "))
  (loop
    (leave-ended-frame frame)
    ;; The variables are rebound each time through the loop because the
    ;; values of frame-standard-input et al. might be changed by a command.
    ;;
    ;; We rebind *QUERY-IO* ensuring variable is always a stream,
    ;; but we use FRAME-QUERY-IO for our own actions and to decide
    ;; whenever frame has the query IO stream associated with it..
    (let* ((frame-query-io (frame-query-io frame))
           (interactorp (typep frame-query-io 'interactor-pane))
           (*command-parser*
             (or command-parser
                 (if interactorp
                     #'command-line-command-parser
                     #'menu-command-parser)))
           (*command-unparser*
             (or command-unparser
                 #'command-line-command-unparser))
           (*partial-command-parser*
             (or partial-command-parser
                 (if interactorp
                     #'command-line-read-remaining-arguments-for-partial-command
                     #'menu-read-remaining-arguments-for-partial-command))))
      (invoke-with-frame-streams
       frame
       (lambda ()
         (invoke-at-command-level frame (lambda () (redisplay-frame-panes frame)))
         (default-frame-top-level/process-command
          frame frame-query-io :prompt prompt))))))

(define-condition frame-command-queued (condition)
  ((frame :initarg :frame :reader frame-command-queued-frame))
  (:documentation "A command is in the queue of the frame, which waits for one but does not
accept this one as input."))

(defgeneric queued-command (item)
  (:documentation "The command that ITEM of the command queue of a frame stands for when the frame
takes it, or NIL if there is none any more.")
  (:method (item)
    item))

(defgeneric waits-for-typed-line-p (item)
  (:documentation "Whether ITEM of the command queue of a frame lets the user finish the line. What
the user does, such as a click on a button, does not wait.")
  (:method (item)
    (declare (ignore item))
    nil))

(defmethod read-frame-command :around
    ((frame application-frame) &key (stream *standard-input*))
  (loop
    (let* ((item (queue-read-no-hang (frame-command-queue frame)))
           (command (and item (queued-command item))))
      (cond ((null item)
             (block reading
               (handler-bind ((frame-command-queued
                                (lambda (condition)
                                  (when (eq (frame-command-queued-frame condition) frame)
                                    (return-from reading)))))
                 (letf (((frame-reading-command-p frame) t))
                   (return (call-next-method))))))
            ((null command))
            ((partial-command-p command)
             (letf (((frame-reading-command-p frame) t))
               (return (ensure-complete-command command (frame-command-table frame) stream))))
            (t
             (return command))))))

(defmethod read-frame-command ((frame application-frame)
                               &key (stream *standard-input*))
  ;; The following is the correct interpretation according to the spec.  I
  ;; think it is terribly counterintuitive and want to look into what existing
  ;; CLIMs do before giving in to it.  If we do things as the spec says,
  ;; command accelerators will appear to not work, confusing new users.
  #+(or)
  (read-command (frame-command-table frame) :use-keystrokes nil :stream stream)
  (let ((command-table (frame-command-table frame)))
    (if stream
        (read-command command-table :use-keystrokes t :stream stream)
        (with-input-context (`(command :command-table ,command-table))
            (object)
            (simple-event-loop frame)
          (t (ensure-complete-command object command-table nil))))))

(define-event-class execute-command-event (window-manager-event)
  ((sheet :initarg :sheet :reader event-sheet)
   (frame :initarg :frame :reader execute-command-event-frame)
   (command :initarg :command :reader execute-command-event-command :reader queued-command)
   (waits-for-typed-line-p :initarg :waits-for-typed-line-p :initform nil
                           :reader waits-for-typed-line-p)))

(define-event-class presentation-event (standard-event)
  ((value :initarg :value :reader presentation-event-value :reader queued-command)
   (frame :initarg :frame :reader presentation-event-frame)
   (presentation-type :initarg :presentation-type
                      :initform 'command
                      :reader event-presentation-type)
   (queuep :initarg :queuep :initform nil)
   (waits-for-typed-line-p :initarg :waits-for-typed-line-p :initform nil
                           :reader waits-for-typed-line-p)))

(defun sent-by-another-process-p (frame)
  (not (eq (frame-process frame) (current-process))))

(defgeneric execute-command-in-frame (frame command &key &allow-other-keys)
  (:method ((frame standard-application-frame) command
            &key (presentation-type 'command) queuep)
    (let ((sheet (frame-top-level-sheet frame)))
      (queue-append (sheet-event-queue sheet)
                    (make-instance 'presentation-event
                                   :sheet sheet
                                   :frame frame
                                   :value command
                                   :presentation-type presentation-type
                                   :queuep queuep
                                   :waits-for-typed-line-p
                                   (and (eq (presentation-type-name presentation-type) 'command)
                                        (sent-by-another-process-p frame)))))))

(defun deliver-command-event (sheet frame event ptype)
  "Deliver the command of EVENT, or queue EVENT itself if it lets the user finish the line."
  (if (and (waits-for-typed-line-p event)
           (or (not (eq frame *application-frame*))
               (not (typed-line-empty-p frame))))
      (queue-frame-command frame event ptype)
      (deliver-command sheet frame (queued-command event) ptype)))

(defmethod handle-event ((sheet top-level-sheet-mixin) (event presentation-event))
  (deliver-command-event sheet (presentation-event-frame event) event
                         (event-presentation-type event)))

(defmethod handle-event ((sheet top-level-sheet-mixin)
                         (event execute-command-event))
  (let ((frame (execute-command-event-frame event)))
    (deliver-command-event sheet frame event
                           `(command :command-table ,(frame-command-table frame)))))

(defun input-context-accepts-p (ptype)
  (some (lambda (context)
          (presentation-subtypep ptype (input-context-type context)))
        *input-context*))

(defun note-command-ready (frame ptype)
  (if-let ((waiting (assoc frame *suspended-command-readers*)))
    (pushnew ptype (cdr waiting) :test #'equal)
    (when (and (eq frame *application-frame*)
               (or (typed-line-empty-p frame)
                   (queue-peek-if (complement #'waits-for-typed-line-p)
                                  (frame-command-queue frame)))
               (input-context-accepts-p ptype))
      (signal 'frame-command-queued :frame frame))))

(defun note-typed-line-empty (frame)
  "Let a command run that has waited because the user was typing for FRAME."
  (when (and (typep frame 'standard-application-frame)
             (queue-listen (frame-command-queue frame)))
    (note-command-ready frame `(command :command-table ,(frame-command-table frame)))))

(defun wake-command-reader (frame reader types)
  (let ((window (frame-top-level-sheet frame)))
    (wake-queue-reader
     (sheet-event-queue window) reader
     (make-instance 'lambda-event :sheet window
                    :thunk (lambda ()
                             (when (queue-listen (frame-command-queue frame))
                               (dolist (type types) (note-command-ready frame type))))))))

(defun queue-frame-command (frame item ptype)
  "Queue ITEM, whose command has the type PTYPE, and wake FRAME if it waits for a command."
  (queue-append (frame-command-queue frame) item)
  ;; A disabled command does not match, but a frame that waits for a command
  ;; executes it at once.
  (if (or (eq frame *application-frame*) (assoc frame *suspended-command-readers*))
      (note-command-ready frame ptype)
      (when-let* ((reader (frame-queue-reader frame))
                  (process (frame-process frame)))
        (unless (eq process (current-process))
          (wake-command-reader frame reader (list ptype))))))

(defun typing-argument-p (frame)
  "Whether the user types a line for FRAME that takes no command now, such as an argument."
  (and *input-editing-stream*
       (eq frame *input-editing-frame*)
       (typep frame 'standard-application-frame)
       (not (input-context-accepts-p `(command :command-table ,(frame-command-table frame))))))

(defun queue-command-after-line (frame command)
  "Queue COMMAND, which the user gave while TYPING-ARGUMENT-P is true of FRAME."
  (queue-frame-command frame (expand-partial-command command)
                       `(command :command-table ,(frame-command-table frame))))

(defgeneric deliver-command (sheet frame command ptype)
  (:method (sheet (frame standard-application-frame) command ptype)
    (when (eq frame *application-frame*)
      (throw-object-ptype command ptype :sheet sheet))
    ;; We could have gotten here because:
    ;;
    ;; 1) a frame is not the *application-frame*, or
    ;; 2) throw-object-ptype did not match the existing input context.
    ;;
    ;; In both cases executing the command is not immedietely possible, so we
    ;; enqueue the command for EXECUTE-FRAME-COMMAND to pick it up during the
    ;; next iteration. -- jd 2020-12-09
    (queue-frame-command frame command ptype)))

(defmethod execute-frame-command ((frame standard-application-frame) command)
  (check-type command cons)
  (if (and (or (null (frame-process frame))
               (eq (frame-process frame) (current-process)))
           (not (frame-reading-command-p frame)))
      (let ((*application-frame* frame)
            (name (command-name command))
            (args (command-arguments command)))
        (multiple-value-prog1
            (restart-case (apply name args)
              (try-again ()
                :report (lambda (stream)
                          (format stream "Try executing the command ~S again." name))
                (execute-frame-command frame command)))
          (leave-ended-frame frame)))
      (let* ((sheet (frame-top-level-sheet frame))
             (queue (sheet-event-queue sheet)))
        (queue-append queue (make-instance 'execute-command-event
                                           :sheet sheet
                                           :frame frame
                                           :command command
                                           :waits-for-typed-line-p
                                           (sent-by-another-process-p frame))))))

(defmethod execute-frame-command ((frame application-frame) command)
  (check-type command cons)
  (apply (car command) (cdr command)))

(defmethod command-enabled (command-name (frame standard-application-frame)
                            &optional (command-table (frame-command-table frame)))
  (and (command-accessible-in-command-table-p command-name command-table)
       (not (member command-name (disabled-commands frame)))))

(defmethod (setf command-enabled)
    (enabled command-name (frame standard-application-frame))
  (unless (command-accessible-in-command-table-p command-name
                                                 (frame-command-table frame))
    (return-from command-enabled nil))
  (with-accessors ((disabled-commands disabled-commands))
      frame
    (if enabled
        (progn
          (setf disabled-commands (delete command-name disabled-commands))
          (note-command-enabled (frame-manager frame) frame command-name))
        (progn
          (pushnew command-name disabled-commands)
          (note-command-disabled (frame-manager frame) frame command-name)))
    enabled))

(defgeneric command-menu-enabled (command-table frame)
  (:method (command-table (frame standard-application-frame))
    (not (member (find-command-table command-table :errorp nil)
                 (disabled-commands frame)
                 :key (lambda (disabled) (find-command-table disabled :errorp nil))))))

(defgeneric (setf command-menu-enabled) (enabled command-table frame)
  (:method (enabled command-table (frame standard-application-frame))
    (let ((table (find-command-table command-table)))
      (with-accessors ((disabled-commands disabled-commands)) frame
        (setf disabled-commands (remove table disabled-commands))
        (unless enabled
          (push table disabled-commands)))
      (menu-bar-refresh-command frame table enabled))
    enabled))

(defmethod display-command-menu (frame (stream fundamental-output-stream)
                                 &rest args &key
                                 (command-table (frame-command-table frame))
                                 initial-spacing row-wise max-width
                                 max-height n-rows n-columns
                                 (cell-align-x :left) (cell-align-y :top)
                                 &allow-other-keys)
  (declare (ignore initial-spacing row-wise max-width max-height
                   n-rows n-columns cell-align-x cell-align-y))
  (when (eq command-table t)
    (setf command-table (frame-command-table frame)))
  (with-keywords-removed (args (:command-table))
    (apply-with-keywords 'display-command-table-menu
                         (list (find-command-table command-table) stream) args)))

(defmethod enable-frame ((frame application-frame))
  (let ((old-value (slot-value frame 'state)))
    (when (eq old-value :disowned)
      (error "Cannot enable the disowned frame ~S." frame))
    (setf (slot-value frame 'state) :enabled)
    (let ((done nil))
      (unwind-protect
           (progn
             (ecase old-value
               (:disabled
                (note-frame-enabled (frame-manager frame) frame))
               (:shrunk
                (note-frame-deiconified (frame-manager frame) frame))
               (:enabled))
             (setf done t))
        (when (and (not done) (eq (frame-state frame) :enabled))
          (setf (slot-value frame 'state) old-value))))
    (frame-state frame)))

(defmethod disable-frame ((frame application-frame))
  (unless (eq (slot-value frame 'state) :disowned)
    (setf (slot-value frame 'state) :disabled)
    (note-frame-disabled (frame-manager frame) frame))
  (frame-state frame))

(defmethod shrink-frame ((frame application-frame))
  (unless (eq (slot-value frame 'state) :disowned)
    (setf (slot-value frame 'state) :shrunk)
    (note-frame-iconified (frame-manager frame) frame))
  (frame-state frame))

(defmethod (setf frame-state) (state (frame application-frame))
  (check-type state (member :enabled :disabled :shrunk :disowned))
  (unless (eq state (frame-state frame))
    (when (eq (frame-state frame) :disowned)
      (error "The frame ~S has no frame manager and cannot be ~(~A~)." frame state))
    (ecase state
      (:enabled (enable-frame frame))
      (:disabled (disable-frame frame))
      (:shrunk (shrink-frame frame))
      (:disowned (disown-frame (frame-manager frame) frame))))
  state)

(defgeneric iconify-frame (frame)
  (:method ((frame standard-application-frame))
    (shrink-frame frame)
    nil))

(defgeneric deiconify-frame (frame)
  (:method ((frame standard-application-frame))
    (enable-frame frame)
    nil))

(defmethod destroy-frame ((frame application-frame))
  (when (eq (frame-state frame) :enabled)
    (disable-frame frame))
  (cond ((frame-process frame)
         (setf (frame-ending-p frame) :destroy)
         (wake-ended-frame frame))
        ((frame-manager frame)
         (disown-frame (frame-manager frame) frame))))

(defmethod raise-frame ((frame application-frame))
  (when (eq (frame-state frame) :enabled)
    (raise-sheet (frame-top-level-sheet frame))))

(defmethod bury-frame ((frame application-frame))
  (when (eq (frame-state frame) :enabled)
    (bury-sheet (frame-top-level-sheet frame))))

(defun make-adoptable-frame (class frame-manager initargs)
  "Make a frame. A method that initializes it and asks for its panes has it adopted by FRAME-MANAGER,
or by the default one."
  (let ((adopted nil) (made nil))
    (unwind-protect
         (let* ((*next-frame-maker*
                  (lambda (frame)
                    (adopt-frame (or frame-manager (find-frame-manager)) frame)
                    (setf adopted frame
                          (frame-adopted-early-p frame) (null frame-manager))))
                (frame (apply #'make-instance class initargs)))
           (when (typep frame 'standard-application-frame)
             (setf (frame-maker frame) nil))
           (setf made t)
           frame)
      (when (and adopted (not made) (frame-manager adopted))
        (disown-frame (frame-manager adopted) adopted)))))

(defun make-application-frame (frame-name
                               &rest options
                               &key frame-manager
                                    enable
                                    state
                                    save-under (frame-class frame-name)
                                    pretty-name
                                    left top right bottom width height
                               &allow-other-keys)
  (declare (ignore save-under pretty-name left top right bottom width height))
  (check-type state (member nil :enabled :disabled :shrunk :disowned))
  (prepare-classes)
  (with-keywords-removed (options (:frame-manager :enable :state
                                   :save-under :frame-class))
    (let ((frame (make-adoptable-frame frame-class frame-manager
                                       (list* :name frame-name options))))
      (when frame-manager
        (unless (eq (frame-manager frame) frame-manager)
          (adopt-frame frame-manager frame))
        (cond ((or enable (eq state :enabled))
               (enable-frame frame))
              ((eq state :shrunk)
               (shrink-frame frame))
              ((and (eq state :disowned)
                    (not (eq (frame-state frame) :disowned)))
               (disown-frame (frame-manager frame) frame))))
      frame)))

(defgeneric clim-extensions:find-frame-type (frame)
  (:method ((frame t))
    nil)
  (:documentation "Returns the type of the given frame. The return value of this
function can be used by the frame manager to determine the behaviour
of the frame.

This function should never be called by application code. Instead, the
application should define a method for this function that returns the
appropriate value for a frame.

The following values are currently supported by the CLX backend:

NIL - Default frame behaviour.

:OVERRIDE-REDIRECT - The frame will be displayed in front of all other
frames and will not have focus.

:DIALOG - The frame will not have any decorations added by the window manager."))

;;; From Franz Users Guide

(defun find-application-frame (frame-name &rest initargs
                               &key (create t) (activate t)
                               (own-process *multiprocessing-p*) port
                               frame-manager frame-class
                               &allow-other-keys)
  (declare (ignorable frame-class))
  (let ((frame (unless (eq create :force)
                 (block found-frame
                   (map-over-frames
                    #'(lambda (frame)
                        (when (eq (frame-name frame) frame-name)
                          (return-from found-frame frame)))
                    :port port
                    :frame-manager frame-manager)))))
    (unless (or frame create)
      (return-from find-application-frame nil))
    (unless frame
      (with-keywords-removed (initargs (:create :activate :own-process))
        (setq frame (apply #'make-application-frame frame-name initargs))))
    (when (and frame activate)
      (cond ((frame-process frame)
             (raise-frame frame))
            (own-process
             (clim-sys:make-process #'(lambda ()
                                        (run-frame-top-level frame :port port))
                                    :name (format nil "~A" frame-name)))
            (t (run-frame-top-level frame :port port))))
    frame))

;;; Frames and presentations
(defmethod frame-maintain-presentation-histories
    ((frame standard-application-frame))
  (if (find-pane-of-type (frame-panes frame) 'interactor-pane)
      t
      nil))

(defmethod frame-find-innermost-applicable-presentation
    ((frame standard-application-frame) input-context stream x y
     &key event)
  (if (typep event '(and device-event (not pointer-button-event)))
      (find-innermost-applicable-presentation input-context stream x y
                                             :frame frame :modifier-state (event-modifier-state event))
      (find-innermost-applicable-presentation input-context stream x y
                                             :frame frame :event event)))

(defmethod frame-input-context-button-press-handler
    ((frame standard-application-frame)
     (stream output-recording-stream)
     button-press-event)
  (let ((presentation (frame-find-innermost-applicable-presentation
                       frame *input-context* stream
                       (pointer-event-x button-press-event)
                       (pointer-event-y button-press-event)
                       :event button-press-event)))
    (when presentation
      (throw-highlighted-presentation presentation
                                      *input-context*
                                      button-press-event))))

(defmethod frame-input-context-button-press-handler
    ((frame standard-application-frame) stream button-press-event)
  (declare (ignore stream button-press-event))
  nil)

(defmethod frame-input-context-wait-handler
    ((frame standard-application-frame) stream event)
  (declare (ignore event))
  (unhighlight-highlighted-presentation stream)
  (let ((documentation (frame-pointer-documentation-output frame)))
    (when (and (typep documentation 'pointer-documentation-pane)
               (pointer-documentation-state documentation))
      (setf (pointer-documentation-state documentation) nil)
      (window-clear documentation))))

(defmethod frame-input-context-wait-handler
    ((frame standard-application-frame)
     (stream output-recording-stream)
     event)
  (let* ((input-context *input-context*)
         (x (device-event-x event))
         (y (device-event-y event))
         (presentation (frame-find-innermost-applicable-presentation
                        frame input-context stream x y :event event)))
    (set-highlighted-presentation stream presentation)
    (frame-document-highlighted-presentation frame presentation input-context stream x y
                                             (frame-pointer-documentation-output frame))))

;;; CLIM II specification, "Buffering of Output": FORCE-OUTPUT is performed
;;; whenever input is requested on a stream. A command or a callback may write to
;;; any pane, so that applies to every pane of the waiting frame and of the frames
;;; that called it. Panes that buffer output are left to the application.

(defun stream-output-pending-p (stream)
  (or (stream-current-text-output-record stream)
      (needs-layout-p stream)
      (needs-scroll-p stream)
      (not (region-equal (stream-dirty-region stream) +nowhere+))))

;;; WITH-OUTPUT-BUFFERED sets the flag of the medium that draws, and (SETF
;;; MEDIUM-BUFFERING-OUTPUT-P) sets the flag of the medium that records.
(defun stream-buffering-output-p (stream)
  (or (medium-buffering-output-p stream)
      (medium-buffering-output-p (sheet-medium stream))))

(defgeneric frame-events-read-p (frame)
  (:documentation "Whether a process reads the events of the panes of FRAME.")
  (:method (frame)
    (and (frame-process frame) t)))

(defun queue-finish-retry (stream)
  "Leave the retry to the event loop rather than running layout or repaint during unwind."
  (when-let ((frame (and (typep stream 'clim-stream-pane) (pane-frame stream))))
    (when (frame-events-read-p frame)
      (flet ((retry ()
               (when (sheet-grafted-p stream) (finish-output stream))))
        (queue-event stream (make-instance 'lambda-event :sheet stream :thunk #'retry))))))

(defun force-frame-output (frame)
  (loop for waiting = frame then (frame-calling-frame waiting)
        while waiting
        do (when-let ((top-level-sheet (frame-top-level-sheet waiting)))
             (map-over-sheets (lambda (sheet)
                                (when (and (typep sheet 'clim-stream-pane)
                                           (stream-output-pending-p sheet)
                                           (not (stream-buffering-output-p sheet)))
                                  (force-output sheet)))
                              top-level-sheet))))

(defun force-output-before-input (pane)
  (let ((frame (pane-frame pane)))
    (force-frame-output frame)
    (unless (eq frame *application-frame*)
      (force-frame-output *application-frame*))))

(defmethod event-read :before ((pane clim-stream-pane))
  (force-output-before-input pane))

(defmethod event-listen-or-wait :before
    ((pane clim-stream-pane) &key &allow-other-keys)
  (force-output-before-input pane))

(defun simple-event-loop (&optional (frame *application-frame*))
  "An simple event loop for applications that want all events to be handled by
 handle-event methods"
  (when-let* ((sheet (frame-top-level-sheet frame))
              (queue (sheet-event-queue sheet)))
    ;; QUEUE-READ in single-process mode calls PROCESS-NEXT-EVENT itself.
    (loop (force-frame-output frame)
          (let ((event (queue-read queue)))
            (handle-event (event-sheet event) event)))))

;;; Am I missing something?  Does this need to do more? - moore
(defmacro with-application-frame ((frame) &body body)
  `(let ((,frame *application-frame*))
     ,@body))

(defmethod (setf client-setting) (value frame setting)
  (setf (getf (client-settings frame) setting) value))

(defmethod reset-frame (frame &rest client-settings)
  (loop for (setting value) on client-settings by #'cddr
        do (setf (client-setting frame setting) value))
  (note-client-settings-changed (frame-manager frame) frame client-settings))

(defmethod frame-document-highlighted-presentation
    ((frame standard-application-frame) presentation input-context
     window-context x y stream)
  (declare (ignore presentation input-context window-context x y stream))
  (values))

(defmethod frame-document-highlighted-presentation
    ((frame standard-application-frame) presentation input-context
     window-context x y (stream encapsulating-stream))
  (frame-document-highlighted-presentation
   frame presentation input-context
   window-context x y (encapsulating-stream-stream stream)))

(defmethod frame-document-highlighted-presentation
    ((frame standard-application-frame) presentation input-context
     window-context x y (stream clim-stream-pane))
  (let ((fm (frame-manager frame)))
    (frame-manager-display-pointer-documentation
     fm frame presentation input-context window-context x y
     (frame-manager-pointer-documentation-stream fm frame stream))))


(defmethod frame-drag-and-drop-feedback
    ((frame standard-application-frame) from-presentation stream
     initial-x initial-y x y state)
  (declare (ignore frame from-presentation stream initial-x initial-y x y state))
  (values))

(defmethod frame-drag-and-drop-feedback
    ((frame standard-application-frame) from-presentation (stream encapsulating-stream)
     initial-x initial-y x y state)
  (frame-drag-and-drop-feedback frame from-presentation (encapsulating-stream-stream stream)
                                initial-x initial-y x y state))

(defmethod frame-drag-and-drop-feedback
    ((frame standard-application-frame) from-presentation (stream output-recording-stream)
     initial-x initial-y x y state)
  (with-bounding-rectangle* (fp-x1 fp-y1 fp-x2 fp-y2)
      from-presentation
    ;; Offset from origin of presentation is preserved throughout
    (let* ((x-off (-  fp-x1 initial-x))
           (y-off (-  fp-y1 initial-y))
           (highlite-x1 (+ x-off x))
           (highlite-y1 (+ y-off y))
           (highlite-x2 (+ highlite-x1 (- fp-x2 fp-x1)))
           (highlite-y2 (+ highlite-y1 (- fp-y2 fp-y1))))
      (ecase state
        (:highlight
         (when *dragged-presentation*
           (setf *drag-outline*
                 (list stream highlite-x1 highlite-y1 highlite-x2 highlite-y2)))
         (draw-drag-outline stream highlite-x1 highlite-y1 highlite-x2 highlite-y2))
        (:unhighlight
         (setf *drag-outline* nil)
         (with-identity-transformation (stream)
           (dispatch-repaint stream
                             (make-rectangle* (1- highlite-x1) (1- highlite-y1)
                                              (1+ highlite-x2) (1+ highlite-y2)))))))))

(defmethod frame-drag-and-drop-highlighting
    ((frame standard-application-frame) to-presentation stream state)
  (highlight-output-record to-presentation stream state))
