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
;;;  (c) copyright 2020-2022 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Implementation of the 29.3 Composite and Layout Panes (layout protocol).
;;;

(in-package #:clim-internals)

;;; CLIM Layout Protocol for Dummies
;;;
;;; Here is how I interpret the relevant sections of the specification:
;;;
;;; COMPOSE-SPACE
;;;
;;;   This is called by CLIM, when it wants to find out what the pane
;;;   thinks are its space requirements. The result of COMPOSE-SPACE is
;;;   cached by CLIM.
;;;
;;; ALLOCATE-SPACE
;;;
;;;   This method is called by CLIM when a pane is allocate space. It
;;;   should layout its possible children.
;;;
;;; CHANGE-SPACE-REQUIREMENTS
;;;
;;;   This is called by the application programmer to a) indicate that
;;;   COMPOSE-SPACE may now return something different from previous
;;;   invocations and/or b) to update the user space requirements
;;;   options (the :width, :height etc keywords as upon pane creation).
;;;
;;; NOTE-SPACE-REQUIREMENTS-CHANGED
;;;
;;;   Called by CLIM when the space requirements of a pane have changed.
;;;
;;; LAYOUT-FRAME
;;;
;;;   May be called by both CLIM and the application programmer to "invoke the
;;;   space allocation protocol", that is CLIM calls ALLOCATE-SPACE on the top
;;;   level sheet. This in turn will probably call COMPOSE-SPACE on its
;;;   children and layout then accordingly by calling ALLOCATE-SPACE again.
;;;
;;;   The effect is that ALLOCATE-SPACE propagate down the sheet hierarchy.
;;;
;;; --GB 2003-08-06

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun spacing-value-p (x)
    (or (and (realp x) (>= x 0))
        (and (consp x)
             (realp (car x))
             (consp (cdr x))
             (member (cadr x) '(:point :pixel :mm :character :line :relative))
             (null (cddr x)))
        ;; For clim-stream-pane
        (eq x :compute))))

(deftype spacing-value ()
  ;; just for documentation
  `(satisfies spacing-value-p))


;;; User space requirements
(defclass space-requirement-options-mixin ()
  ((user-width
    :initarg  :width
    :initform nil
    :reader   pane-user-width
    :type     (or null spacing-value))
   (user-min-width
    :initarg :min-width
    :initform nil
    :reader   pane-user-min-width
    :type     (or null spacing-value))
   (user-max-width
    :initarg :max-width
    :initform nil
    :reader   pane-user-max-width
    :type     (or null spacing-value))
   (user-height
    :initarg :height
    :initform nil
    :reader   pane-user-height
    :type     (or null spacing-value))
   (user-min-height
    :initarg :min-height
    :initform nil
    :reader   pane-user-min-height
    :type     (or null spacing-value))
   (user-max-height
    :initarg :max-height
    :initform nil
    :reader   pane-user-max-height
    :type     (or null spacing-value))
   (size-rule
    :initarg :size-rule
    :initform nil
    :reader pane-size-rule
    :type (member nil :stream :scrolled)
    :documentation "What a size that is given without its limits means. NIL: it is also the minimum
and the maximum. :STREAM: it is also the minimum, the maximum stays open. :SCROLLED: both limits stay
those of the pane, which has scroll bars.")
   (x-spacing
    :initarg :x-spacing
    :initform 0
    :reader   pane-x-spacing
    :type     (or null spacing-value))
   (y-spacing
    :initarg :y-spacing
    :initform 0
    :reader   pane-y-spacing
    :type     (or null spacing-value))
   (first-size-options
    :accessor pane-first-size-options
    :documentation "The values that the slots in *SIZE-OPTION-SLOTS* had when the pane was made.")
   (align-x
    :initarg :align-x
    :reader pane-align-x
    :type (member :left :center :right :expand))
   (align-y
    :initarg :align-y
    :reader pane-align-y
    :type (member :top :center :bottom :expand)))
  (:default-initargs
   :align-x :left
   :align-y :top)
  (:documentation
   "Mixin class for panes which offer the standard user space requirements options."))

(defmethod shared-initialize :after ((instance space-requirement-options-mixin)
                                     (slot-names t)
                                     &key
                                       (x-spacing nil x-spacing-p)
                                       (y-spacing nil y-spacing-p)
                                       (spacing nil spacing-p))
  (declare (ignore x-spacing y-spacing))
  (cond ((not spacing-p))
        (x-spacing-p
         (error #1="~@<The initargs ~S and ~S are mutually exclusive~@:>"
                :spacing :x-spacing))
        (y-spacing-p
         (error #1# :spacing :y-spacing))
        (t
         (setf (slot-value instance 'x-spacing) spacing
               (slot-value instance 'y-spacing) spacing))))

(defparameter *size-option-slots*
  '(user-width user-min-width user-max-width user-height user-min-height user-max-height))

(defun note-first-size-options (pane)
  "The sizes that PANE has now are those that it gets again in a new layout."
  (setf (pane-first-size-options pane)
        (mapcar (curry #'slot-value pane) *size-option-slots*)))

(defmethod initialize-instance :after ((pane space-requirement-options-mixin) &key)
  (note-first-size-options pane))

(defgeneric note-pane-in-new-layout (pane)
  (:documentation "Called when the layout of the frame changes and before PANE, which was made for
an earlier layout, gets its place in the new one.")
  (:method (pane)
    (declare (ignore pane))
    nil))

(defmethod note-pane-in-new-layout :after ((pane space-requirement-options-mixin))
  (loop for slot in *size-option-slots*
        for value in (pane-first-size-options pane)
        do (setf (slot-value pane slot) value)))

(defclass standard-space-requirement-options-mixin (space-requirement-options-mixin)
  ())

(defgeneric spacing-value-to-device-units (pane x))

;;; The specification writes (NUMBER :RELATIVE). (:RELATIVE NUMBER) is an older
;;; McCLIM spelling.
(defun relative-size-p (value)
  (typep value '(or (cons real (cons (eql :relative) null))
                    (cons (eql :relative) (cons real null)))))

(defun relative-size-amount (value)
  (find-if #'realp value))

(defun merge-one-option (pane foo user-foo user-min-foo user-max-foo min-foo max-foo)
  (flet ((resolve (value computed default)
           (cond ((eq value :compute) computed)
                 ((null value) default)
                 (t (spacing-value-to-device-units pane value)))))
    (let ((preferred (if (and (eq user-foo :compute)
                              (not (relative-size-p user-max-foo)))
                         (min foo (resolve user-max-foo max-foo +fill+))
                         (resolve user-foo foo foo))))
      (setf user-min-foo (if (relative-size-p user-min-foo)
                             (max 0 (- preferred (relative-size-amount user-min-foo)))
                             (resolve user-min-foo min-foo
                                      (if (and user-foo (not (eq (pane-size-rule pane) :scrolled)))
                                          preferred
                                          0)))
            user-max-foo (if (relative-size-p user-max-foo)
                             (+ preferred (relative-size-amount user-max-foo))
                             (resolve user-max-foo max-foo
                                      (if (and user-foo (null (pane-size-rule pane)))
                                          preferred
                                          +fill+)))
            user-foo preferred)))
  ;; Now we have two space requirements which need to be 'merged'.
  (setf min-foo (clamp user-min-foo min-foo max-foo)
        max-foo (clamp user-max-foo min-foo max-foo)
        foo     (clamp user-foo min-foo max-foo))
  (values foo min-foo max-foo))

(defun merge-user-specified-options (pane sr)
  (check-type pane space-requirement-options-mixin)
  ;; I want proper error checking and in case there is an error we should just
  ;; emit a warning and move on. CLIM should not die from garbage passed in
  ;; here. -- gb 2003-03-14
  (multiple-value-bind (width min-width max-width height min-height max-height)
      (space-requirement-components sr)
    (multiple-value-bind (new-width new-min-width new-max-width)
        (merge-one-option pane
                          width
                          (pane-user-width pane)
                          (pane-user-min-width pane)
                          (pane-user-max-width pane)
                          min-width
                          max-width)
      (multiple-value-bind (new-height new-min-height new-max-height)
          (merge-one-option pane
                            height
                            (pane-user-height pane)
                            (pane-user-min-height pane)
                            (pane-user-max-height pane)
                            min-height
                            max-height)
        (make-space-requirement
         :width      new-width
         :min-width  new-min-width
         :max-width  new-max-width
         :height     new-height
         :min-height new-min-height
         :max-height new-max-height)))))


(defmethod compose-space :around ((pane space-requirement-options-mixin)
                                  &key width height)
  (declare (ignore width height))
  ;; merge user specified options.
  (let ((sr (call-next-method)))
    (unless sr
      (warn "~S has no idea about its space-requirements." pane)
      (setf sr (make-space-requirement :width 100 :height 100)))
    (merge-user-specified-options pane sr)))

(defmethod change-space-requirements :before
    ((pane space-requirement-options-mixin)
     &key
       (width :nochange) (min-width :nochange) (max-width :nochange)
       (height :nochange) (min-height :nochange) (max-height :nochange)
       (align-x :nochange) (align-y :nochange)
       (spacing :nochange) (x-spacing spacing) (y-spacing spacing)
     &allow-other-keys)
  (macrolet ((update (parameter slot-name)
               `(unless (eq ,parameter :nochange)
                  (setf (slot-value pane ',slot-name) ,parameter))))
    (update width user-width)
    (update min-width user-min-width)
    (update max-width user-max-width)
    (update height user-height)
    (update min-height user-min-height)
    (update max-height user-max-height)
    (update align-x align-x)
    (update align-y align-y)
    (update x-spacing x-spacing)
    (update y-spacing y-spacing)))


;;; Layout protocol mixin

(defclass layout-protocol-mixin ()
  ((space-requirement
    :accessor pane-space-requirement
    :initform nil
    :documentation "The cache of the space requirements of the pane. NIL means: need to recompute.") ))

(defmethod note-pane-in-new-layout :after ((pane layout-protocol-mixin))
  (setf (pane-space-requirement pane) nil))

(defvar *sheet-in-layout* nil
  "The top-level sheet for whose panes the current process computes the size or the place.")

(defgeneric call-with-only-layout (sheet size function)
  (:documentation "Call FUNCTION, which lays out SHEET. SIZE is :OWN if it gives SHEET the size
that its contents ask for, and :CURRENT if it uses the size that SHEET has.")
  (:method (sheet size function)
    (declare (ignore sheet size))
    (funcall function)))

(defun %layout-sheet (sheet &optional width height)
  (flet ((lay-out (width height)
           (let ((region (sheet-region sheet)))
             (resize-sheet sheet width height)
             ;; A change of the region has allocated the space already.
             (when (region-equal region (sheet-region sheet))
               (allocate-space sheet width height)))))
    (if (or width height)
        (lay-out width height)
        (call-with-only-layout
         sheet :own
         (lambda ()
           (let ((space (let ((*sheet-in-layout* sheet))
                          (compose-space sheet))))
             ;; A window has whole pixels. With a fraction, the window system would report
             ;; another size, and the panes would be laid out again.
             (lay-out (ceiling (space-requirement-width space))
                      (ceiling (space-requirement-height space)))))))))

(defun forget-space-requirements (sheet)
  (map-over-sheets (lambda (sheet)
                     (when (typep sheet 'layout-protocol-mixin)
                       (setf (pane-space-requirement sheet) nil)))
                   sheet))

;;; Composite panes call LAYOUT-CHILD and not MOVE-AND-RESIZE-SHEET or
;;; RESIZE-SHEET, which do not allocate space if the child keeps its region.
(defun layout-child (child align-x align-y x y width height)
  "Allocates space to a child of a pane.
   x, y, width, height designate the area of available space.
   align-x, align-y name the desired child alignment.
   If the child does not have enough strechability to cover all of the
   given area, it is aligned within that area according to the given
   options.

   As a special option we allow align-x or align-y be :expand, which
   means that the child wouldn't be aligned in that direction but its
   size would be forced."
  (let* ((region       (sheet-region child))
         (sr           (compose-space child))
         ;; The child's dimension is clamped within its min/max space requirement
         (child-width  (if (eql :expand align-x)
                           (max 0 width)
                           (clamp width
                                  (space-requirement-min-width sr)
                                  (space-requirement-max-width sr))))
         (child-height (if (eql :expand align-y)
                           (max 0 height)
                           (clamp height
                                  (space-requirement-min-height sr)
                                  (space-requirement-max-height sr))))
         ;; Align the child within the available area
         (child-x      (ecase align-x
                         ((:left)   x)
                         ((:center) (+ x (/ (- width child-width) 2)))
                         ((:right)  (+ x (- width child-width)))
                         ((:expand)  x) ))
         (child-y      (ecase align-y
                         ((:top)    y)
                         ((:center) (+ y (/ (- height child-height) 2)))
                         ((:bottom) (+ y (- height child-height)))
                         ((:expand)  y) )))
    (move-and-resize-sheet child child-x child-y child-width child-height)
    ;; A change of the region has allocated the space already.
    (when (region-equal region (sheet-region child))
      (allocate-space child child-width child-height))))

;;; Note

;;; This is how I read the relevant section of the specification:
;;;
;;; - space is only allocated / composed when the space allocation
;;;   protocol is invoked, that is when layout-frame is called.
;;;
;;; - CHANGE-SPACE-REQUIREMENTS is only for
;;;   . reparsing the user space options
;;;   . flushing the space requirement cache of that pane.
;;;
;;; - when within CHANGING-SPACE-REQUIREMENTS, the method for
;;;   CHANGING-SPACE-REQUIREMENTS on the top level sheet should not
;;;   invoke the layout protocol but remember that the SR of the frame
;;;   LAYOUT-FRAME then is then called when leaving
;;;   CHANGING-SPACE-REQUIREMENTS.
;;;
;;; --GB 2003-03-16

(defmethod compose-space :around ((pane layout-protocol-mixin) &key width height)
  (declare (ignore width height))
  (or (pane-space-requirement pane)
      (setf (pane-space-requirement pane)
            (call-next-method))))


;;; Note that i.e VRACK-PANE is not a subclass of the LAYOUT-PROTOCOL-MIXIN.

(defmethod note-sheet-region-changed :after ((sheet pane)
                                             &key &allow-other-keys)
  (multiple-value-bind (ws hs) (bounding-rectangle-size sheet)
    (allocate-space sheet ws hs)))

(defmethod compose-space ((pane pane) &key (width 100) (height 100))
  (make-space-requirement :width width :height height))

(defmethod allocate-space ((pane pane) width height)
  (declare (ignore width height))
  (values))


;;; Changing space requirements

;;; Here is what we do:
;;;
;;; change-space-requirements (pane) :=
;;;   clear space requirements cache
;;;   call note-space-requirements-changed
;;;
;;; This is split into :before, primary and :after method to allow for
;;; easy overriding of change-space-requirements without needing to
;;; know the details of the space requirement cache and the
;;; note-space-requirements-changed notifications.
;;;
;;; If :resize-frame t the calls to change-space-requirements travel
;;; all the way up to the top-level-sheet-pane which then invokes the
;;; layout protocol calling layout-frame.
;;;
;;; In case this happens within changing-space-requirements layout
;;; frame is not called but simply recorded and then called when
;;; changing-space-requirements is left.

;;; FIXME this implementation is wrong. The specification does not spell this
;;; out, but the macro CHANGING-SPACE-REQUIREMENTS should batch changed specs
;;; for the current frame and not for all frames in the dynamic context.

(defvar *changing-space-requirements* nil
  "Bound to non-NIL while within the execution of CHANGING-SPACE-REQUIREMENTS.")

(defvar *changed-space-requirements* nil
  "A list of (FRAMES . PANES) tuples recording frames and panes which changed
during the current execution of CHANGING-SPACE-REQUIREMENTS.")

(defmethod change-space-requirements :before ((pane layout-protocol-mixin)
                                              &rest space-req-keys
                                              &key resize-frame &allow-other-keys)
  (declare (ignore resize-frame space-req-keys))
  ;; Clear the cached value
  (setf (pane-space-requirement pane) nil))

(defmethod change-space-requirements ((pane layout-protocol-mixin)
                                      &key resize-frame &allow-other-keys)
  (declare (ignore resize-frame))
  ;; do nothing here
  nil)

(defmethod change-space-requirements :after ((pane layout-protocol-mixin)
                                             &key resize-frame &allow-other-keys)
  (when-let ((parent (sheet-parent pane)))
    (if resize-frame
        ;; From Spec 29.3.4: "If resize-frame is true, then
        ;; layout-frame will be invoked on the frame". Here instead of
        ;; call directly LAYOUT-FRAME, we call
        ;; CHANGE-SPACE-REQUIREMENTS on the parent and it travels all
        ;; the way up to the top-level-sheet-pane which then invokes
        ;; the layout protocol calling LAYOUT-FRAME. The rationale of
        ;; this is:
        ;; 1. we can't call (LAYOUT-FRAME (PANE-FRAME pane)) on a
        ;;   menu because with the actual implementation of menu it
        ;;   will layout the main application and not the menu frame.
        ;; 2. we automatically clear the cached values of
        ;;    space-requirements for the involved panes.
        ;; -- admich 2020-08-11
        (if (top-level-sheet-pane-p pane)
            (note-space-requirements-changed parent pane)
            (change-space-requirements parent :resize-frame t))
        (note-space-requirements-changed parent pane))))

(defmethod note-space-requirements-changed (pane client)
  "Just a no-op fallback method."
  (declare (ignore pane client))
  nil)

(defun note-pane-contents-changed (pane)
  "Give PANE the space that its contents ask for now, if there is any, and paint it."
  (change-space-requirements pane)
  (when (sheet-grafted-p pane)
    (dispatch-repaint pane +everywhere+)))

;;; CHANGING-SPACE-REQUIREMENTS macro

;;; KLUDGE CHANGING-SPACE-REQUIREMENTS implementation is not correct -- the
;;; macro should work on the current application frame and not on all frames in
;;; the dynamic context. I'm already sidetracked by this, so I'm adding this
;;; kludge and leave that as is. -- jd 2025-01-29
(defmethod invoke-with-output-to-drawing-stream :around (continuation port destination &rest args)
  (declare (ignore continuation port destination args))
  (let ((*changing-space-requirements* nil))
    (declare (special *changing-space-requirements*))
    (call-next-method)))

(defmacro changing-space-requirements ((&key resize-frame layout) &body body)
  `(invoke-with-changing-space-requirements
    (lambda () ,@body) :resize-frame ,resize-frame :layout ,layout))

;;; Invalidates space requirements up to the top-level sheet forcing them to
;;; be recomputed when the frame is laid out.
(defun invalidate-space-requirements (pane)
  (loop for sheet = pane then (sheet-parent sheet)
        while (panep sheet)
        do (setf (pane-space-requirement sheet) nil)))

(defmethod change-space-requirements :around
    ((pane layout-protocol-mixin) &rest space-req-keys
     &key resize-frame &allow-other-keys)
  (if *changing-space-requirements*
      (let ((frame (pane-frame pane)))
        ;; FIXME we should not eagerly invalidate all requirements when
        ;; RESIZE-FRAME is NIL, but this requires some deeper changes to
        ;; NOTE-SPACE-REQUIREMENTS-CHANGED, ALLOCATE-SPACE etc; so we retain
        ;; the old behavior for now. -- jd 2022-05-27
        (invalidate-space-requirements pane)
        (if (or resize-frame (frame-resize-frame frame))
            (pushnew frame (car *changed-space-requirements*))
            (pushnew pane  (cdr *changed-space-requirements*)))
        ;; The end of the batch lays out the frame, so that here the pane only
        ;; takes the new values.
        (unless (top-level-sheet-pane-p pane)
          (apply #'call-next-method pane :resize-frame nil space-req-keys)))
      (call-next-method)))

(defmethod note-space-requirements-changed :around (sheet pane)
  (declare (ignore sheet pane))
  (unless *changing-space-requirements*
    (call-next-method)))

(defvar *top-level-sheets-to-layout* nil
  "While a batch notifies the parents of the changed panes, a list whose first
element is the list of the top-level sheets that the notifications reached.")

(defun invoke-with-changing-space-requirements
    (continuation &key resize-frame layout)
  (when *changing-space-requirements*
    (return-from invoke-with-changing-space-requirements
      (funcall continuation)))
  (let ((*changed-space-requirements* (cons nil nil)))
    (multiple-value-prog1 (let ((*changing-space-requirements* t))
                            (funcall continuation))
      (let ((frames (car *changed-space-requirements*))
            (panes (cdr *changed-space-requirements*))
            (resized-frames '())
            (kept-frames '())
            (top-level-sheets (list '())))
        (dolist (frame frames)
          (when (port frame)
            (layout-frame frame)))
        (dolist (pane panes)
          (when (sheet-grafted-p pane)
            (let ((frame (pane-frame pane)))
              (unless (or (member frame frames)
                          (some (lambda (p)
                                  (and (not (eq p pane))
                                       (sheet-ancestor-p pane p)))
                                panes))
                (cond
                  (resize-frame
                   (pushnew frame resized-frames))
                  (layout
                   (pushnew frame kept-frames))
                  (t
                   (let ((*top-level-sheets-to-layout* top-level-sheets))
                     (note-space-requirements-changed (sheet-parent pane) pane))))))))
        (mapc #'layout-frame resized-frames)
        (dolist (frame kept-frames)
          (multiple-value-call #'layout-frame
            frame (bounding-rectangle-size (frame-top-level-sheet frame))))
        (mapc #'change-space-requirements (first top-level-sheets))))))
