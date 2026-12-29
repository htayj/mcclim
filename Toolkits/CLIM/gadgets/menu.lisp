;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2000, 2014 by Robert Strandh <robert.strandh@gmail.com>
;;;  (c) copyright 2020 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Implementation of the portable menu bar.
;;;

(in-package #:clim-internals)

(defclass menu-bar (pane)
  ((command-table :initarg :command-table
                  :initform nil
                  :reader menu-bar-command-table)
   (button-text-style :initarg :text-style
                      :initform nil
                      :reader menu-bar-text-style)))

(defclass hmenu-pane (menu-bar hrack-pane) ())
(defclass vmenu-pane (menu-bar vrack-pane) ())

(define-abstract-pane-mapping 'menu-bar 'hmenu-pane)

(defun make-menu-buttons (table client &optional text-style)
  (setf table (find-command-table table))
  (collect (items)
    (map-over-command-table-menu-items
     (lambda (name keystroke item)
       (declare (ignore name keystroke))
       (items (make-menu-button-from-menu-item item client text-style)))
     table
     :inherited (inherit-menu table))
    (items +fill+)))

(defun make-menu-bar (command-table client class)
  (let ((menu-bar (make-pane class)))
    (update-menu-bar menu-bar client command-table)
    menu-bar))

(defmethod initialize-instance :after
    ((pane hmenu-pane) &key command-table (contents nil contents-p))
  (declare (ignore contents))
  (when (and command-table (not contents-p))
    (update-menu-bar pane (pane-frame pane) command-table)))

(defun update-menu-bar (menu-bar client command-table)
  (assert menu-bar)
  (changing-space-requirements ()
    (setf (slot-value menu-bar 'command-table) command-table)
    (setf (%pane-contents menu-bar)
          (and command-table
               (make-menu-buttons command-table client
                                  (menu-bar-text-style menu-bar))))
    (change-space-requirements menu-bar))
  (dispatch-repaint menu-bar +everywhere+))

(defmethod (setf menu-bar-command-table) (command-table (menu-bar menu-bar))
  (setf (slot-value menu-bar 'command-table) command-table))

(defmethod (setf menu-bar-command-table) (command-table (menu-bar hmenu-pane))
  (update-menu-bar menu-bar (pane-frame menu-bar) command-table)
  command-table)

(defun menu-buttons (client)
  (when-let ((rack (typecase client
                     (application-frame (frame-menu-bar-pane client))
                     (menu-button-submenu-pane (submenu-pane client))
                     (otherwise nil))))
    ;; Composite panes adopt children in order, so they are in reverse order.
    (remove-if-not (lambda (elt) (typep elt 'menu-button-pane))
                   (reverse (sheet-children rack)))))

(defun menu-children (client)
  (remove-if-not #'gadget-active-p (menu-buttons client)))

(defun next-menu-button (button &key backwards)
  "The next active button of the menu of BUTTON, which can be BUTTON itself, or NIL."
  (let* ((buttons (menu-buttons (gadget-client button)))
         (ordered (if backwards (reverse buttons) buttons))
         (rest (member button ordered)))
    (find-if #'gadget-active-p (append (rest rest) (ldiff ordered (rest rest))))))

;;; This function is called when a command has been enabled or disabled for the
;;; frame. -- jd 2021-03-03
(defun menu-bar-refresh-command (frame command-name enabledp)
  (declare (ignore command-name enabledp))
  (when-let ((menu-bar (frame-menu-bar-pane frame)))
    (dispatch-repaint menu-bar +everywhere+)))

(define-gesture-name :menu-exit  :keyboard (:escape))
(define-gesture-name :menu-left  :keyboard (:left))
(define-gesture-name :menu-right :keyboard (:right))
(define-gesture-name :menu-up    :keyboard (:up))
(define-gesture-name :menu-down  :keyboard (:down))
(define-gesture-name :menu-enter :keyboard (#\return))
(define-gesture-name :menu-enter :keyboard (#\space) :unique nil)

(defun start-menu-bar (menu-bar active-button)
  ;; We add this trampoline to escape the tracking-pointer context when the
  ;; button is pressed. Only after that we invoke the callback.
  (when-let ((window (catch 'button-pressed
                       (%start-menu-bar menu-bar active-button))))
    (with-slots (label client id) window
      (value-changed-callback window client id label))))

(defun %start-menu-bar (menu-bar active-button
                        &aux (first-release t) (frame (pane-frame menu-bar)))
  (unwind-protect (tracking-pointer (menu-bar :multiple-window t)
                    (:pointer-button-press
                     (window)
                     (when (typep window 'menu-button-pane)
                       (arm-gadget window)
                       (setf active-button window)))
                    (:pointer-button-release
                     (window)
                     (typecase window
                       (menu-button-leaf-pane
                        (when (gadget-armed-p window)
                          (throw 'button-pressed window)))
                       (menu-button-submenu-pane
                        (if (gadget-armed-p window)
                            (unless first-release
                              (when (eq frame (gadget-client window))
                                (return-from %start-menu-bar)))
                            (arm-gadget window)))
                       (otherwise
                        (return-from %start-menu-bar)))
                     (setf first-release nil)
                     (setf active-button window))
                    (:pointer-motion
                     (window event)
                     (cond ((or (typep event 'pointer-exit-event)
                                (not (typep window 'menu-button-pane)))
                            (when (typep active-button 'menu-button-leaf-pane)
                              (disarm-gadget active-button)))
                           (t
                            (cond ((gadget-armed-p window)
                                   (mapc #'disarm-gadget (menu-children window)))
                                  ((gadget-active-p window)
                                   (arm-gadget window))
                                  (t
                                   (disarm-siblings window)))
                            (setf active-button window))))
                    (:keyboard
                     (event)
                     (labels ((go-top ()
                                (let ((client (gadget-client active-button)))
                                  (if (application-frame-p client)
                                      (mapc #'disarm-gadget (menu-children active-button))
                                      (progn
                                        (setf active-button client)
                                        (go-top)))))
                              (go-parent ()
                                (let ((client (gadget-client active-button))
                                      (active active-button))
                                  (unless (application-frame-p client)
                                    (setf active-button client)
                                    (arm-gadget client)
                                    (mapc #'disarm-gadget (menu-children client))
                                    (unless (eq (box-layout-orientation (sheet-parent active))
                                                (box-layout-orientation (sheet-parent client)))
                                      (go-previous)))))
                              (go-child ()
                                (if-let ((child (first (menu-children active-button))))
                                  (progn
                                    (setf active-button child)
                                    (arm-gadget child))
                                  (progn
                                    (go-top)
                                    (go-next))))
                              (go-next ()
                                (when-let ((next (next-menu-button active-button)))
                                  (setf active-button next)
                                  (arm-gadget next)))
                              (go-previous ()
                                (when-let ((next (next-menu-button active-button
                                                                   :backwards t)))
                                  (setf active-button next)
                                  (arm-gadget next)))
                              (enter ()
                                (etypecase active-button
                                  (menu-button-leaf-pane
                                   (if (gadget-armed-p active-button)
                                       (throw 'button-pressed active-button)
                                       (arm-gadget active-button)))
                                  (menu-button-submenu-pane
                                   (when-let ((child (first (menu-children active-button))))
                                     (arm-gadget child)
                                     (setf active-button child))))))
                       (when (typep event 'key-press-event)
                         (gesture-case event
                           (:menu-exit
                            (return-from %start-menu-bar))
                           (:menu-enter
                            (enter))
                           (:menu-left
                            ;; sheet parent is the layout
                            (ecase (box-layout-orientation (sheet-parent active-button))
                              (:horizontal (go-previous))
                              (:vertical (go-parent))))
                           (:menu-right
                            (ecase (box-layout-orientation (sheet-parent active-button))
                              (:horizontal (go-next))
                              (:vertical (go-child))))
                           (:menu-up
                            (ecase (box-layout-orientation (sheet-parent active-button))
                              (:horizontal (go-parent))
                              (:vertical (go-previous))))
                           (:menu-down
                            (ecase (box-layout-orientation (sheet-parent active-button))
                              (:horizontal (go-child))
                              (:vertical (go-next)))))))))
    (loop for child in (sheet-children menu-bar)
          do (disarm-gadget child))))

(defclass menu-button-submenu-pane (menu-button-pane)
  ((submenu-pane :reader submenu-pane)
   (submenu-items :reader submenu-items)
   (submenu-frame :reader submenu-frame)))

;;; These methods are responsible for ensuring enough space for a marker, that
;;; shows a triangle at the right edge (visual clue that it may be expanded).
(let* ((left-padding 10)
       (widget-size  5)
       (right-padding 4)
       (widget-width widget-size)
       (widget-height (* 2 widget-size))
       (total-width (+ left-padding widget-width right-padding))
       (total-height widget-height))

  (defmethod compose-space ((gadget menu-button-submenu-pane) &key width height)
    (declare (ignorable width height))
    (when (typep (sheet-parent gadget) 'hmenu-pane)
      (return-from compose-space (call-next-method)))
    (multiple-value-bind (width min-width max-width height min-height max-height)
        (space-requirement-components (call-next-method))
      (declare (ignorable max-width))
      (make-space-requirement :min-width (+ min-width total-width)
                              :width (+ width total-width)
                              :max-width +fill+
                              :min-height (max min-height total-height)
                              :height (max height total-height)
                              :max-height (max max-height total-height))))

  (defmethod handle-repaint ((gadget menu-button-submenu-pane) region)
    (declare (ignore region))
    (call-next-method)
    (when (typep (sheet-parent gadget) 'hmenu-pane)
      (return-from handle-repaint))
    (with-bounding-rectangle* (x1 y1 x2 y2) (sheet-region gadget)
      (when (and (> (- x2 x1) total-width)
                 (> (- y2 y1) total-height))
        (let* ((center (/ (+ y1 y2) 2))
               (vbase (- center (/ widget-height 2)))
               (hbase (+ (- x2 total-width) left-padding))
               (shape (list hbase vbase
                            (+ hbase widget-size) (+ vbase widget-size)
                            hbase (+ vbase (* 2 widget-size)))))
          (draw-polygon* gadget shape))))))

(defclass menu-button-leaf-pane (menu-button-pane)
  ((command-name :initform nil :initarg :command-name)))

(defmethod gadget-active-p ((gadget menu-button-leaf-pane))
  (if-let ((command-name (slot-value gadget 'command-name)))
    (let* ((frame (pane-frame gadget))
           (table (frame-table-under-dialog frame)))
      (and (if table
               (command-enabled command-name frame table)
               (command-enabled command-name frame))
           (call-next-method)))
    (call-next-method)))

(defmethod pane-popup-panes ((pane menu-button-submenu-pane))
  (list (frame-panes (submenu-frame pane))))

(defmethod gadget-active-p ((gadget menu-button-submenu-pane))
  (let* ((submenu (submenu-pane gadget))
         (command-table (and submenu (menu-bar-command-table submenu))))
    (and (or (null command-table)
             (command-menu-enabled command-table (pane-frame gadget)))
         (call-next-method))))

(defclass menu-divider-leaf-pane (sheet-leaf-mixin basic-gadget)
  ((label :initform nil :initarg :label)))

(defmethod compose-space ((gadget menu-divider-leaf-pane) &key width height)
  (declare (ignorable width height))
  (if-let ((label (slot-value gadget 'label)))
    (multiple-value-bind (width height)
        (text-size gadget label :text-style (pane-text-style gadget))
      (ecase (box-layout-orientation (sheet-parent gadget))
        (:vertical
         (make-space-requirement :min-width (+ width 4) :min-height (+ height 2)))
        (:horizontal
         (make-space-requirement :min-width (+ width 6) :min-height (+ height 8)))))
    (make-space-requirement :min-width 1 :min-height 1)))

(defmethod handle-repaint ((pane menu-divider-leaf-pane) region)
  (declare (ignore region))
  (call-next-method)
  (let ((orientation (box-layout-orientation (sheet-parent pane)))
        (line-ink +dark-grey+))
    (with-bounding-rectangle* (x1 y1 x2 y2) (sheet-region pane)
      (if-let ((label (slot-value pane 'label)))
        (let ((text-style (pane-text-style pane)))
          (multiple-value-bind (width height fx fy baseline)
              (text-size pane label :text-style text-style)
            (declare (ignore height fx fy))
            (ecase orientation
              (:vertical
               (let ((tx0 (+ x1 (/ (- (- x2 x1) width) 2)))
                     (ty0 (+ 1 y1 baseline)))
                 (draw-line* pane tx0 (1+ ty0) (+ tx0 width) (1+ ty0) :ink line-ink)
                 (draw-text* pane label tx0 ty0 :text-style text-style)))
              (:horizontal
               (draw-text* pane label (+ x1 2) (- y2 4)
                           :text-style text-style
                           :align-y :bottom)))))
        (ecase orientation
          (:vertical   (draw-line* pane x1 y1 x2 y1 :ink line-ink))
          (:horizontal (draw-line* pane x1 y1 x1 y2 :ink line-ink)))))))

(defmethod handle-event ((pane menu-button-pane) (event pointer-button-press-event))
  (arm-gadget pane)
  (start-menu-bar (sheet-parent pane) pane))

(defun disarm-siblings (button)
  (mapc #'disarm-gadget (remove button (sheet-children (sheet-parent button)))))

(defgeneric arm-menu-button-callback (button)
  (:method ((button menu-button-pane))
    (disarm-siblings button))
  ;; Show the sub-menu frame
  (:method ((button menu-button-submenu-pane))
    (call-next-method)
    (let ((fm (frame-manager (pane-frame button)))
          (sf (submenu-frame button)))
      (adopt-frame fm sf)
      (place-submenu button (frame-top-level-sheet sf))
      (enable-frame sf))))

(defun place-submenu (button window)
  "Put the WINDOW of a submenu below BUTTON or right of it, or on its other side if there is no
room, and on the screen as far as possible."
  (let* ((graft (graft window))
         (max-x (graft-width graft))
         (max-y (graft-height graft)))
    (with-bounding-rectangle* (x1 y1 x2 y2)
        (transform-region (sheet-delta-transformation button nil) (sheet-region button))
      (multiple-value-bind (width height) (bounding-rectangle-size window)
        (flet ((beside (before after length limit)
                 (if (or (<= (+ after length) limit) (< before length))
                     after
                     (- before length)))
               (on-screen (start length limit)
                 (max 0 (min start (- limit length)))))
          (multiple-value-bind (x y)
              (if (typep (sheet-parent button) 'hrack-pane)
                  (values x1 (beside y1 y2 height max-y))
                  (values (beside x1 x2 width max-x) y1))
            (place-menu-window window (on-screen x width max-x) (on-screen y height max-y))))))))

(defgeneric disarm-menu-button-callback (button)
  (:method ((button menu-button-pane)))
  ;; Show sub-menu frames
  (:method ((button menu-button-submenu-pane))
    ;; Disarm all children.
    (mapc #'disarm-gadget (menu-buttons button))
    ;; Hide the sub-menu frame.
    (let* ((sf (submenu-frame button))
           (fm (frame-manager sf)))
      (disown-frame fm sf))))

;;; An item of a menu bar stands for a command of FRAME. It is not an answer to a
;;; menu that is open, which accepts its own items, nor to a dialog with a frame of
;;; its own that FRAME waits for.
(defun choose-menu-bar-item (item frame)
  (when (or (null *top-level-frame*) (eq frame *top-level-frame*))
    (throw-object-ptype item 'menu-item
                        :input-context
                        (remove-if (lambda (context)
                                     (presentation-subtypep
                                      'menu-item (input-context-type context)))
                                   *input-context*))))

;;; Menu creation from command tables
(defun make-menu-button-from-menu-item (item client &optional default-text-style)
  (let* ((name (command-menu-item-name item))
         (type (command-menu-item-type item))
         (value (command-menu-item-value item))
         (item-text-style (command-menu-item-text-style item))
         (text-style (cond ((not (eq item-text-style *default-text-style*))
                            (merge-text-styles item-text-style default-text-style))
                           (default-text-style
                            (merge-text-styles default-text-style item-text-style))))
         (frame (typecase client
                  (application-frame client)
                  (pane (pane-frame client))
                  (otherwise *application-frame*)))
         (manager (frame-manager frame)))
    (flet ((make-sub-pane (class &rest initargs &key &allow-other-keys)
             (apply #'make-pane-1 manager frame class
                    :label name :client client :text-style text-style
                    initargs)))
      (case type
        (:divider
         (when text-style
           (setf text-style
                 (merge-text-styles text-style '(:sans-serif :roman :smaller))))
         (make-sub-pane 'menu-divider-leaf-pane))
        ((:command :function)
         (let* ((command (extract-menu-item-command item nil))
                (command-name (command-name command)))
           (make-sub-pane
            'menu-button-leaf-pane
            :value-changed-callback
            (lambda (gadget val)
              (declare (ignore gadget val))
              (choose-menu-bar-item item frame))
            :armed-callback 'arm-menu-button-callback
            :disarmed-callback 'disarm-menu-button-callback
            :active (command-enabled command-name frame)
            :command-name command-name)))
        (:action
         (make-sub-pane
          'menu-button-leaf-pane
          :value-changed-callback
          (lambda (gadget val)
            (declare (ignore gadget val))
            (funcall value item nil))
          :armed-callback 'arm-menu-button-callback
          :disarmed-callback 'disarm-menu-button-callback
          :active t
          :command-name nil))
        (:menu
         (let* ((sub-pane (make-sub-pane
                           'menu-button-submenu-pane
                           :armed-callback 'arm-menu-button-callback
                           :disarmed-callback 'disarm-menu-button-callback))
                (rack (make-menu-bar value sub-pane 'vmenu-pane))
                (border (make-pane 'raised-pane :contents (list rack)))
                (active (remove-if-not (lambda (elt)
                                         (and (typep elt 'menu-button-pane)
                                              (gadget-active-p elt)))
                                       ;; Composite panes adopt children in
                                       ;; order, so they are in reverse order.
                                       (reverse (sheet-children rack)))))
           (setf (slot-value sub-pane 'submenu-pane) rack
                 (slot-value sub-pane 'submenu-items) active
                 (slot-value sub-pane 'submenu-frame) (make-menu-frame border))
           sub-pane))
        (otherwise (error "Don't know how to create a menu button for ~W" type))))))
