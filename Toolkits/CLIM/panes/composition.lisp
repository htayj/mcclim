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
;;;  (c) copyright 2020 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Implementation of the 29.3 Composite and Layout Panes (panes).
;;;

(in-package #:clim-internals)

;;;
;;; Ambiguities and Obmissions
;;;
;;;
;;; This is a scratch pad, were we can document, what the spec doesn't
;;; tells us about CLIM. Reason: While coding, one sees were the spec
;;; is vague or wrong; later when the task to update the spec is due,
;;; things might be forgotten. --GB
;;;

;;;
;;; - Default of :equalize-width / :equalize-height is T
;;;
;;; - LAYOUT-PANE is mentioned in the spec's example, but not in the
;;;   text.
;;;
;;; - Behaviour of :align-x and :align-y applies to the pane content
;;;
;;; - BORDER-PANE is not in the spec and just a different name of
;;;   OUTLINED-PANE, where is it from? --GB
;;;
;;; - RAISED-PANE, where form? --GB
;;;
;;; - In XBOX-PANE: I would like to also allow for (1 <pane>) being a
;;;   proportional content.

;;; TODO
;;;
;;; - VBOX/HBOX/VRACK/HRACK:
;;;   . should align its children
;;;     Q: Should we cope with proportional content differently?
;;;   . test units for spacing and fixed width
;;;     Q: When to resolve?
;;;   . adopt/disown/enable/disable
;;;
;;; - TABLE-PANE
;;;   . test units
;;;   . adopt/disown/enable/disable
;;;   . allow for partially filled rows/cols?
;;;
;;; - GRID-PANE
;;;   . align children
;;;   . test units
;;;   . adopt/disown/enable/disable
;;;
;;; - SPACING-PANE
;;;   . align child
;;;     Or: expand them as we did?
;;;   . adopt/disown/enable/disable
;;;
;;; - RESTRAINING-PANE
;;;   . ???
;;;
;;; - LABEL-PANE
;;;   . test units
;;;   . adopt/disown/enable/disable
;;;   . expand child? leave it?
;;;
;;; - SCROLLER-PANE
;;;   . much!
;;;
;;; - we still need to think about what should happen when children
;;;   get disabled or adopted or disowned.
;;;
;;; - adjust class names.
;;;
;;; - advertise layout-child et al
;;;
;;; - reuse single-child-composite-pane
;;;
;;; - MAKE-SPACE-REQUIREMENT right?
;;;   . default arguments in the spec are different
;;;   . DUIM's default for maxima is not +fill+ but the dimension
;;;
;;; - what are the appropriate default values for align?
;;;

;;; - for layout purposes the list of children should be considered in
;;;   reverse: The first element of children should come last.

;;;--GB 2002-02-27


;;;
;;; Utilities
;;;

(defun snap-viewport (view-min view-max object-min object-max)
  "Returns a new value of view-min so object fits in a viewport"
  (unless (<= object-max view-max)
    (let ((delta (- object-max view-max)))
      (incf view-min delta)
      (incf view-max delta)))
  (unless (<= view-min object-min)
    (let ((delta (- object-min view-min)))
      (incf view-min delta)))
  view-min)

;; Since, I hate to duplicate code for HBOX and VBOX, I define this
;; evil macro:

(defmacro dada ((&rest substs) &body body)
  "This is an evil macro."
  (setf substs (sort substs #'> :key (lambda (s)
                                       (length (symbol-name (first s))))))
  `(progn
     ,@(loop for k from 1 below (length (first substs))
             collect
             (labels ((subst-one (new old sym)
                        (if-let ((p (search (symbol-name old) (symbol-name sym))))
                          (let ((pack (if (eq (symbol-package sym)
                                              (find-package :keyword))
                                          (symbol-package sym)
                                          *package*)))
                            (intern (concatenate
                                     'string
                                     (subseq (symbol-name sym) 0 p)
                                     (symbol-name new)
                                     (subseq (symbol-name sym)
                                             (+ p (length (symbol-name old)))))
                                    pack))
                          sym))
                      (walk (x)
                        (cond ((symbolp x)
                               (dolist (subst substs)
                                 (setf x (subst-one (elt subst k) (first subst) x)))
                               x)
                              ((atom x) x)
                              ((consp x)
                               (cons (walk (car x)) (walk (cdr x)))))))
               `(locally
                    ,@(walk body))))))

;;;;
;;;; Composite Panes
;;;;

(defclass basic-composite-pane (basic-pane)
  ()
  (:documentation "protocol class"))

;; When a basic-composite-pane receives the note-space-requirements-changed
;; from one of its children, the normal behaviour is to change its
;; space-requirements. For the moment exception are restraining-pane
;; and viewport-pane. -- admich 2020-08-11
(defmethod note-space-requirements-changed ((pane basic-composite-pane) client)
  (declare (ignore client))
  (change-space-requirements pane))

(defmethod spacing-value-to-device-units ((pane basic-composite-pane) x)
  (if (and (consp x) (member (second x) '(:character :line)))
      (loop for sheet in (sheet-children pane)
            maximize (spacing-value-to-device-units sheet x))
      (call-next-method)))

(defmethod spacing-value-to-device-units ((pane basic-pane) x)
  (etypecase x
    (real x)
    (cons (destructuring-bind (value type) x
            (ecase type
              (:pixel     value)
              (:point     (* value (graft-pixels-per-inch (graft pane)) 1/72))
              (:mm        (* value (graft-pixels-per-millimeter (graft pane))))
              (:character 0)
              (:line      0))))))

;;; MULTIPLE-CHILD-COMPOSITE PANE

(defclass multiple-child-composite-pane (sheet-multiple-child-mixin basic-composite-pane) ())

;;; Classes to build on, as in other CLIMs.

(defclass composite-pane (multiple-child-composite-pane) ())

(defclass leaf-pane (sheet-permanently-enabled-mixin basic-pane) ())

;;; SINGLE-CHILD-COMPOSITE PANE

(defclass single-child-composite-pane (sheet-single-child-mixin basic-composite-pane) ())


(defmethod initialize-instance :after ((pane single-child-composite-pane)
                                       &rest args
                                       &key contents
                                       &allow-other-keys)
  (declare (ignore args))
  (when contents
    (when (cdr contents)
      (error 'sheet-supports-only-one-child :sheet pane))
    (sheet-adopt-child pane (first contents))))

(defmethod compose-space ((pane single-child-composite-pane)
                          &rest args &key width height)
  (declare (ignore width height))
  (if-let ((child (sheet-child pane)))
    (apply #'compose-space child args)
    (call-next-method)))

(defmethod allocate-space ((pane single-child-composite-pane) width height)
  (when-let ((child (sheet-child pane)))
    (%layout-sheet child width height)))

;;; TOP-LEVEL-SHEET

(defclass top-level-sheet-pane
    (mirrored-sheet-mixin top-level-sheet-mixin single-child-composite-pane)
  ((unconfirmed-visibility-changes
    :initform 0
    :accessor unconfirmed-visibility-changes
    :documentation "How many times the sheet was enabled or disabled by the
application since the last such change that a map or unmap event confirmed.")
   (layout-lock
    :initform (clim-sys:make-lock "layout")
    :reader layout-lock)
   (layout-process
    :initform nil
    :accessor layout-process
    :documentation "The process that lays out the contents, or NIL.")
   (asked-layout
    :initform nil
    :type (member nil :own :current)
    :accessor asked-layout
    :documentation "What was asked for in the meantime. See CALL-WITH-ONLY-LAYOUT.")
   (layout-asked-by-other
    :initform nil
    :accessor layout-asked-by-other
    :documentation "Whether a process asked that does not run the layout.")
   (reported-size
    :initform nil
    :accessor reported-size
    :documentation "The width and the height that the window had by the last report.")
   (wider-limits-p
    :initform nil
    :accessor wider-limits-p
    :documentation "Whether the window manager was told limits that hold for REPORTED-SIZE too.")
   (told-limits
    :initform nil
    :accessor told-limits
    :documentation "The limits that the window manager was told last."))
  (:documentation "For the first pane in the layout."))

(defmethod distribute-event :before ((port basic-port) (event window-configuration-event))
  (let ((sheet (event-sheet event)))
    (when (typep sheet 'top-level-sheet-pane)
      (setf (reported-size sheet)
            (multiple-value-list (bounding-rectangle-size (window-event-native-region event)))))))

(defmethod handle-event :after ((sheet top-level-sheet-pane) (event window-configuration-event))
  (when (and (wider-limits-p sheet) (sheet-direct-mirror sheet))
    (note-size-limits-changed (port sheet) sheet)))

(defun top-level-sheet-pane-p (pane)
  (typep pane 'top-level-sheet-pane))

;;; A layout repaints the panes that it moves, which takes the locks of their output
;;; histories, and the process that asks for a layout may hold one of these. So nobody waits
;;; for a layout. Who asks for one while another one runs only leaves a note, and the
;;; process that runs it goes on until there is none. LAYOUT-LOCK is held only to read and
;;; set the slots.

(defparameter *most-layouts-within-layouts* 20
  "How often a layout is repeated only because it asked for that itself.")

(defmethod call-with-only-layout ((sheet top-level-sheet-pane) size function)
  (let ((process (clim-sys:current-process))
        (repeats 0)
        (endless nil))
    (labels ((leave-note (size)
               (when (or (eq size :own) (null (asked-layout sheet)))
                 (setf (asked-layout sheet) size)))
             (start ()
               (clim-sys:with-lock-held ((layout-lock sheet))
                 (cond ((null (layout-process sheet))
                        (setf (layout-process sheet) process)
                        :first)
                       ((and (eq process (layout-process sheet))
                             (not (eq sheet *sheet-in-layout*)))
                        :within)
                       (t
                        (leave-note size)
                        (unless (eq process (layout-process sheet))
                          (setf (layout-asked-by-other sheet) t))
                        :noted))))
             (next ()
               (clim-sys:with-lock-held ((layout-lock sheet))
                 (if (shiftf (layout-asked-by-other sheet) nil)
                     (setf repeats 0)
                     (incf repeats))
                 (let ((size (shiftf (asked-layout sheet) nil)))
                   (cond ((null size)
                          (setf (layout-process sheet) nil))
                         ((< *most-layouts-within-layouts* repeats)
                          (setf endless t
                                (layout-process sheet) nil))
                         (t
                          size)))))
             (stop (size)
               (clim-sys:with-lock-held ((layout-lock sheet))
                 (leave-note size)
                 (setf (layout-process sheet) nil)))
             (repeat (size)
               (forget-space-requirements sheet)
               (if (eq size :own)
                   (%layout-sheet sheet)
                   (multiple-value-call #'allocate-space
                     sheet (bounding-rectangle-size sheet)))))
      (ecase (start)
        (:noted)
        (:within (funcall function))
        (:first
         (let ((running size))
           (unwind-protect
                (progn
                  (funcall function)
                  (loop while (setf running (next))
                        do (repeat running)))
             ;; The next layout makes up for one that ends with a throw.
             (when running
               (stop running)))
           (when endless
             (warn "Each layout of ~S asks for another one. The last request is ignored."
                   sheet)))))
      nil)))

(defmethod allocate-space :around ((sheet top-level-sheet-pane) width height)
  (declare (ignore width height))
  (call-with-only-layout sheet :current
                         (lambda ()
                           (let ((*sheet-in-layout* sheet))
                             (call-next-method)))))

(defmethod change-space-requirements ((pane top-level-sheet-pane)
                                      &rest space-req-keys
                                      &key resize-frame &allow-other-keys)
  (declare (ignore space-req-keys))
  (let ((frame (pane-frame pane)))
    (if (or resize-frame (frame-resize-frame frame))
        (layout-frame frame)
        (multiple-value-bind (width height)
            (bounding-rectangle-size pane)
          (layout-frame frame width height)))))

(defmethod change-space-requirements :around ((pane top-level-sheet-pane)
                                              &key &allow-other-keys)
  (if *top-level-sheets-to-layout*
      (pushnew pane (first *top-level-sheets-to-layout*))
      (call-next-method)))

(defgeneric leave-closed-frame (frame)
  (:documentation "End FRAME because the user has closed its window.")
  (:method (frame)
    (frame-exit frame)))

(defmethod handle-event ((pane top-level-sheet-pane)
                         (event window-manager-delete-event))
  (leave-closed-frame (pane-frame (event-sheet event))))

(defmethod handle-event ((pane top-level-sheet-pane)
                         (event window-manager-iconify-event))
  (%set-visibility-from-event pane nil)
  (shrink-frame (pane-frame pane)))

(defmethod handle-event ((pane top-level-sheet-pane)
                         (event window-manager-deiconify-event))
  (%set-visibility-from-event pane t)
  (enable-frame (pane-frame pane)))

(defmethod (setf sheet-enabled-p) :after (enabled-p (sheet top-level-sheet-pane))
  (declare (ignore enabled-p))
  (unless (or (eq sheet *visibility-event-sheet*)
              (null (sheet-direct-mirror sheet)))
    (incf (unconfirmed-visibility-changes sheet))))

(defmethod note-sheet-grafted-internal :after (port (sheet top-level-sheet-pane))
  (declare (ignore port))
  (setf (unconfirmed-visibility-changes sheet) (if (sheet-enabled-p sheet) 1 0)))

(defun %set-visibility-from-event (sheet visible-p)
  (let ((*visibility-event-sheet* sheet))
    (setf (sheet-enabled-p sheet) visible-p)))

;;; A map or unmap event either confirms an earlier change made by the
;;; application or reports one made by somebody else, for example the window
;;; manager. While changes of the application are unconfirmed, the event says
;;; nothing about the present state of the window. The unconfirmed changes
;;; alternate and the last one is the present value of SHEET-ENABLED-P. An event
;;; that confirms the second one shows that the first one had no effect.
(defun note-mirror-visibility (sheet visible-p)
  (with-accessors ((unconfirmed unconfirmed-visibility-changes)) sheet
    (if (zerop unconfirmed)
        (%set-visibility-from-event sheet visible-p)
        (let ((confirmed (if (eq (oddp unconfirmed)
                                 (eq visible-p (sheet-enabled-p sheet)))
                             1
                             2)))
          (when (<= confirmed unconfirmed)
            (decf unconfirmed confirmed))))))

(defmethod handle-event ((sheet top-level-sheet-pane) (event window-map-event))
  (when (and (sheet-direct-mirror sheet) (not (typep sheet 'unmanaged-sheet-mixin)))
    (note-window-shown (port sheet) sheet))
  (note-mirror-visibility sheet t))

(defmethod handle-event ((sheet top-level-sheet-pane) (event window-unmap-event))
  (note-mirror-visibility sheet nil))

;;; UNMANAGED-TOP-LEVEL-SHEET PANE

(defclass unmanaged-top-level-sheet-pane (unmanaged-sheet-mixin top-level-sheet-pane)
  ()
  (:documentation "Top-level sheet without window manager intervention"))

(defmethod sheet-native-transformation ((sheet top-level-sheet-pane))
  +identity-transformation+)

(defmethod change-space-requirements ((pane unmanaged-top-level-sheet-pane)
                                      &rest space-req-keys
                                      &key resize-frame &allow-other-keys)
  ;; Special variant for unmanaged-top-level-sheet-pane. Since the
  ;; pane is unmanaged there is no window manager which can offer the
  ;; user options to resize this top level pane.
  ;;
  ;; This should however be changed by turning on the :resize-frame
  ;; option of the frame of the unmanaged-top-level-sheet-pane and
  ;; handle it in the method on top-level-sheet.
  ;;
  ;; This is currently not done, since:
  ;; . we obviously lack the :resize-frame option
  ;; . of some reason the frame of e.g. a command-menu is the
  ;;   application-frame. I am not sure if this is totally right.
  ;;
  ;; --GB 2003-03-16
  (declare (ignore space-req-keys resize-frame))
  (%layout-sheet pane))

;;; Now each child (client) of a box-layout pane is described by the
;;; following class:

(defclass box-client ()
  ((fillp
    :initarg       :fillp
    :initform      nil
    :accessor      box-client-fillp
    :documentation "Whether this child can stretch infinitely.")
   (fixed-size
    :initarg       :fixed-size
    :initform      nil
    :accessor      box-client-fixed-size
    :documentation "Possible fixed size of a child.")
   (proportion
    :initarg       :proportion
    :initform      nil
    :accessor      box-client-proportion
    :documentation "Proportion child should get of excess space.")
   (pane
    :initarg       :pane
    :reader        box-client-pane
    :documentation "Either the child pane or NIL.")))

(defclass box-layout-mixin ()
  ((box-layout-orientation
    :initarg :box-layout-orientation
    :initform :vertical
    :type     (member :vertical :horizontal)
    :accessor box-layout-orientation)
   (clients
    :accessor box-layout-mixin-clients
    :initform nil))
  (:documentation
   "Mixin class for layout panes, which want to behave like a HBOX/VBOX."))

;;; First we need to make sure that the list of clients and the list
;;; of children agree with each other.

(defmethod sheet-adopt-child :after ((sheet box-layout-mixin) child)
  ;; When the child is already known in the client list we add no new
  ;; client object.
  (unless (find child (box-layout-mixin-clients sheet) :key #'box-client-pane)
    (setf (box-layout-mixin-clients sheet)
          (append (box-layout-mixin-clients sheet)
                  (list (make-instance 'box-client
                                       :pane child))))
    (when (and (sheet-enabled-p sheet)
               (sheet-parent sheet))
      (change-space-requirements sheet))))

(defmethod sheet-disown-child :after ((sheet box-layout-mixin) (child sheet) &key errorp)
  (declare (ignore errorp))
  (setf (box-layout-mixin-clients sheet)
        (remove-if (lambda (client)
                     (eq (box-client-pane client) child))
                   (box-layout-mixin-clients sheet)))
  (when (and (sheet-enabled-p sheet)
             (sheet-parent sheet))
    (change-space-requirements sheet)))


(defclass rack-layout-mixin (box-layout-mixin)
  ()
  (:documentation
   "Mixin class for layout panes, which want to behave like a HRACK/VRACK."))

(defmethod compose-space ((pane box-layout-mixin) &key width height)
  (declare (ignore width height))
  (if (eq (box-layout-orientation pane) :vertical)
      (box-layout-mixin/vertically-compose-space pane)
      (box-layout-mixin/horizontally-compose-space pane)))

(defmethod allocate-space ((pane box-layout-mixin) width height)
  (if (eq (box-layout-orientation pane) :vertical)
      (box-layout-mixin/vertically-allocate-space pane width height)
      (box-layout-mixin/horizontally-allocate-space pane width height)))

(dada
    ((major   width        height)
     (minor   height       width)
     (xbox    hbox         vbox)
     (xrack   hrack        vrack)
     (xically horizontally vertically)
     (major-spacing x-spacing y-spacing)
     (minor-spacing x-spacing y-spacing)
     (major-align align-x align-y))

  (defgeneric xically-content-sr** (pane client))

  (defmethod xically-content-sr** ((pane box-layout-mixin) client)
    (let (p
          (sr (if-let ((pane (box-client-pane client)))
                (compose-space pane)
                (make-space-requirement
                 :major 0 :min-major 0 :max-major 0
                 :minor 0 :min-minor 0 :max-minor +fill+))))
      (cond ((box-client-fillp client)
             (make-space-requirement
              :major     (space-requirement-major sr)
              :min-major (space-requirement-min-major sr)
              :max-major +fill+
              :minor     (space-requirement-minor sr)
              :min-minor (space-requirement-min-minor sr)
              :max-minor (space-requirement-max-minor sr)))
            ((setq p (box-client-fixed-size client))
             (make-space-requirement
              :major     p
              :min-major p
              :max-major p
              :minor     (space-requirement-minor sr)
              :min-minor (space-requirement-min-minor sr)
              :max-minor (space-requirement-max-minor sr)))
            (t
             sr))))

  (defgeneric xically-content-sr*** (pane client major))

  (defmethod xically-content-sr*** ((pane box-layout-mixin) client major)
    (let (p
          (sr (if-let ((pane (box-client-pane client)))
                (compose-space pane)
                (make-space-requirement
                 :major 0 :min-major 0 :max-major 0
                 :minor 0 :min-minor 0 :max-minor +fill+))))
      (cond ((box-client-fillp client)
             (make-space-requirement
              :major     (space-requirement-major sr)
              :min-major (space-requirement-min-major sr)
              :max-major +fill+
              :minor     (space-requirement-minor sr)
              :min-minor (space-requirement-min-minor sr)
              :max-minor (space-requirement-max-minor sr)))
            ((setq p (box-client-fixed-size client))
             (make-space-requirement
              :major     p
              :min-major p
              :max-major p
              :minor     (space-requirement-minor sr)
              :min-minor (space-requirement-min-minor sr)
              :max-minor (space-requirement-max-minor sr)))
            ((setq p (box-client-proportion client))
             (make-space-requirement
              :major     (clamp (* p major)
                                (space-requirement-min-major sr)
                                (space-requirement-max-major sr))
              :min-major (space-requirement-min-major sr)
              :max-major (space-requirement-max-major sr)
              :minor     (space-requirement-minor sr)
              :min-minor (space-requirement-min-minor sr)
              :max-minor (space-requirement-max-minor sr)))
            (t
             sr))))

  (defgeneric box-layout-mixin/xically-compose-space (pane))

  (defmethod box-layout-mixin/xically-compose-space ((pane box-layout-mixin))
    (let ((gaps (max 0 (1- (length (sheet-enabled-children pane))))))
      (with-slots (major-spacing) pane
        (loop for client in (box-layout-mixin-clients pane)
              for sr = (xically-content-sr** pane client)
              sum (space-requirement-major sr) into major
              sum (space-requirement-min-major sr) into min-major
              sum (space-requirement-max-major sr) into max-major
              maximize (space-requirement-minor sr) into minor
              maximize (space-requirement-min-minor sr) into min-minor
              minimize (space-requirement-max-minor sr) into max-minor
              finally (return (space-requirement+*
                               (make-space-requirement
                                :major     major
                                :min-major (min min-major major)
                                :max-major (max max-major major)
                                :minor     minor
                                :min-minor (min min-minor minor)
                                :max-minor (max max-minor minor))
                               :min-major (* gaps major-spacing)
                               :max-major (* gaps major-spacing)
                               :major     (* gaps major-spacing)
                               :min-minor 0
                               :max-minor 0
                               :minor     0))))))

  (defgeneric box-layout-mixin/xically-allocate-space-aux* (box width height))

  (defmethod box-layout-mixin/xically-allocate-space-aux* ((box box-layout-mixin) width height)
    (declare (ignorable width height))
    (let* ((clients (box-layout-mixin-clients box))
           (children (reverse (sheet-enabled-children box)))
           (spacing (* (max 0 (1- (length children))) (slot-value box 'major-spacing)))
           (content-srs (mapcar (lambda (c) (xically-content-sr*** box c major))
                                clients))
           (allot       (mapcar #'space-requirement-major content-srs))
           (excess      (- major (reduce #'+ allot) spacing)))
      (flet ((distribute (weights amount)
               (let ((sum (reduce #'+ weights)))
                 (unless (zerop sum)
                   (setf allot (mapcar (lambda (size weight)
                                         (+ size (/ (* amount weight) sum)))
                                       allot weights))
                   (decf excess amount))))
             (weights (fillp function)
               (mapcar (lambda (client sr size)
                         (if (eq fillp (and (box-client-fillp client) t))
                             (funcall function sr size)
                             0))
                       clients content-srs allot)))
        (if (minusp excess)
            ;; The fills give way first, then the other contents. A fill goes
            ;; below the minimum of its pane when nothing else is left.
            (flet ((shrink (fillp function)
                     (let ((weights (weights fillp function)))
                       (distribute weights (max excess (- (reduce #'+ weights))))))
                   (above-minimum (sr size)
                     (max 0 (- size (space-requirement-min-major sr)))))
              (shrink t #'above-minimum)
              (shrink nil #'above-minimum)
              (shrink t (lambda (sr size) (declare (ignore sr)) size)))
            (distribute (if (some #'box-client-fillp clients)
                            (weights t (constantly 1))
                            (weights nil (lambda (sr size)
                                           (- (space-requirement-max-major sr) size))))
                        excess)))
      (values allot (mapcar #'space-requirement-minor content-srs))))

  (defmethod box-layout-mixin/xically-allocate-space-aux* :around ((box rack-layout-mixin) width height)
    (declare (ignorable width height))
    (multiple-value-bind (majors minors) (call-next-method)
      (values majors
              (mapcar (lambda (x) x minor) minors))))

  ;; Now actually layout the children
  ;;
  ;; A rack pane would force the minor dimension of the child. A
  ;; box pane would just align the child according to the
  ;; alignment option. We do the same with the minor dimension.
  ;;

  (defgeneric box-layout-mixin/xically-allocate-space (pane real-width real-height))

  (defmethod box-layout-mixin/xically-allocate-space ((pane box-layout-mixin) real-width real-height)
    (multiple-value-bind (majors minors)
        (box-layout-mixin/xically-allocate-space-aux* pane real-width real-height)
      (loop with spacing = (slot-value pane 'major-spacing)
            with x = 0
            with align-x = (pane-align-x pane)
            with align-y = (pane-align-y pane)
            for child in (box-layout-mixin-clients pane)
            for major in majors
            for minor in minors
            do (when-let ((pane (box-client-pane child)))
                 (let ((align-x align-x)
                       (align-y align-y))
                   (when (box-client-fixed-size child)
                     (setf major-align :expand))
                   (layout-child pane align-x align-y
                                 ((lambda (major minor) height width) x 0)
                                 ((lambda (major minor) width height) x 0)
                                 ((lambda (major minor) height width) width real-width)
                                 ((lambda (major minor) height width) real-height height)))
                 (incf x spacing))
               (incf x major))))

  (defmethod box-layout-mixin/xically-allocate-space ((pane rack-layout-mixin) real-width real-height)
    (multiple-value-bind (majors minors)
        (box-layout-mixin/xically-allocate-space-aux* pane real-width real-height)
      (loop with spacing = (slot-value pane 'major-spacing)
            with x = 0
            for child in (box-layout-mixin-clients pane)
            for major in majors
            for minor in minors
            do (when-let ((pane (box-client-pane child)))
                 (layout-child pane
                               :expand
                               :expand
                               ((lambda (major minor) height width) x 0)
                               ((lambda (major minor) width height) x 0)
                               ((lambda (major minor) height width) width real-width)
                               ((lambda (major minor) height width) real-height height))
                 (incf x spacing))
               (incf x major)))))

(defmethod reorder-sheets :after ((pane box-layout-mixin) new-order)
  ;; Bring the order of the clients in sync with the new order of the
  ;; children.
  (setf new-order (reverse new-order))
  (let ((new-bcs
          (loop for bc in (box-layout-mixin-clients pane)
                collect
                (cond ((box-client-pane bc)
                       (find (pop new-order) (box-layout-mixin-clients pane) :key #'box-client-pane))
                      (t
                       bc)))))
    (assert (null (set-difference new-bcs (box-layout-mixin-clients pane))))
    (setf (box-layout-mixin-clients pane) new-bcs))
  ;; finally do a re-layout.
  (change-space-requirements pane) )

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun make-box-macro-contents (contents)
    (loop for content in contents
          collect (if (and (consp content)
                           (or (realp (car content))
                               (member (car content) '(+fill+ :fill))))
                      `(list ',(car content) ,(cadr content))
                      content))))

(macrolet ((frob (macro-name box rack equalize-arg)
             (let ((equalize-key (make-keyword equalize-arg)))
               `(defmacro ,macro-name ((&rest options
                                        &key spacing (,equalize-arg t)
                                        &allow-other-keys)
                                       &body contents)
                  (declare (ignore spacing))
                  (with-keywords-removed (options (,equalize-key))
                    `(make-pane (if ,,equalize-arg
                                    ',',rack
                                    ',',box)
                                ,@options
                                :contents (list ,@(make-box-macro-contents
                                                   contents))))))))
  (frob horizontally hbox-pane hrack-pane equalize-height)
  (frob vertically vbox-pane vrack-pane equalize-width))

(defclass box-pane (box-layout-mixin multiple-child-composite-pane)
  ()
  (:documentation "Superclass for hbox-pane and vbox-pane that provides the
                    initialization common to both."))

(defmethod initialize-instance :after ((pane box-pane) &key contents)
  (setf (%pane-contents pane) contents))

(defmethod (setf %pane-contents) (contents (pane box-pane))
  (labels ((parse-box-content (content)
             "Parses a box/rack content and returns a BOX-CLIENT instance."
             ;; ### we need to parse more
             (cond
               ;; <pane>
               ((panep content)
                (make-instance 'box-client :pane content))
               ;; +fill+
               ((or (eql content +fill+)
                    (eql content '+fill+)
                    (eql content :fill))
                (make-instance 'box-client
                               :pane nil
                               :fillp t))
               ;; (+fill+ <pane>)
               ((and (consp content)
                     (or (member (car content) '(+fill+ :fill))
                         (eql (car content) +fill+)))
                (make-instance 'box-client
                               :pane (cadr content)
                               :fillp t))
               ;; <n>
               ;;
               ;; what about something like (30 :mm) ?
               ;;
               ((and (realp content) (>= content 0))
                (make-instance 'box-client
                               :pane nil
                               :fixed-size content))

               ;; (<n> pane)
               ((and (consp content)
                     (realp (car content))
                     (>= (car content) 0)
                     (consp (cdr content))
                     (panep (cadr content))
                     (null (cddr content)))
                (let ((number (car content))
                      (child  (cadr content)))
                  (if (< number 1)
                      (make-instance 'box-client
                                     :pane child
                                     :proportion number)
                      (make-instance 'box-client
                                     :pane child
                                     :fixed-size number))))

               (t
                (error "~S is not a valid element in the ~S option of ~S."
                       content :contents pane)) )))
    ;; remove old children, if any
    (dolist (child (sheet-children pane))
      (sheet-disown-child pane child))

    (loop for box in contents
          for client = (parse-box-content box)
          for box-pane = (box-client-pane client)
          collect client into clients
          when box-pane
            collect box-pane into children
          finally
             (setf (box-layout-mixin-clients pane) clients)
             (mapc (curry #'sheet-adopt-child pane) children))))

(defclass hbox-pane (box-pane)
  ()
  (:default-initargs :box-layout-orientation :horizontal))

(defclass vbox-pane (box-pane)
  ()
  (:default-initargs :box-layout-orientation :vertical))

(defclass hrack-pane (rack-layout-mixin hbox-pane)
  ()
  (:default-initargs :box-layout-orientation :horizontal))

(defclass vrack-pane (rack-layout-mixin vbox-pane)
  ()
  (:default-initargs :box-layout-orientation :vertical))

;;; TABLE PANE

(defclass table-pane (multiple-child-composite-pane)
  ((array
    :documentation "Two-dimensional array holding the child panes as they are to be arranged."))
  ;;
  (:documentation
   "The table layout implies that each colums has the same width
    and each lines has the same height - same rules for max and min -") )

(defmethod initialize-instance :after ((pane table-pane) &key contents &allow-other-keys)
  ;; check the format: contents should be list of lists of panes
  (unless (and (listp contents)
               (every (lambda (x)
                        (and (listp x)
                             (every #'panep x)))
                      contents))
    (error "~S option to ~S has bad format; should be a list of lists of panes.~%But its value is ~S."
           :contents pane contents))
  ;; shovel child panes into the array and adopt them
  (let ((nrows (length contents))
        (ncols (reduce #'max (mapcar #'length contents)
                       :initial-value 0)))
    (with-slots (array) pane
      (setf array (make-array (list nrows ncols)
                              :initial-element nil))
      (loop for row in contents
            for i from 0 do
              (loop for cell in row
                    for j from 0 do
                      (setf (aref array i j) cell)
                      (sheet-adopt-child pane cell))))))

(dada ((xically horizontally vertically)
       (major   width height)
       (minor   height  width))
  ;;
  (defun stack-space-requirements-xically (srs)
    (loop for sr in srs
          sum (space-requirement-major sr) into major
          sum (space-requirement-min-major sr) into min-major
          sum (space-requirement-max-major sr) into max-major
          maximize (space-requirement-minor sr) into minor
          maximize (space-requirement-min-minor sr) into min-minor
          minimize (space-requirement-max-minor sr) into max-minor
          finally (return (make-space-requirement
                           :major major
                           :min-major (min min-major major)
                           :max-major (max max-major major)
                           :minor minor
                           :min-minor (min min-minor minor)
                           :max-minor (max max-minor minor)))))

  (defun allot-space-xically (srs major)
    (let* ((allot  (mapcar #'space-requirement-major srs))
           (wanted (reduce #'+ allot))
           (excess (- major wanted))
           (qs (mapcar (lambda (sr)
                         (abs (- (if (> excess 0)
                                     (space-requirement-max-major sr)
                                     (space-requirement-min-major sr))
                                 (space-requirement-major sr))))
                       srs)))
      (let ((sum (reduce #'+ qs)))
        (cond ((zerop sum)
               (let ((n (length qs)))
                 (setf allot
                       (mapcar (lambda (allot q)
                                 (let ((delta (/ excess n)))
                                   (decf n)
                                   (decf excess delta)
                                   (decf sum q)
                                   (+ allot delta)))
                               allot qs))))
              (t
               (setf allot
                     (mapcar (lambda (allot q)
                               (let ((delta (if (zerop sum) 0 (/ (* excess q) sum))))
                                 (decf excess delta)
                                 (decf sum q)
                                 (+ allot delta)))
                             allot qs)))))
      allot)))

(defun table-row-space-requirement (array i)
  (stack-space-requirements-horizontally
   (loop for j from 0 below (array-dimension array 1)
         for child = (aref array i j)
         if child collect (compose-space child))))

(defun table-column-space-requirement (array j)
  (stack-space-requirements-vertically
   (loop for i from 0 below (array-dimension array 0)
         for child = (aref array i j)
         if child collect (compose-space child))))

(defun compose-table-space (pane array)
  "The space that PANE needs for its children if they are arranged as in ARRAY."
  (with-slots (x-spacing y-spacing) pane
    (let ((rsrs (loop for i from 0 below (array-dimension array 0)
                      collect (table-row-space-requirement array i)))
          (csrs (loop for j from 0 below (array-dimension array 1)
                      collect (table-column-space-requirement array j)))
          (xs (* x-spacing (1- (array-dimension array 1))))
          (ys (* y-spacing (1- (array-dimension array 0)))))
      (let ((r (stack-space-requirements-vertically rsrs))
            (c (stack-space-requirements-horizontally csrs)))
        (make-space-requirement
         :width      (+ (space-requirement-width c) xs)
         :min-width  (+ (space-requirement-min-width c) xs)
         :max-width  (+ (space-requirement-max-width c) xs)
         :height     (+ (space-requirement-height r) ys)
         :min-height (+ (space-requirement-min-height r) ys)
         :max-height (+ (space-requirement-max-height r) ys))))))

(defmethod compose-space ((pane table-pane) &key width height)
  (declare (ignore width height))
  (compose-table-space pane (slot-value pane 'array)))

(defun allocate-table-space (pane array width height align-x align-y)
  "Lay out the children of PANE as they are arranged in ARRAY."
  (with-slots (x-spacing y-spacing) pane
    ;; allot rows
    (let* ((row-count (array-dimension array 0))
           (col-count (array-dimension array 1))
           (rows (allot-space-vertically
                  (loop for i from 0 below row-count
                        collect (table-row-space-requirement array i))
                  (- height (* y-spacing (1- row-count)))))
           (cols (allot-space-horizontally
                  (loop for j from 0 below col-count
                        collect (table-column-space-requirement array j))
                  (- width (* x-spacing (1- col-count))))))
      ;; now finally layout each child
      (loop for y = 0 then (+ y h y-spacing)
            for h in rows
            for i from 0
            do (loop for x = 0 then (+ x w x-spacing)
                     for w in cols
                     for j from 0
                     for child = (aref array i j)
                     if child do (layout-child child align-x align-y x y w h))))))

(defmethod allocate-space ((pane table-pane) width height)
  (allocate-table-space pane (slot-value pane 'array) width height
                        (pane-align-x pane) (pane-align-y pane)))

(defmacro tabling ((&rest options &key (grid nil) &allow-other-keys) &body contents)
  (if grid
      `(make-pane 'grid-pane  ,@options :contents (list ,@contents))
      `(make-pane 'table-pane ,@options :contents (list ,@contents))))

;;; GRID PANE

(defclass grid-pane (table-pane)
  ()
  (:documentation
   "Be careful : each cells has the same size in the two dimentions.
 In other words : if the cell sizes are width, height then
  width  = grid-width / number of children per line
  height = grid-height / number of children per column.
=====> this is for all cells."))

(defmethod compose-space ((grid grid-pane) &key width height)
  (declare (ignore width height))
  (mapc #'compose-space (sheet-children grid))
  (with-slots (array x-spacing y-spacing) grid
    (loop with nb-children-pl = (array-dimension array 1)
          with nb-children-pc = (array-dimension array 0)
          with xs = (* x-spacing (1- nb-children-pl))
          with ys = (* y-spacing (1- nb-children-pc))
          for child in (sheet-children grid)
          for req = (pane-space-requirement child)
          maximizing (space-requirement-width      req) into width
          maximizing (space-requirement-height     req) into height
          maximizing (space-requirement-min-width  req) into min-width
          maximizing (space-requirement-min-height req) into min-height
          minimizing (space-requirement-max-width  req) into max-width
          minimizing (space-requirement-max-height req) into max-height
          finally (let ((max-width (max width max-width))
                        (max-height (max height max-height)))
                    (clampf width min-width max-width)
                    (clampf height min-height max-height)
                    (return
                      (make-space-requirement
                       :width      (+ xs (* width      nb-children-pl))
                       :height     (+ ys (* height     nb-children-pc))
                       :max-width  (+ xs (* max-width  nb-children-pl))
                       :max-height (+ ys (* max-height nb-children-pc))
                       :min-width  (+ xs (* min-width  nb-children-pl))
                       :min-height (+ ys (* min-height nb-children-pc))))))))

(defmethod allocate-space ((pane grid-pane) width height)
  (with-slots (array x-spacing y-spacing) pane
    (destructuring-bind (row-count column-count) (array-dimensions array)
      (flet ((cell-size (size count spacing)
               (max 0 (/ (- size (* spacing (1- count))) count))))
        (let ((cell-width (cell-size width column-count x-spacing))
              (cell-height (cell-size height row-count y-spacing)))
          (dotimes (row row-count)
            (dotimes (column column-count)
              (when-let ((child (aref array row column)))
                (layout-child child :expand :expand
                              (* column (+ cell-width x-spacing))
                              (* row (+ cell-height y-spacing))
                              cell-width cell-height)))))))))

;;; SPACING PANE

(defclass spacing-pane (single-child-composite-pane)
  ((border-width :initarg :thickness))
  (:documentation "Never trust a random documentation string.")
  (:default-initargs :thickness 1))

(defmacro spacing ((&rest options &key thickness &allow-other-keys) &body contents)
  (declare (ignore thickness))
  `(make-pane 'spacing-pane ,@options :contents (list ,@contents)))

(defun spacing-p (pane)
  (typep pane 'spacing-pane))

(defmethod compose-space ((pane spacing-pane) &key (width 100) (height 100))
  (with-slots (border-width) pane
    (let* ((delta (* 2 border-width))
           (width (max (- width delta) delta))
           (height (max (- height delta) delta))
           (sr (call-next-method pane :width width :height height)))
      (make-space-requirement
       :width (+ delta (space-requirement-width sr))
       :height (+ delta (space-requirement-height sr))
       :min-width (+ delta (space-requirement-min-width sr))
       :min-height (+ delta (space-requirement-min-height sr))
       :max-width (+ delta (space-requirement-max-width sr))
       :max-height (+ delta (space-requirement-max-height sr))))))

(defmethod allocate-space ((pane spacing-pane) width height)
  (with-slots (border-width) pane
    (let ((child (sheet-child pane))
          (new-width  (- width border-width border-width))
          (new-height (- height border-width border-width)))
      (layout-child child (pane-align-x pane) (pane-align-y pane)
                    border-width border-width
                    new-width new-height))))

;;; OUTLINED PANE

;; same as SPACING-PANE but a different default background.

(defclass outlined-pane (spacing-pane)
  ())

(defmethod pane-default-colors ((pane outlined-pane))
  (values +black+ +black+))

;;; The outline has the color that the frame gives to texts.
(defmethod pane-frame-colors ((pane outlined-pane))
  (let ((foreground (call-next-method)))
    (values foreground foreground)))

(defun surrounding-background (pane)
  "The background of the first pane around PANE that is no border."
  (loop for parent = (sheet-parent pane) then (sheet-parent parent)
        while (typep parent 'outlined-pane)
        finally (return (if (typep parent 'basic-pane)
                            (pane-background parent)
                            *3d-normal-color*))))

;;; The pane inside need not fill the border. The rest belongs to what is around the border.
(defmethod handle-repaint :after ((pane outlined-pane) region)
  (declare (ignore region))
  (with-slots (border-width) pane
    (with-bounding-rectangle* (x1 y1 x2 y2) (sheet-region pane)
      (when (< (* 2 border-width) (min (- x2 x1) (- y2 y1)))
        (let ((child (sheet-child pane))
              (rest (make-rectangle* (+ x1 border-width) (+ y1 border-width)
                                     (- x2 border-width) (- y2 border-width))))
          (when (and child (sheet-enabled-p child))
            (setf rest (region-difference rest (transform-region (sheet-transformation child)
                                                                 (sheet-region child)))))
          (unless (region-equal rest +nowhere+)
            (draw-design pane rest :ink (surrounding-background pane))))))))

(defmacro outlining ((&rest options &key thickness &allow-other-keys) &body contents)
  (declare (ignore thickness))
  `(make-pane 'outlined-pane ,@options :contents (list ,@contents)))

;;; BORDER PANE

;; same as outlined-pane, but thickness is now called border-width.

(defclass border-pane (outlined-pane)
  ((border-width :initarg :border-width
                 :reader border-pane-width))
  (:documentation "")
  (:default-initargs :border-width 1))

(defmacro bordering ((&rest options) &body contents)
  `(make-pane 'border-pane ,@options :contents (list ,@contents)))

;;; RAISED PANE

(defclass raised-pane (border-pane)
  ()
  (:default-initargs
   :border-width 2))

(defmethod pane-frame-colors ((pane raised-pane))
  (frame-drawing-colors (pane-frame pane)))

(defmacro raising ((&rest options) &body contents)
  `(make-pane 'raised-pane ,@options :contents (list ,@contents)))

(defmethod handle-repaint ((pane raised-pane) region)
  (declare (ignore region))
  (with-slots (border-width) pane
    (multiple-value-call #'draw-bordered-rectangle* pane (bounding-rectangle* (sheet-region pane))
      :style :outset
      :border-width border-width)))

;;; LOWERED PANE

(defclass lowered-pane (border-pane)
  ()
  (:default-initargs
   :border-width 2))

(defmethod pane-frame-colors ((pane lowered-pane))
  (frame-drawing-colors (pane-frame pane)))

(defmacro lowering ((&rest options) &body contents)
  `(make-pane 'lowered-pane ,@options :contents (list ,@contents)))

(defmethod handle-repaint ((pane lowered-pane) region)
  (declare (ignore region))
  (with-slots (border-width) pane
    (multiple-value-call #'draw-bordered-rectangle* pane (bounding-rectangle* (sheet-region pane))
      :style :inset
      :border-width border-width)))

;;; RESTRAINING PANE

(defclass restraining-pane (single-child-composite-pane) ())

(defmacro restraining ((&rest options) &body contents)
  `(make-pane 'restraining-pane ,@options :contents (list ,@contents)))

(defmethod note-space-requirements-changed ((pane restraining-pane) child)
  (declare (ignore child))
  (multiple-value-call #'allocate-space pane (bounding-rectangle-size pane)))

;;; BBOARD PANE

(defclass bboard-pane (multiple-child-composite-pane) ())

(defmethod initialize-instance :after ((sheet bboard-pane) &key contents)
  (dolist (child (alexandria:ensure-list contents))
    (sheet-adopt-child sheet child)))

(defmethod compose-space ((bboard bboard-pane) &key (width 100) (height 100))
  (make-space-requirement :width width :height height))

;;; BULLETIN BOARD PANE

(defclass bulletin-board-pane (multiple-child-composite-pane)
  ((positions :initform '() :accessor bulletin-board-positions
              :documentation "An alist from the children to their positions, points or lists.")))

(defmethod initialize-instance :after ((pane bulletin-board-pane) &key contents)
  (loop for (position child) in contents
        do (check-type position (or point (cons real (cons real null))))
           (push (cons child position) (bulletin-board-positions pane))
           (sheet-adopt-child pane child)))

(defun map-over-bulletin-board (function pane)
  "Call FUNCTION with each child of PANE, its position and its size."
  (dolist (child (sheet-children pane))
    (let ((position (cdr (assoc child (bulletin-board-positions pane))))
          (space (compose-space child)))
      (multiple-value-bind (x y)
          (if (pointp position)
              (point-position position)
              (values-list (or position '(0 0))))
        (funcall function child x y
                 (space-requirement-width space) (space-requirement-height space))))))

(defmethod compose-space ((pane bulletin-board-pane) &key width height)
  (declare (ignore width height))
  (let ((right 0) (bottom 0))
    (map-over-bulletin-board (lambda (child x y width height)
                               (declare (ignore child))
                               (maxf right (+ x width))
                               (maxf bottom (+ y height)))
                             pane)
    (make-space-requirement :width right :height bottom)))

(defmethod allocate-space ((pane bulletin-board-pane) width height)
  (declare (ignore width height))
  (map-over-bulletin-board (lambda (child x y width height)
                             (move-sheet child x y)
                             (%layout-sheet child width height))
                           pane))

(defmacro bulletin-board ((&rest options) &body contents)
  "Place each pane at its position. An element of CONTENTS is ((X Y) PANE)."
  `(make-pane 'bulletin-board-pane
              ,@options
              :contents (list ,@(loop for (position pane) in contents
                                      collect `(list (list ,@position) ,pane)))))

;;; VIEWPORT

(defclass viewport-pane (single-child-composite-pane)
  ((laid-out-size :initform nil
                  :documentation "The width and the height at the last layout.")
   (wheel-rests :initform nil :accessor viewport-wheel-rests
                :documentation "The sheet that the wheel scrolled last, and the parts of a pixel
that it still has to go to the right and down.")))

(defmethod initialize-instance :after ((pane viewport-pane) &key)
  #+ (or) ;; useful for debugging
  (setf (pane-background pane) +deep-pink+))

(defmethod compose-space ((pane viewport-pane) &rest args &key width height)
  (declare (ignore width height))
  (apply #'compose-space (sheet-child pane) args))

(defun move-viewport-child (child x y)
  (flet ((viewport-position ()
           (if (pane-viewport child)
               (bounding-rectangle-position (pane-viewport-region child))
               (values 0 0))))
    (multiple-value-bind (old-x old-y) (viewport-position)
      (move-sheet child x y)
      (multiple-value-bind (new-x new-y) (viewport-position)
        (unless (and (= old-x new-x) (= old-y new-y))
          (when-let ((viewport (pane-viewport child)))
            (setf (viewport-wheel-rests viewport) nil))
          (note-viewport-position-changed (pane-frame child) child new-x new-y))))))

(defgeneric note-view-size (pane width height)
  (:documentation "Called before PANE is laid out in a viewport of this size.")
  (:method (pane width height)
    (declare (ignore pane width height))
    nil))

(defgeneric note-view-laid-out (pane new-size-p)
  (:documentation "Called after PANE was laid out in its viewport. NEW-SIZE-P tells whether the
viewport had another size before.")
  (:method (pane new-size-p)
    (declare (ignore pane new-size-p))
    nil))

(defmethod allocate-space ((pane viewport-pane) width height)
  (let ((parent       (sheet-parent pane))
        (child        (sheet-child pane)))
    ;; This must update (and perform the required repaints) the
    ;; transformation and region of the child and the scrollbars.
    ;;
    ;; Step 1: Allocate space of CHILD. This will resize but not move CHILD.
    (forget-space-requirements child)
    (note-view-size child width height)
    (let* ((child-space (compose-space child :width width :height height))
           ;;      brutal vvv
           (child-width  (max (space-requirement-width  child-space) width))
           (child-height (max (space-requirement-height child-space) height)))
      (%layout-sheet child child-width child-height))
    ;; Step 2: Update the scroll bars. This looks at the bounding
    ;; rectangle of CHILD which should already be updated.
    (multiple-value-bind (scroll-x scroll-y)
        (scroller-pane/update-scroll-bars parent)
      ;; Step 3: move CHILD to the position corresponding to the updated
      ;; values of the scroll bars.
      (move-viewport-child child (- scroll-x) (- scroll-y)))
    (let ((new-size (list width height))
          (old-size (slot-value pane 'laid-out-size)))
      (setf (slot-value pane 'laid-out-size) new-size)
      (note-view-laid-out child (not (equal new-size old-size))))))

(defmethod note-input-focus-changed ((pane viewport-pane) state)
  (note-input-focus-changed (sheet-child pane) state))

(defmethod note-space-requirements-changed ((pane viewport-pane) child)
  (declare (ignore child))
  (multiple-value-bind (width height) (bounding-rectangle-size pane)
    (allocate-space pane width height)))

;;; SCROLLER PANE

;;; How scrolling is done

;;; The scroll-pane has a child window called the 'viewport', which
;;; itself has the scrolled client pane as child. To scroll the client
;;; pane is to move it [to possibly negative coordinates].
;;;
;;; So the viewport is just a kind of hole, where some part of the
;;; scrolled window shows through.

;;; How the scroll bars are set up

;;; The scroll-bar's min/max values match the min/max arguments to
;;; scroll-extent. The thumb-size is then calculated accordingly.

(defparameter *scrollbar-thickness* 16)
(defparameter *minimum-thumb-size* 24)

(defvar clim-extensions:*default-vertical-scroll-bar-position*
  :right
  "Default for the :VERTICAL-SCROLL-BAR-POSITION init arg of a
SCROLLER-PANE. Set it to :LEFT to have the vertical scroll bar of a
SCROLLER-PANE appear on the ergonomic left hand side, or leave set to
:RIGHT to have it on the distant right hand side of the scroller.")

(defclass scroller-pane (multiple-child-composite-pane)
  ((scroll-bar :type scroll-bar-spec ; (member t :vertical :horizontal nil)
               ;; ### Note: I added NIL here, so that the application
               ;; programmer can switch off scroll bars alltogether.
               ;; The spec though has it neither in the description of
               ;; SCROLLER-PANE, nor in the description of
               ;; MAKE-CLIM-STREAM-PANE, but in OPEN-WINDOW-STREAM.
               ;;
               ;; One might argue that in case of no scroll-bars the
               ;; application programmer can just skip the scroller
               ;; pane altogether. But I think that the then needed
               ;; special casing on having a scroller pane or a bare
               ;; viewport at hand is an extra burden, that can be
               ;; avoided.
               ;; --GB 2005-11-29
               :initform t
               :initarg :scroll-bar
               :initarg :scroll-bars
               :accessor scroller-pane-scroll-bar)
   (viewport   :initform nil)
   (vscrollbar :initform nil :reader scroller-pane-vertical-scroll-bar)
   (hscrollbar :initform nil :reader scroller-pane-horizontal-scroll-bar)
   (vertical-scroll-bar-position
    :initform clim-extensions:*default-vertical-scroll-bar-position*
    :initarg :vertical-scroll-bar-position
    :type (member :left :right)
    :documentation "Whether to put the vertical scroll bar on the left hand or
                    right hand side of the scroller pane."))
  (:default-initargs
   :x-spacing 0
   :y-spacing 0))

(defmethod pane-contents ((pane scroller-pane))
  (sheet-child (slot-value pane 'viewport)))

(defmethod (setf pane-contents) (contents (pane scroller-pane))
  (check-type contents pane)
  (let ((viewport (slot-value pane 'viewport))
        (old-contents (pane-contents pane)))
    (unless (eq contents old-contents)
      (when (sheet-parent contents)
        (error 'sheet-already-has-parent))
      (when (sheet-ancestor-p pane contents)
        (error 'sheet-is-ancestor))
      (sheet-disown-child viewport old-contents)
      (move-sheet contents 0 0)
      (sheet-adopt-child viewport contents)
      (dolist (bar (list (scroller-pane-vertical-scroll-bar pane)
                         (scroller-pane-horizontal-scroll-bar pane)))
        (when bar
          (setf (gadget-client bar) contents)))
      (note-panes-exchanged pane old-contents contents)
      (forget-space-requirements viewport)
      (note-pane-contents-changed pane)
      (when (sheet-grafted-p pane)
        (display-stream-panes (pane-frame pane) contents))))
  contents)

(defun viewport-contents-extent (viewport)
  "The region that the contents of VIEWPORT cover: the output history of a stream, or a pane."
  (let ((contents (sheet-child viewport)))
    (or (and (output-recording-stream-p contents)
             (stream-output-history contents))
        contents)))

(define-accessor scroll-bar-values (min-value max-value thumb-size value scroll-bar)
  (:documentation "The accessor for min/max values, thumb size and current value."))

(defmacro scrolling ((&rest options) &body contents)
  `(let ((viewport (make-pane 'viewport-pane :contents (list ,@contents))))
     (make-pane 'scroller-pane ,@options :contents (list viewport))))

;;; Layout

(defparameter *default-scroller-size* 300)

(defmethod compose-space ((pane scroller-pane) &key width height)
  (declare (ignore width height))
  (with-slots (viewport vscrollbar hscrollbar
               x-spacing y-spacing user-width user-height)
      pane
    (unless viewport
      (return-from compose-space
        (make-space-requirement)))
    (let ((vbar (if vscrollbar (compose-space vscrollbar) +null-space-req+))
          (hbar (if hscrollbar (compose-space hscrollbar) +null-space-req+)))
      (flet ((preferred-size (user-size)
               (if (member user-size '(nil :compute))
                   *default-scroller-size*
                   (spacing-value-to-device-units pane user-size)))
             ;; The child limits the scroller, but a size that the user asked
             ;; for takes precedence.
             (compose (preferred user-size bar-thickness bar-length spacing child-max)
               (let* ((margin (+ bar-thickness (* 2 spacing)))
                      (min (+ margin bar-length))
                      (max (max min (min +fill+ (+ margin child-max))))
                      (max (if user-size (max max preferred) max)))
                 (values (clamp preferred min max) min max))))
        (let* ((preferred-width (preferred-size user-width))
               (preferred-height (preferred-size user-height))
               (content (compose-space viewport :width preferred-width
                                                :height preferred-height)))
          (multiple-value-bind (width min-width max-width)
              (compose preferred-width user-width
                       (space-requirement-width vbar)
                       (space-requirement-min-width hbar)
                       x-spacing
                       (space-requirement-max-width content))
            (multiple-value-bind (height min-height max-height)
                (compose preferred-height user-height
                         (space-requirement-height hbar)
                         (space-requirement-min-height vbar)
                         y-spacing
                         (space-requirement-max-height content))
              (make-space-requirement
               :width width :min-width min-width :max-width max-width
               :height height :min-height min-height :max-height max-height))))))))

(defmethod allocate-space ((pane scroller-pane) width height)
  (with-slots (viewport vscrollbar hscrollbar x-spacing y-spacing vertical-scroll-bar-position) pane
    (let* ((vsbar-width (if vscrollbar (space-requirement-width (compose-space vscrollbar)) 0))
           (hsbar-height (if hscrollbar (space-requirement-height (compose-space hscrollbar)) 0))
           (viewport-width  (- width vsbar-width))
           (viewport-height (- height hsbar-height)))
      (when vscrollbar
        (let ((x0 (ecase vertical-scroll-bar-position
                    (:left 0)
                    (:right (- width vsbar-width))))
              (y0 0)
              (ws vsbar-width)
              (hs (- height hsbar-height)))
          (move-and-resize-sheet vscrollbar x0 y0 ws hs)))
      (when hscrollbar
        (let ((x0 (ecase vertical-scroll-bar-position
                    (:left vsbar-width)
                    (:right 0)))
              (y0 (- height hsbar-height))
              (ws (- width vsbar-width))
              (hs hsbar-height))
          (move-and-resize-sheet hscrollbar x0 y0 ws hs)))
      ;;
      ;; Recalculate the gadget-values of the scrollbars
      ;;
      (when vscrollbar
        (let* ((scrollee (sheet-child viewport))
               (min 0)
               (max (- (max (space-requirement-height (compose-space scrollee))
                            viewport-height)
                       viewport-height))
               (ts  viewport-height)
               (val (if (zerop (gadget-max-value vscrollbar))
                        0
                        (* (/ (gadget-value vscrollbar) (gadget-max-value vscrollbar))
                           max))))
          (setf (scroll-bar-values vscrollbar) (values min max ts val))))
      (when hscrollbar
        (let* ((scrollee (sheet-child viewport))
               (min 0)
               (max (- (max (space-requirement-width (compose-space scrollee))
                            viewport-width)
                       viewport-width))
               (ts  viewport-width)
               (val (if (zerop (gadget-max-value hscrollbar))
                        0
                        (* (/ (gadget-value hscrollbar) (gadget-max-value hscrollbar))
                           max))))
          (setf (scroll-bar-values hscrollbar) (values min max ts val))))
      (when viewport
        (let ((x0 (+ x-spacing
                        (ecase vertical-scroll-bar-position
                          (:left vsbar-width)
                          (:right 0))))
              (y0 (+ y-spacing 0))
              (ws (- viewport-width (* 2 x-spacing)))
              (hs (- viewport-height (* 2 y-spacing))))
         (layout-child viewport :expand :expand x0 y0 ws hs)))
      (scroller-pane/update-scroll-bars pane))))

;;; Initialization

(defun align-subpixel (pos ref)
  (+ (truncate pos) (nth-value 1 (truncate ref))))

(defun scroll-bar-place (bar value)
  "VALUE, or if BAR scrolls a pane the place near VALUE that the pane can take."
  (let* ((client (gadget-client bar))
         (scroller (and (sheetp client) (pane-scroller client))))
    (if (and scroller (eq (sheet-parent bar) scroller))
        (multiple-value-bind (x y)
            (transform-position (sheet-transformation (pane-contents scroller)) 0 0)
          (- (align-subpixel (- value) (if (eq (gadget-orientation bar) :vertical) y x))))
        value)))

(defun scroller-pane/vertical-drag-callback (pane new-value)
  "Callback for the vertical scroll-bar of a scroller-pane. The pane moves by whole pixels,
and the scroll bar shows where it is then."
  (with-slots (viewport hscrollbar) pane
    (let ((scrollee (sheet-child viewport)))
      (when (pane-viewport scrollee)
        (let ((transform (sheet-transformation scrollee)))
          (multiple-value-bind (t1 t2 t3 t4 old-x old-y)
              (get-transformation transform)
            (declare (ignore t1 t2 t3 t4))
            ;; The call to ALIGN-SUBPIXEL ensures that the subpixel
            ;; position remains the same before and after a scrollbar
            ;; drag.
            ;;
            ;; When scrolling a viewport, if the decimal portion of
            ;; any corrdinate changes, the rounding will change. This
            ;; causes rounding effects on things that are drawn. Such
            ;; effects are not a problem for static views, but when
            ;; scrolling, the effect is that graphics sightly change
            ;; appearance.
            ;;
            ;; In addition, when using optimised scrolling (the
            ;; content of the pane is copied and only the newly
            ;; exposed area is repainted), it is important that the
            ;; rounding remains consistent in order to avoid artifacts
            ;; between the area that was copied and the part that has
            ;; been newly updated. Fir this reason, optimised
            ;; scrolling only takes effect when the decimal portion of
            ;; the translation remains constant.
            ;;
            ;; Because of this, this function ensures that the
            ;; subpixel positioning (i.e. the decimal part) is
            ;; preserved after the scrollbar is moved.
            (move-viewport-child
             scrollee
             (if hscrollbar
                 (align-subpixel (- (gadget-value hscrollbar)) old-x)
                 0)
             (align-subpixel (- new-value) old-y))
            (scroller-pane/update-scroll-bars pane)))))))

(defun scroller-pane/horizontal-drag-callback (pane new-value)
  "Callback for the horizontal scroll-bar of a scroller-pane."
  (with-slots (viewport vscrollbar) pane
    (let ((scrollee (sheet-child viewport)))
      (when (pane-viewport scrollee)
        (let ((transform (sheet-transformation scrollee)))
          (multiple-value-bind (t1 t2 t3 t4 old-x old-y)
              (get-transformation transform)
            (declare (ignore t1 t2 t3 t4))
            (move-viewport-child
             scrollee
             (align-subpixel (- new-value) old-x)
             (if vscrollbar
                 (align-subpixel (- (gadget-value vscrollbar)) old-y)
                 0))
            (scroller-pane/update-scroll-bars pane)))))))

(defun scroller-pane/scroll-boundaries (viewport)
  (let* ((scrollee (sheet-child viewport))
         (scrollee-tr (sheet-transformation scrollee))
         (scrollee-sr (transform-region scrollee-tr (sheet-region scrollee))))
    (multiple-value-bind (min-x min-y)
        (bounding-rectangle-position scrollee-sr)
      (multiple-value-bind (sheet-size-x sheet-size-y)
          (bounding-rectangle-size scrollee-sr)
        (multiple-value-bind (viewport-size-x viewport-size-y)
            (bounding-rectangle-size viewport)
          (let ((scroll-max-x (max (- sheet-size-x viewport-size-x) 0))
                (scroll-max-y (max (- sheet-size-y viewport-size-y) 0)))
            (values 0 scroll-max-x
                    0 scroll-max-y
                    viewport-size-x viewport-size-y
                    (clamp (- min-x) 0 scroll-max-x)
                    (clamp (- min-y) 0 scroll-max-y))))))))

(defun scroller-pane/update-scroll-bars (pane)
  (check-type pane scroller-pane)
  (with-slots (viewport hscrollbar vscrollbar) pane
    (multiple-value-bind (min-x max-x min-y max-y thb-x thb-y cur-x cur-y)
        (scroller-pane/scroll-boundaries viewport)
      (when hscrollbar
        (setf (scroll-bar-values hscrollbar)
              (values min-x max-x thb-x cur-x)))
      (when vscrollbar
        (setf (scroll-bar-values vscrollbar)
              (values min-y max-y thb-y cur-y)))
      (values cur-x cur-y))))

(defun scroller-bar-options (pane orientation)
  "What a scroll bar needs to scroll the contents of the scroller PANE."
  (let ((scroll (ecase orientation
                  (:vertical #'scroller-pane/vertical-drag-callback)
                  (:horizontal #'scroller-pane/horizontal-drag-callback))))
    (flet ((dragged (gadget new-value)
             (declare (ignore gadget))
             (funcall scroll pane new-value)))
      (list :orientation orientation
            :client (pane-contents pane)
            :drag-callback #'dragged
            :value-changed-callback #'dragged
            :scroll-up-page-callback (lambda (bar) (scroll-page-callback bar 1))
            :scroll-down-page-callback (lambda (bar) (scroll-page-callback bar -1))
            :scroll-up-line-callback (lambda (bar) (scroll-line-callback bar 1))
            :scroll-down-line-callback (lambda (bar) (scroll-line-callback bar -1))))))

(defmethod initialize-instance :after ((pane scroller-pane) &key contents &allow-other-keys)
  (sheet-adopt-child pane (first contents))
  (with-slots (scroll-bar viewport vscrollbar hscrollbar) pane
    (setq viewport (first (sheet-children pane)))
    ;; make sure that we have ok options for the scroll-bar argument...
    (check-type scroll-bar scroll-bar-spec)
    (flet ((make-bar (orientation)
             (let ((bar (apply #'make-pane 'scroll-bar :min-value 0 :max-value 1
                               (scroller-bar-options pane orientation))))
               (sheet-adopt-child pane bar)
               bar)))
      (when (member scroll-bar '(:vertical :both t))
        (setq vscrollbar (make-bar :vertical)))
      (when (member scroll-bar '(:horizontal :both t))
        (setq hscrollbar (make-bar :horizontal))))))

(defun exchange-scroll-bar (pane slot orientation bar)
  (check-type bar (or null scroll-bar))
  (let ((old-bar (slot-value pane slot)))
    (unless (eq bar old-bar)
      (when bar
        (when (sheet-parent bar)
          (error 'sheet-already-has-parent))
        (apply #'reinitialize-instance bar (scroller-bar-options pane orientation)))
      (when old-bar
        (sheet-disown-child pane old-bar))
      (setf (slot-value pane slot) bar)
      (when bar
        (sheet-adopt-child pane bar))
      (with-slots (scroll-bar vscrollbar hscrollbar) pane
        (setf scroll-bar (cond ((and vscrollbar hscrollbar) t)
                               (vscrollbar :vertical)
                               (hscrollbar :horizontal))))
      (note-pane-contents-changed pane)))
  bar)

(defmethod (setf scroller-pane-vertical-scroll-bar) (bar (pane scroller-pane))
  (exchange-scroll-bar pane 'vscrollbar :vertical bar))

(defmethod (setf scroller-pane-horizontal-scroll-bar) (bar (pane scroller-pane))
  (exchange-scroll-bar pane 'hscrollbar :horizontal bar))

;;; Scrolling itself

(defun scroll-page-callback (scroll-bar direction)
  (let ((client (gadget-client scroll-bar)))
    (setf (gadget-value scroll-bar :invoke-callback t)
          (clamp
           (- (gadget-value scroll-bar)
              (* direction
                 (funcall (if (eq (gadget-orientation scroll-bar) :vertical)
                              #'bounding-rectangle-height
                              #'bounding-rectangle-width)
                          (pane-viewport-region client))))
           (gadget-min-value scroll-bar)
           (gadget-max-value scroll-bar)))))

(defun scroll-line-callback (scroll-bar direction)
  (let ((client (gadget-client scroll-bar)))
    (setf (gadget-value scroll-bar :invoke-callback t)
          (clamp
           (- (gadget-value scroll-bar)
              (* direction (scroll-quantum client)))
           (gadget-min-value scroll-bar)
           (gadget-max-value scroll-bar)))))

(defmethod pane-viewport ((pane sheet))
  (when-let ((parent (sheet-parent pane)))
    (if (typep parent 'viewport-pane)
        parent
        (pane-viewport parent))))

(defmethod pane-viewport-region ((pane sheet))
  (if-let ((viewport (pane-viewport pane)))
    (untransform-region (sheet-delta-transformation pane viewport)
                        (sheet-region viewport))
    (sheet-region pane)))

(defmethod pane-scroller ((pane sheet))
  (when-let ((viewport (pane-viewport pane)))
    (sheet-parent viewport)))

(defmethod scroll-extent ((pane sheet) x y)
  (when-let ((viewport (pane-viewport pane)))
    (multiple-value-bind (min-x max-x min-y max-y thb-x thb-y cur-x cur-y)
        (scroller-pane/scroll-boundaries viewport)
      (declare (ignore thb-x thb-y))
      (with-transformed-position
          ((sheet-delta-transformation pane viewport) x y)
        (setf x (+ cur-x x))
        (setf y (+ cur-y y))
        (clampf x min-x max-x)
        (clampf y min-y max-y)
        (move-viewport-child (sheet-child viewport) (- x) (- y))
        (scroller-pane/update-scroll-bars (sheet-parent viewport))))))

;;; This function is an intelligent version of SCROLL-EXTENT. Instead of
;;; moving (X Y) to the upper left corner it ensures that the bounding
;;; rectangle of THING is visible in the most intuitive way.
;;;
;;; Horizontal placement:
;;; - When THING fits horizontally in the viewport  - don't scroll horizontally
;;; - When THING is before the viewport then scroll it to be at the left
;;; - When THING is after  the viewport then scroll it to be at the right
;;;
;;; Vertical placement:
;;; - When THING fits vertically in the viewport - don't scroll vertically
;;; - When THING is above the viewport then scroll it to be at the top
;;; - When THING is below the viewport then scroll it to be at the bottom
;;;
;;; Note that these rules fovor the top-left part to be visible when the thing
;;; exceeds the size of the viewport.
(defun scroll-extent* (pane thing)
  (with-bounding-rectangle* (x1 y1 x2 y2) (sheet-visible-region pane)
    (with-bounding-rectangle* (tx1 ty1 tx2 ty2) thing
      (let ((nx (snap-viewport x1 x2 tx1 tx2))
            (ny (snap-viewport y1 y2 ty1 ty2)))
        (unless (and (= x1 nx) (= y1 ny))
          (scroll-extent pane nx ny))))))

(defun scroll-extent/page (pane thing)
  (with-bounding-rectangle* (x1 y1 nil y2) (sheet-visible-region pane)
    (with-bounding-rectangle* (nil ty1 nil ty2) thing
      (let ((ny (snap-viewport y1 y2 ty1 ty2)))
        (unless (= ny y1)
          (scroll-extent pane x1 ny))))))

(defun scroll-extent/line (pane thing)
  (with-bounding-rectangle* (x1 y1 x2 nil) (sheet-visible-region pane)
    (with-bounding-rectangle* (tx1 nil tx2 nil) thing
      (let ((nx (snap-viewport x1 x2 tx1 tx2)))
        (unless (= nx x1)
          (scroll-extent pane nx y1))))))


;;; LABEL PANE

(defclass label-pane (single-child-composite-pane)
  ((label
    :type string
    :initarg :label
    :accessor clime:label-pane-label)
   (alignment
    :type (member :bottom :top)
    :initarg :label-alignment
    :reader label-pane-label-alignment))
  (:default-initargs
   :align-y    :center
   :label-alignment :top
   :label ""))

(defmethod pane-default-text-style ((pane label-pane))
  (make-text-style :sans-serif nil nil))

(defmethod reinitialize-instance :after ((instance label-pane)
                                         &key (label nil label-supplied-p))
  (when label-supplied-p
    (setf (clime:label-pane-label instance) label)))

(defmethod (setf clime:label-pane-label) :after (new-value (pane label-pane))
  (declare (ignore new-value))
  (when (if-let ((requirements (pane-space-requirement pane)))
          (progn
            (setf (pane-space-requirement pane) nil)
            (not (space-requirement-equal requirements (compose-space pane))))
          t)
    (change-space-requirements pane))
  (dispatch-repaint pane (sheet-region pane)))

(defmacro labelling ((&rest options &key label label-alignment &allow-other-keys)
                     &body contents)
  (declare (ignore label label-alignment))
  `(make-pane 'label-pane ,@options :contents (list ,@contents)))

(defun label-pane-margins (pane)
  (let* ((alignment (label-pane-label-alignment pane))
         (label (label-text (clime:label-pane-label pane)))
         (text-style (pane-text-style pane))
         (line-height (text-style-ascent text-style pane))
         (m0 2)
         (2m0 (* 2 m0)))
    (multiple-value-bind (text-width text-height)
        (if (label-picture-size label)
            (label-picture-size label)
            (text-size pane label :text-style text-style))
      (let ((horizontal-inner-margin (if (sheet-child pane)
                                         (+ line-height 2m0)
                                         0)))
        (values
         ;; Margins of inner sheet region.
         horizontal-inner-margin
         (+ (if (eq alignment :top) text-height line-height) 2m0)
         horizontal-inner-margin
         (+ (if (eq alignment :bottom) text-height line-height) 2m0)
         ;; Offsets and dimensions of label text.
         m0 text-width text-height
         ;; Margin of surrounding border.
         (+ m0 (/ line-height 2)))))))

(defmethod compose-space ((pane label-pane) &key (width 100) (height 100))
  (multiple-value-bind (right top left bottom
                        text-offset text-width text-height)
      (label-pane-margins pane)
    (let* ((padded-width (+ text-width (* 2 text-offset)))
           (padded-height (+ text-height (* 2 text-offset))))
      (if-let ((child (sheet-child pane)))
        (let ((sr2 (compose-space child :width (- width left right)
                                        :height (- height top bottom))))
          (make-space-requirement
           :width      (+ left right (max padded-width (space-requirement-width sr2)))
           :min-width  (+ left right (max padded-width (space-requirement-min-width sr2)))
           :max-width  (+ left right (max padded-width (space-requirement-max-width sr2)))
           :height     (+ top bottom (space-requirement-height sr2))
           :min-height (+ top bottom (space-requirement-min-height sr2))
           :max-height (+ top bottom (space-requirement-max-height sr2))))
        (make-space-requirement :width padded-width
                                :min-width padded-width
                                :height padded-height
                                :min-height padded-height
                                :max-height padded-height)))))

(defmethod allocate-space ((pane label-pane) width height)
  (when-let ((child (sheet-child pane)))
    (multiple-value-bind (left top right bottom) (label-pane-margins pane)
      (let ((x0 left)
            (y0 top)
            (ws (- (- width right) left))
            (hs (- (- height bottom) top)))
       (layout-child child :expand :expand x0 y0 ws hs)))))

(defmethod handle-repaint ((pane label-pane) region)
  (declare (ignore region))
  (let* ((region (sheet-region pane))
         (align-x (pane-align-x pane))
         (label (label-text (clime:label-pane-label pane))))
    (with-bounding-rectangle* (x1 y1 x2 y2) region
      (multiple-value-bind (ileft itop iright ibottom
                            text-offset text-width text-height
                            border-margin)
          (label-pane-margins pane)
        (declare (ignore itop ibottom))
        (multiple-value-bind (text-pivot-x text-pivot-y dx)
            (values (ecase align-x
                      (:left (+ x1 ileft text-offset))
                      (:right (- x2 iright text-offset))
                      (:center (/ (- x2 x1) 2)))
                    (ecase (label-pane-label-alignment pane)
                      (:top    (+ y1 text-offset))
                      (:bottom (- y2 text-offset text-height)))
                    (ecase align-x
                      (:left 0)
                      (:right (- text-width))
                      (:center (- (/ text-width 2)))))
          ;; Draw label.
          (if (label-picture-size label)
              (draw-label-picture pane label (round (+ text-pivot-x dx)) (round text-pivot-y))
              (draw-text* pane label text-pivot-x text-pivot-y
                          :align-x align-x :align-y :top))
          ;; Draw border around child without drawing over the label text.
          (when (sheet-child pane)
            (let* ((text-x (+ text-pivot-x dx))
                   (text-region (make-rectangle* text-x
                                                 text-pivot-y
                                                 (+ text-x text-width)
                                                 (+ text-pivot-y text-height))))
              (with-drawing-options
                  (pane :clipping-region (region-difference region text-region))
                (draw-bordered-rectangle* pane
                                          (+ x1 border-margin) (+ y1 border-margin)
                                          (- x2 border-margin) (- y2 border-margin)
                                          :style :groove)))))))))

;;; Mixin for panes which want the mouse wheel to scroll.

(defclass mouse-wheel-scroll-mixin () ())

(defparameter *mouse-scroll-distance* 4
  "Number of lines by which to scroll the window in response to the scroll wheel")

;;; TODO: Connect this with the scroller-pane motion
(defmethod scroll-quantum (pane)
  (declare (ignore pane))
  10)

(defun wheel-place (place rest distance first last)
  "The whole pixel from FIRST to LAST that the wheel reaches from PLACE, and the part of a pixel
that is left. REST was left by the step before. It is dropped where the direction turns."
  (let* ((rest (if (minusp (* rest distance)) 0 rest))
         (exact (+ (rational place) rest distance))
         (first (ceiling first))
         (last (floor last)))
    (cond ((< last first) (values place 0))
          ((<= exact first) (values first 0))
          ((>= exact last) (values last 0))
          ((minusp (if (zerop distance) rest distance)) (ceiling exact))
          (t (floor exact)))))

(defun viewport-places (viewport)
  "Two lists, across and down: how far the origin of what VIEWPORT shows lies before the corner
of VIEWPORT, the least and the most that scrolling can make of it, and how far SCROLL-EXTENT takes
the contents to be scrolled, which is never beyond their edges."
  (let* ((child (sheet-child viewport))
         (transf (sheet-transformation child)))
    (multiple-value-bind (min-x max-x min-y max-y width height from-left from-top)
        (scroller-pane/scroll-boundaries viewport)
      (declare (ignore min-x min-y width height))
      (with-bounding-rectangle* (left top) (transform-region transf (sheet-region child))
        (multiple-value-bind (x y) (transform-position transf 0 0)
          (values (list (- x) (- left x) (+ (- left x) max-x) from-left)
                  (list (- y) (- top y) (+ (- top y) max-y) from-top)))))))

;;; Distances are specified in the viewport coordinates. -- jd 2021-03-17
;;; Only a pane that moves by whole pixels keeps what it shows, see MOVE-PIXELS.
(defun scroll-sheet (sheet horizontal vertical)
  (when-let ((viewport (pane-viewport sheet)))
    (let ((step (rationalize (* *mouse-scroll-distance* (scroll-quantum sheet))))
          (rests (viewport-wheel-rests viewport)))
      (flet ((turn (places rest distance)
               (destructuring-bind (place first last scrolled) places
                 (multiple-value-bind (whole rest)
                     (wheel-place place rest (* step (rationalize distance)) first last)
                   (values whole rest (- whole first scrolled))))))
        (destructuring-bind (rest-x rest-y)
            (if (eq (first rests) sheet) (rest rests) '(0 0))
          (multiple-value-bind (across down) (viewport-places viewport)
            (multiple-value-bind (x rest-x dx) (turn across rest-x horizontal)
              (multiple-value-bind (y rest-y dy) (turn down rest-y vertical)
                (unless (and (= x (first across)) (= y (first down)))
                  (multiple-value-call #'scroll-extent sheet
                    (untransform-position (sheet-delta-transformation sheet viewport) dx dy)))
                (multiple-value-bind (across down) (viewport-places viewport)
                  (when (and (coordinate= x (first across)) (coordinate= y (first down)))
                    (setf (viewport-wheel-rests viewport) (list sheet rest-x rest-y))))))))))))

(defmethod handle-event ((sheet mouse-wheel-scroll-mixin)
                         (event pointer-scroll-event))
  (if (zerop (event-modifier-state event))
      (when-let ((viewport (pane-viewport sheet)))
        (scroll-sheet (sheet-child viewport)
                      (pointer-event-delta-x event)
                      (pointer-event-delta-y event)))
      (call-next-method)))

(defmethod handle-event ((viewport viewport-pane)
                         (event pointer-scroll-event))
  (if (zerop (event-modifier-state event))
      (scroll-sheet (sheet-child viewport)
                    (pointer-event-delta-x event)
                    (pointer-event-delta-y event))
      (call-next-method)))
