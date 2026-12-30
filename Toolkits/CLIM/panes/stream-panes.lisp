;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998-2001 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2000 by Iban Hatchondo <hatchond@emi.u-bordeaux.fr>
;;;  (c) copyright 2000 by Julien Boninfante <boninfan@emi.u-bordeaux.fr>
;;;  (c) copyright 2001 by Lionel Salabartan <salabart@emi.u-bordeaux.fr>
;;;  (c) copyright 2001 by Arnaud Rouanet <rouanet@emi.u-bordeaux.fr>
;;;  (c) copyright 2001-2002, 2014 by Robert Strandh <robert.strandh@gmail.com>
;;;  (c) copyright 2002-2003 by Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;  (c) copyright 2021 by Jan Moringen <jmoringe@techfak.uni-bielefeld.de>
;;;  (c) copyright 2020-2024 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Implementation of the 29.4 CLIM Stream Panes.
;;;

(in-package #:clim-internals)

(defclass clim-stream-pane (text-selection-mixin
                            standard-extended-input-stream
                            standard-extended-output-stream
                            ;; Needed for GADGET-OUTPUT-RECORD.
                            #- (or) sheet-multiple-child-mixin
                            #+ (or) sheet-leaf-mixin
                            basic-pane)
  ((redisplay-needed :initarg :display-time)
   (display-time :initarg :display-time :reader pane-display-time)
   (display-function :initform nil
                     :initarg :display-function
                     :accessor pane-display-function)
   (kept-painting :initform '()
                  :documentation "The last answer of PAINTED-BY-STREAM-METHODS-P, followed
by the lists that it depends on."))
  (:default-initargs :display-time t :size-rule :stream)
  (:documentation
   "This class implements a pane that supports the CLIM graphics,
    extended input and output, and output recording protocols."))

(defmethod stream-drawing-p :around ((pane clim-stream-pane))
  (and (not (pane-awaits-layout-p pane))
       (call-next-method)))

(defmethod note-sheet-grafted :around ((pane clim-stream-pane))
  (if (pane-awaits-layout-p pane)
      (let ((cursor (stream-text-cursor pane)))
        (letf (((cursor-position cursor) (cursor-position cursor))
               ((cursor-offset cursor) (cursor-offset cursor))
               ((cursor-extent cursor) (cursor-extent cursor))
               ((cursor-line-size cursor) (cursor-line-size cursor))
               ((cursor-line-texts cursor) (cursor-line-texts cursor))
               ((cursor-first-baseline cursor) (cursor-first-baseline cursor)))
          (call-next-method)))
      (call-next-method)))

(defmethod note-pane-in-new-layout :after ((pane clim-stream-pane))
  (when (eq (pane-display-time pane) t)
    (setf (pane-needs-redisplay pane) t)))

(defmethod initialize-instance :after ((pane clim-stream-pane) &key)
  (let ((style (pane-text-style pane)))
    (multiple-value-call #'set-stream-colors pane (pane-colors pane))
    (setf (slot-value pane 'text-style) style
          (stream-own-text-style pane) style)))

(defun set-stream-colors (pane foreground background &rest source)
  "Let the media that record the output of PANE follow these colors. Return them as a list."
  (declare (ignore source))
  (let ((colors (stream-own-colors pane)))
    (cond ((and colors
                (eq foreground (first colors))
                (eq background (second colors)))
           colors)
          (t
           (setf (slot-value pane 'foreground) foreground
                 (slot-value pane 'background) background
                 (stream-own-colors pane) (list foreground background))))))

(defmethod pane-default-colors ((pane clim-stream-pane))
  (values +black+ +white+))

(defmethod make-context-medium ((pane clim-stream-pane))
  (let ((medium (call-next-method)))
    (let ((colors (multiple-value-call #'set-stream-colors pane (pane-colors pane))))
      (setf (medium-foreground medium) (first colors)
            (medium-background medium) (second colors)
            (followed-colors medium) colors))
    medium))

(defmethod adopt-colors ((pane clim-stream-pane) foreground background)
  (set-stream-colors pane foreground background)
  (when-let ((medium (%sheet-medium pane)))
    (setf (medium-foreground medium) foreground
          (medium-background medium) background)))

(defvar *stream-text-style-lock* (make-lock "text styles of stream panes"))

(defmethod adopt-text-style ((pane clim-stream-pane) text-style)
  (with-lock-held (*stream-text-style-lock*)
    (let ((old-style (stream-own-text-style pane))
          (medium (%sheet-medium pane)))
      (setf (stream-own-text-style pane) text-style)
      (when (eq old-style (graphics-state-text-style pane))
        (setf (graphics-state-text-style pane) text-style))
      (when (and medium (eq old-style (medium-text-style medium)))
        (setf (medium-text-style medium) text-style)))))

(defmethod (setf stream-output-history) :around (history (pane clim-stream-pane))
  (let ((old-history (stream-output-history pane)))
    (multiple-value-prog1 (call-next-method)
      (unless (eq history old-history)
        (note-pane-contents-changed pane)))))

(defun scroll-to-origin (pane)
  "Scroll PANE to 0 0, also while its output is only recorded."
  (with-output-recording-options (pane :draw t)
    (scroll-extent pane 0 0)))

(defun recorded-updating-record (pane)
  "The top level updating output record of PANE, unless it was cleared or erased."
  (when-let ((record (updating-record pane)))
    (when (output-record-ancestor-p (stream-output-history pane) record)
      record)))

(defun methods-of-classes-p (function arguments classes)
  "Whether no method of FUNCTION for ARGUMENTS is for a subclass of one of CLASSES."
  (every (lambda (method)
           (every (lambda (class specializer)
                    (and (typep specializer 'class)
                         (subtypep class specializer)))
                  classes (c2mop:method-specializers method)))
         (compute-applicable-methods function arguments)))

(defun displayed-by-nothing-p (frame pane)
  "Whether PANE has no display function and no method of the program displays it."
  (and (typep pane 'clim-stream-pane)
       (null (pane-display-function pane))
       (methods-of-classes-p #'redisplay-frame-pane (list frame pane)
                             '(application-frame clim-stream-pane))))

(defmethod redisplay-frame-pane
    ((frame application-frame) (pane clim-stream-pane) &key force-p)
  ;; The stream cursor should be reset when the pane is cleared (not here).
  (let ((incremental-redisplay (pane-incremental-redisplay pane)))
    (cond ((or (not incremental-redisplay) (displayed-by-nothing-p frame pane))
           (invoke-display-function frame pane))
          ((or (null (recorded-updating-record pane)) force-p)
           (window-clear pane)
           (scroll-to-origin pane)
           (setf (updating-record pane)
                 (updating-output (pane :unique-id 'top-level)
                   (invoke-display-function frame pane))))
          ;; Implements the extension to the :incremental-redisplay
          ;; pane argument found in the Franz User Guide.
          (t (let ((record (updating-record pane)))
               (if (consp incremental-redisplay)
                   (apply #'redisplay record pane incremental-redisplay)
                   (redisplay record pane))) ))))

(defmethod scroll-quantum ((sheet clim-stream-pane))
  (stream-line-height sheet))

(defun visible-cursor-regions (pane)
  "The places in view where the history of PANE has a cursor that is on."
  (let ((view (or (pane-viewport-region pane) (sheet-region pane)))
        (regions '()))
    (labels ((visit (record)
               (if (typep record 'standard-displayed-output-record)
                   (let ((ink (displayed-output-record-ink record)))
                     (when (and (typep ink 'cursor-ink)
                                (eq (cursor-visibility (cursor-ink-cursor ink)) :on))
                       (push (bounding-rectangle record) regions)))
                   (map-over-output-records-overlapping-region #'visit record view))))
      (with-stream-history-locked (pane :visible-cursor-regions)
        (visit (stream-output-history pane))))
    regions))

;;; What was drawn without being recorded is lost where the pane is repainted.
(defmethod note-input-focus-changed :after ((pane clim-stream-pane) state)
  (declare (ignore state))
  (when (sheet-grafted-p pane)
    (dolist (region (visible-cursor-regions pane))
      (dispatch-repaint pane region))))

(defmethod handle-event ((sheet clim-stream-pane)
                         (event window-manager-focus-event))
  (when-let ((port (port sheet)))
    (setf (port-keyboard-input-focus port) sheet)))

;;; This method is defined to prevent the sheet scrolling defined for the
;;; mouse-wheel-scroll-mixin when the event activates a command. In other
;;; words, we scroll the clim-stream-pane only when scrolling does not match
;;; the current input context. -- jd 2020-08-29
(defmethod handle-event ((sheet clim-stream-pane) (event pointer-scroll-event))
  (unless (find-innermost-applicable-presentation
           *input-context*
           sheet
           (pointer-event-x event)
           (pointer-event-y event)
           :frame (pane-frame sheet)
           :event event)
    (call-next-method)))

(defmethod handle-event :before
    ((sheet clim-stream-pane) (event window-ime-preedit-event))
  (when-let ((port (port sheet)))
    (when (and (not (emptyp (ime-text event)))
               (not (ime-composing-p port)))
      (setf (ime-composing-p port) t))))

(defmethod handle-event :after
    ((sheet clim-stream-pane) (event window-ime-preedit-event))
  (prog1 (stream-append-gesture sheet event)
    (when-let (port (port sheet))
      (when (emptyp (ime-text event))
        (setf (ime-composing-p port) nil)))))

(defmethod handle-event :after
    ((sheet clim-stream-pane) (event window-ime-commit-event))
  (stream-append-gesture sheet event))

(defmethod interactive-stream-p ((stream clim-stream-pane))
  t)

(defun invoke-display-function (frame pane)
  (when-let ((display-function (pane-display-function pane)))
    (if (consp display-function)
        (apply (car display-function)
               frame pane (cdr display-function))
        (funcall display-function frame pane))
    (force-output pane)))

(defmethod spacing-value-to-device-units ((pane extended-output-stream) x)
  (etypecase x
    (real x)
    (cons (destructuring-bind (value type) x
            (ecase type
              (:pixel     value)
              (:point     (* value (graft-pixels-per-inch (graft pane)) 1/72))
              (:mm        (* value (graft-pixels-per-millimeter (graft pane))))
              (:character (* value (stream-character-width pane #\m)))
              (:line      (* value (stream-line-height pane))))))))

;;; A pane in a viewport is as large as its output. Any other pane depends on its output
;;; only in the options that are :COMPUTE.
(defmethod compose-space ((pane clim-stream-pane) &key (width 100) (height 100))
  (with-bounding-rectangle* (min-x min-y max-x max-y) (stream-output-history pane)
    (let ((extent-x (max max-x (- max-x min-x)))
          (extent-y (max max-y (- max-y min-y))))
      (flet ((scrolled (extent default)
               (let ((size (max extent default)))
                 (values size (clamp extent 0 size) +fill+)))
             (placed (extent preferred min max)
               (let ((size (if (plusp extent) extent 100)))
                 (values (if (eq preferred :compute) size 100)
                         (if (eq min :compute) size 0)
                         (if (eq max :compute) size +fill+)))))
        (multiple-value-bind (width min-width max-width)
            (if (pane-viewport pane)
                (scrolled extent-x width)
                (placed extent-x (pane-user-width pane)
                        (pane-user-min-width pane) (pane-user-max-width pane)))
          (multiple-value-bind (height min-height max-height)
              (if (pane-viewport pane)
                  (scrolled extent-y height)
                  (placed extent-y (pane-user-height pane)
                          (pane-user-min-height pane) (pane-user-max-height pane)))
            (make-space-requirement
             :width width :min-width min-width :max-width max-width
             :height height :min-height min-height :max-height max-height)))))))

(defmethod pane-size-awaits-output-p ((pane clim-stream-pane))
  (and (member :compute (list (pane-user-width pane) (pane-user-min-width pane)
                              (pane-user-max-width pane) (pane-user-height pane)
                              (pane-user-min-height pane) (pane-user-max-height pane)))
       (null (pane-viewport pane))
       (zerop (output-record-count (stream-output-history pane)))
       (values (pane-needs-redisplay pane))))

(defmethod output-changes-space-p ((pane clim-stream-pane))
  (let ((space (pane-space-requirement pane)))
    (or (null space)
        (pane-viewport pane)
        (progn
          (setf (pane-space-requirement pane) nil)
          (not (equal (multiple-value-list (space-requirement-components space))
                      (multiple-value-list
                       (space-requirement-components (compose-space pane)))))))))

(defmethod resize-sheet ((pane clim-stream-pane) width height)
  (multiple-value-bind (w h)
      (untransform-distance (sheet-native-transformation pane) width height)
    (with-bounding-rectangle* (min-x min-y) (stream-output-history pane)
      (let* ((x0 (clamp min-x (- w) 0))
             (y0 (clamp min-y (- h) 0)))
        (setf (sheet-region pane)
              (make-rectangle* x0 y0 (+ x0 w) (+ y0 h)))))))

(defun drawn-by-stream-methods-p (pane function)
  "Whether no subclass of CLIM-STREAM-PANE has its own method of FUNCTION for PANE."
  (methods-of-classes-p function (list pane +everywhere+) '(clim-stream-pane)))

(defun painted-by-stream-methods-p (pane)
  "Whether no subclass of CLIM-STREAM-PANE paints PANE in its own way. The answer is kept: a method
or a class that is defined again makes new lists and never changes the old ones."
  (let ((lists (list (c2mop:generic-function-methods #'handle-repaint)
                     (c2mop:generic-function-methods #'repaint-sheet)
                     (c2mop:class-precedence-list (class-of pane))))
        (kept (slot-value pane 'kept-painting)))
    (if (and kept (every #'eq lists (rest kept)))
        (first kept)
        (let ((answer (and (drawn-by-stream-methods-p pane #'handle-repaint)
                           (drawn-by-stream-methods-p pane #'repaint-sheet))))
          (setf (slot-value pane 'kept-painting) (cons answer lists))
          answer))))

(defmethod growth-keeps-pixels-p ((pane clim-stream-pane))
  (and (null (sheet-children pane))
       (painted-by-stream-methods-p pane)))

(defmethod move-keeps-pixels-p ((pane clim-stream-pane))
  (and (growth-keeps-pixels-p pane)
       (not (typep pane 'sheet-mute-repainting-mixin))))

(defmethod move-keeps-pixels-p ((pane spacing-pane))
  (every (lambda (child)
           (and (not (sheet-direct-mirror child))
                (move-keeps-pixels-p child)))
         (sheet-children pane)))

(defmethod window-clear ((pane clim-stream-pane))
  (stream-clear-output-history pane)
  (scroll-extent pane 0 0)
  (change-space-requirements pane)
  (window-refresh pane))

(defmethod window-refresh ((pane clim-stream-pane))
  (dispatch-repaint pane +everywhere+))

(defmethod window-viewport ((pane sheet))
  (pane-viewport-region pane))

(defmethod window-erase-viewport ((pane clim-stream-pane))
  (when (stream-drawing-p pane)
    (with-window-history (pane)
      (with-output-recording-options (pane :record nil)
        (with-sheet-medium (medium pane)
          (letf (((medium-transformation medium) +identity-transformation+)
                 ((medium-clipping-region medium) +everywhere+))
            (with-bounding-rectangle* (x1 y1 x2 y2) (window-viewport pane)
              (draw-rectangle* medium x1 y1 x2 y2 :ink (pane-background pane)))))))))

(defmethod window-viewport-position ((pane clim-stream-pane))
  (if (pane-viewport pane)
      (bounding-rectangle-position (pane-viewport-region pane))
      (values 0 0)))

(defmethod* (setf window-viewport-position) (x y (pane clim-stream-pane))
  (scroll-extent pane x y)
  (values x y))

(defmethod redisplay-frame-pane ((frame application-frame)
                                 (pane symbol)
                                 &key force-p)
  (when-let ((actual-pane (get-frame-pane frame pane)))
    (redisplay-frame-pane frame actual-pane :force-p force-p)))

;;; INTERACTOR PANES

(defclass interactor-pane (clim-stream-pane)
  ((last-prompt :initform nil :accessor interactor-last-prompt-record))
  (:default-initargs :end-of-line-action :wrap
                     :incremental-redisplay t))

;;; KLUDGE: this is a hack to get keyboard focus (click-to-focus)
;;; roughly working for interactor panes.  It's a hack somewhat
;;; analogous to the mouse-wheel / select-and-paste handling in
;;; DISPATCH-EVENT, just in a slightly different place.
(defmethod frame-input-context-button-press-handler :before
    ((frame application-frame) (stream interactor-pane) button-press-event)
  (unless (typep (event-type button-press-event) 'awaited-gesture-type)
    (let ((previous (stream-set-input-focus stream)))
      (when (and previous (typep previous 'gadget))
        (let ((client (gadget-client previous))
              (id (gadget-id previous)))
          (disarmed-callback previous client id))))))

;;; APPLICATION PANES

(defclass application-pane (clim-stream-pane)
  ()
  (:default-initargs :display-time :command-loop))

;;; COMMAND-MENU PANE

(defclass command-menu-pane (clim-stream-pane)
  ()
  (:default-initargs :display-time :command-loop
                     :incremental-redisplay t
                     :display-function 'display-command-menu
                     :size-rule nil
                     :width :compute
                     :max-width +fill+
                     :height :compute
                     :end-of-line-action :allow))

;;; TITLE PANE

(defclass title-pane (clim-stream-pane)
  ((title :initarg :title-string
          :initarg :display-string
          :accessor title-string))
  (:default-initargs :display-time t
                     :title-string "Default Title"
                     :display-function 'display-title
                     :size-rule nil
                     :width :compute
                     :max-width +fill+
                     :height :compute
                     :end-of-line-action :allow))

(defmethod pane-default-text-style ((pane title-pane))
  (make-text-style :serif :bold :very-large))

(defmethod display-title (frame (pane title-pane))
  (declare (ignore frame))
  (let* ((title-string (label-text (title-string pane)))
         (a (text-style-ascent (pane-text-style pane) pane))
         (tw (text-size pane title-string)))
    (with-bounding-rectangle* (x1 y1 x2 nil :center-x cx) (sheet-region pane)
      (multiple-value-bind (tx ty)
          (values (- cx (/ tw 2))
                  (+ y1 2 a))
        (draw-text* pane title-string tx ty)))))

;;; Pointer Documentation Pane

(defparameter *default-pointer-documentation-background* +grey10+)
(defparameter *default-pointer-documentation-foreground* +grey90+)

(defclass pointer-documentation-pane (clim-stream-pane)
  ((documentation-state :accessor pointer-documentation-state :initform nil)
   (cached-blank-area :accessor %pointer-documentation-blank-area :initform nil))
  (:default-initargs
   :display-time nil
   :default-view +pointer-documentation-view+
   :height     '(2 :line)
   :min-height '(2 :line)
   :max-height '(2 :line)
   :text-margins '(:top 0 :bottom 0)
   :end-of-line-action :allow
   :end-of-page-action :allow))

(defmethod pane-default-colors ((pane pointer-documentation-pane))
  (values *default-pointer-documentation-foreground*
          *default-pointer-documentation-background*))

(defmethod pane-default-text-style ((pane pointer-documentation-pane))
  (make-text-style :sans-serif :roman :normal))


;;; Constructors

(defun make-unwrapped-stream-pane
    (type &rest initargs
          &key (display-after-commands nil display-after-commands-p)
          &allow-other-keys)
  (when display-after-commands-p
    (check-type display-after-commands (member nil t :no-clear))
    (when (member :display-time initargs)
      (error "MAKE-CLIM-STREAM-PANE can not be called with both ~
              :DISPLAY-AFTER-COMMANDS and :DISPLAY-TIME keywords.")))
  (apply #'make-pane type (append (alexandria:remove-from-plist
                                   initargs :display-after-commands)
                                  (when display-after-commands-p
                                    (list :display-time
                                          (if (eq display-after-commands t)
                                              :command-loop
                                              display-after-commands))))))

(defun wrap-stream-pane (stream-pane user-space-requirements
                         &key label
                              (label-alignment :top)
                              (scroll-bar :vertical)
                              (scroll-bars scroll-bar)
                              (borders t))
  (wrap-clim-pane stream-pane
                  (list* :size-rule (and (pane-size-rule stream-pane)
                                         (if scroll-bars :scrolled :stream))
                         user-space-requirements)
                  :label label :label-alignment label-alignment
                  :scroll-bars scroll-bars :borders borders))

(defun make-clim-stream-pane (&rest options &key (type 'clim-stream-pane)
                                                 (label nil)
                                                 (label-alignment :top)
                                                 (scroll-bar :vertical)
                                                 (scroll-bars scroll-bar)
                                                 (borders t)
                                                 display-after-commands
                              &allow-other-keys)
  (declare (ignore label label-alignment display-after-commands))
  (multiple-value-bind (stream-options wrapper-options wrapper-space-options)
      (with-keywords-removed (options (:type :scroll-bar :scroll-bars :borders))
        (separate-clim-pane-initargs
         (list* :scroll-bars scroll-bars :borders borders options)))
    (let ((stream (apply #'make-unwrapped-stream-pane type stream-options)))
      (apply #'wrap-stream-pane stream wrapper-space-options wrapper-options))))

(macrolet
    ((define (name type default-scroll-bar)
       `(defun ,name (&rest options &key (scroll-bar  nil scroll-bar-p)
                                         (scroll-bars nil scroll-bars-p)
                      &allow-other-keys)
          (declare (ignore scroll-bar scroll-bars))
          (apply #'make-clim-stream-pane :type ',type
                 (if (or scroll-bar-p scroll-bars-p)
                     options
                     (list* :scroll-bars ,default-scroll-bar options))))))
  (define make-clim-interactor-pane interactor-pane :vertical)
  (define make-clim-application-pane application-pane t)
  (define make-clim-pointer-documentation-pane pointer-documentation-pane nil)
  (define make-clim-command-menu-pane command-menu-pane t)
  (define make-clim-accept-values-pane accept-values-pane :vertical))
