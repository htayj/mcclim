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
(define-gesture-name :menu-first :keyboard (:home))
(define-gesture-name :menu-last  :keyboard (:end))
(define-gesture-name :menu-enter :keyboard (#\return))
(define-gesture-name :menu-enter :keyboard (#\space) :unique nil)

;;; A menu that is higher than its place on the screen

(defparameter *menu-arrow-height* 12)

(defclass menu-arrow-pane (sheet-leaf-mixin basic-gadget)
  ((direction :initarg :direction :reader menu-arrow-direction)
   (timer :initform nil :accessor menu-arrow-timer
          :documentation "The qualifier of the timer events that scroll, or NIL."))
  (:documentation "Shows that items are hidden behind this edge. The menu scrolls while the pointer
stays here."))

(defclass menu-scroll-pane (multiple-child-composite-pane)
  ((rack :initarg :rack :reader menu-scroll-pane-rack)
   (scroller :reader menu-scroll-pane-scroller)
   (arrows :reader menu-scroll-pane-arrows))
  (:documentation "Scrolls the items of a menu that have been higher than their place."))

(defmethod initialize-instance :after ((pane menu-scroll-pane) &key)
  (with-slots (rack scroller arrows) pane
    (setf scroller (scrolling (:scroll-bars nil) rack)
          arrows (loop for direction in '(:up :down)
                       collect (make-pane 'menu-arrow-pane :direction direction)))
    (dolist (child (cons scroller arrows))
      (sheet-adopt-child pane child))))

(defun menu-fits-p (contents height)
  (<= (space-requirement-height (compose-space contents)) (+ height 1/100)))

(defun lower-menu-requirement (requirement)
  "REQUIREMENT for a menu that may be lower than its items."
  (multiple-value-bind (width min-width max-width height)
      (space-requirement-components requirement)
    (make-space-requirement :width width :min-width min-width :max-width max-width
                            :height height :max-height height
                            :min-height (min height (* 4 *menu-arrow-height*)))))

(defmethod compose-space ((pane menu-scroll-pane) &key width height)
  (declare (ignore width height))
  (lower-menu-requirement (compose-space (menu-scroll-pane-rack pane))))

(defmethod allocate-space ((pane menu-scroll-pane) width height)
  (let* ((scrollsp (not (menu-fits-p (menu-scroll-pane-rack pane) height)))
         (edge (if scrollsp *menu-arrow-height* 0)))
    (loop for arrow in (menu-scroll-pane-arrows pane)
          for y in (list 0 (- height edge))
          do (when scrollsp
               (move-and-resize-sheet arrow 0 y width edge))
             (setf (sheet-enabled-p arrow) scrollsp))
    (layout-child (menu-scroll-pane-scroller pane)
                  :expand :expand 0 edge width (- height (* 2 edge)))))

(defclass menu-border-pane (raised-pane) ()
  (:documentation "The border of the items of a menu. Most menus fit, so what scrolls the items
is put around them when they do not fit for the first time."))

(defmethod compose-space ((pane menu-border-pane) &key width height)
  (declare (ignore width height))
  (lower-menu-requirement (call-next-method)))

(defmethod allocate-space :before ((pane menu-border-pane) width height)
  (declare (ignore width))
  (let ((contents (sheet-child pane)))
    (unless (or (typep contents 'menu-scroll-pane)
                (menu-fits-p contents (- height (* 2 (border-pane-width pane)))))
      (sheet-disown-child pane contents)
      (with-look-and-feel-realization ((frame-manager (pane-frame pane)) (pane-frame pane))
        (sheet-adopt-child pane (make-pane 'menu-scroll-pane :rack contents))))))

(defun menu-scroll-pane-of (sheet)
  "The pane that scrolls the menu that SHEET belongs to, or NIL."
  (loop for ancestor = sheet then (sheet-parent ancestor)
        while ancestor
        when (typep ancestor 'menu-scroll-pane)
          return ancestor))

(defun shown-menu-lines (rack)
  "The top and the bottom of the part of the items that shows."
  (with-bounding-rectangle* (:y1 top :y2 bottom)
      (or (pane-viewport-region rack) (sheet-region rack))
    (values top bottom)))

(defun menu-line-edges (line)
  (with-bounding-rectangle* (:y1 top :y2 bottom)
      (transform-region (sheet-transformation line) (sheet-region line))
    (values top bottom)))

(defun menu-items-hidden-p (pane direction)
  (multiple-value-bind (top bottom) (shown-menu-lines (menu-scroll-pane-rack pane))
    (ecase direction
      (:up (< 1/2 top))
      (:down (< (+ bottom 1/2) (bounding-rectangle-height (menu-scroll-pane-rack pane)))))))

(defun follow-open-submenus (rack)
  "Move the submenus that are open to their items, which have moved. Close those whose item is gone."
  (dolist (button (sheet-children rack))
    (when (and (typep button 'menu-button-submenu-pane) (gadget-armed-p button))
      (multiple-value-bind (top bottom) (shown-menu-lines rack)
        (multiple-value-bind (y1 y2) (menu-line-edges button)
          (cond ((< (+ top 1/2) y2 (+ bottom (- y2 y1) -1/2))
                 (place-submenu button (frame-top-level-sheet (submenu-frame button)))
                 (follow-open-submenus (submenu-pane button)))
                (t
                 (disarm-gadget button))))))))

(defun scroll-menu-to (pane y)
  "Put the items of PANE at Y at the upper edge."
  (scroll-extent (menu-scroll-pane-rack pane) 0 y)
  (follow-open-submenus (menu-scroll-pane-rack pane))
  (dolist (arrow (menu-scroll-pane-arrows pane))
    (dispatch-repaint arrow +everywhere+)))

(defun scroll-menu (pane direction &optional (count 1))
  "Show COUNT more items in DIRECTION, as far as there are any."
  (loop repeat count
        while (menu-items-hidden-p pane direction)
        do (multiple-value-bind (top bottom) (shown-menu-lines (menu-scroll-pane-rack pane))
             (let ((lines (sheet-children (menu-scroll-pane-rack pane))))
               (ecase direction
                 (:up
                  (scroll-menu-to
                   pane (loop for line in lines
                              for y = (menu-line-edges line)
                              when (< y (- top 1/2))
                                maximize (floor y))))
                 (:down
                  (scroll-menu-to
                   pane (- (loop for line in lines
                                 for y = (nth-value 1 (menu-line-edges line))
                                 when (< (+ bottom 1/2) y)
                                   minimize (ceiling y))
                           (- bottom top)))))))))

(defun show-menu-button (button)
  "Scroll the menu of BUTTON as little as needed to show all of BUTTON."
  (when-let ((pane (menu-scroll-pane-of button)))
    (multiple-value-bind (top bottom) (shown-menu-lines (menu-scroll-pane-rack pane))
      (multiple-value-bind (y1 y2) (menu-line-edges button)
        (cond ((< y1 (- top 1/2))
               (scroll-menu-to pane (floor y1)))
              ((< (+ bottom 1/2) y2)
               (scroll-menu-to pane (- (ceiling y2) (- bottom top)))))))))

(defun point-at-moved-items (pane)
  "Tell the sheet that is under the pointer now. The window system sees no motion."
  (let ((sheet (sheet-mirrored-ancestor pane)))
    (when-let ((event (synthesize-pointer-motion-event (port pane) (port-pointer (port pane))
                                                       sheet)))
      (let ((x (pointer-event-x event)) (y (pointer-event-y event)))
        (loop for child = (child-containing-position sheet x y)
              while child
              do (setf (values x y) (map-sheet-position-to-child child x y)
                       sheet child))
        (queue-event sheet (make-instance 'pointer-motion-event
                                          :sheet sheet
                                          :x (pointer-event-native-x event)
                                          :y (pointer-event-native-y event)
                                          :pointer (pointer-event-pointer event)
                                          :modifier-state (event-modifier-state event)
                                          :button-state (pointer-button-state
                                                         (pointer-event-pointer event))))))))

;;; An inactive gadget ignores its events, but the menu around it scrolls. The wheel can turn just
;;; before the menu closes, and then its event comes when the menu has no port any more.
(defmethod handle-event :around ((gadget basic-gadget) (event pointer-scroll-event))
  (let ((pane (menu-scroll-pane-of gadget))
        (delta (pointer-event-delta-y event)))
    (cond ((null pane)
           (call-next-method))
          ((and (port pane) (not (zerop delta)))
           (scroll-menu pane (if (plusp delta) :down :up)
                        (max 1 (round (* 3 (abs delta)))))
           (point-at-moved-items pane)))))

(defmethod handle-repaint ((arrow menu-arrow-pane) region)
  (declare (ignore region))
  (with-bounding-rectangle* (x1 y1 x2 y2) arrow
    (draw-rectangle* arrow x1 y1 x2 y2 :ink (pane-background arrow))
    (when (menu-items-hidden-p (menu-scroll-pane-of arrow) (menu-arrow-direction arrow))
      (let ((x (/ (+ x1 x2) 2))
            (tip (+ y1 3))
            (base (- y2 3)))
        (when (eq :down (menu-arrow-direction arrow))
          (rotatef tip base))
        (draw-polygon* arrow (list (- x 6) base (+ x 6) base x tip)
                       :ink (pane-foreground arrow))))))

(defun scroll-while-pointed-at (arrow delay)
  (schedule-timer-event arrow (setf (menu-arrow-timer arrow) (list arrow)) delay))

(defmethod handle-event ((arrow menu-arrow-pane) (event timer-event))
  (let ((pane (menu-scroll-pane-of arrow)))
    (when (and (eq (timer-event-qualifier event) (menu-arrow-timer arrow))
               (menu-items-hidden-p pane (menu-arrow-direction arrow)))
      (scroll-menu pane (menu-arrow-direction arrow))
      (scroll-while-pointed-at arrow 7/100))))

(defun start-menu-bar (menu-bar active-button)
  ;; We add this trampoline to escape the tracking-pointer context when the
  ;; button is pressed. Only after that we invoke the callback.
  (when-let ((window (catch 'button-pressed
                       (%start-menu-bar menu-bar active-button))))
    (with-slots (label client id) window
      (value-changed-callback window client id label))))

(defun %start-menu-bar (menu-bar active-button
                        &aux (first-release t) (frame (pane-frame menu-bar)) (arrow nil))
  (unwind-protect (tracking-pointer (menu-bar :multiple-window t)
                    (:pointer-button-press
                     (window)
                     (when (typep window 'menu-button-pane)
                       (arm-gadget window)
                       (setf active-button window)))
                    (:pointer-button-release
                     (window)
                     (cond
                       ((typep window 'menu-arrow-pane)
                        (scroll-menu (menu-scroll-pane-of window) (menu-arrow-direction window)))
                       (t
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
                        (setf active-button window))))
                    (:pointer-motion
                     (window event)
                     (let ((new (and (typep window 'menu-arrow-pane)
                                     (not (typep event 'pointer-exit-event))
                                     window)))
                       (unless (eq new arrow)
                         (when arrow
                           (setf (menu-arrow-timer arrow) nil))
                         (when new
                           (scroll-while-pointed-at new 3/10))
                         (setf arrow new)))
                     (cond ((or (typep event 'pointer-exit-event)
                                (not (typep window 'menu-button-pane)))
                            (when (typep active-button 'menu-button-leaf-pane)
                              (disarm-gadget active-button)))
                           (t
                            (cond ((gadget-armed-p window)
                                   (mapc #'disarm-gadget (menu-buttons window)))
                                  ((gadget-active-p window)
                                   (arm-gadget window))
                                  (t
                                   (disarm-siblings window)))
                            (setf active-button window))))
                    (:keyboard
                     (event)
                     ;; Scrolling can close the submenu that the last button is in.
                     (loop for client = (gadget-client active-button)
                           until (or (application-frame-p client) (gadget-armed-p client))
                           do (setf active-button client))
                     (labels ((go-top ()
                                (let ((client (gadget-client active-button)))
                                  (if (application-frame-p client)
                                      (mapc #'disarm-gadget (menu-buttons active-button))
                                      (progn
                                        (setf active-button client)
                                        (go-top)))))
                              (go-parent ()
                                (let ((client (gadget-client active-button))
                                      (active active-button))
                                  (unless (application-frame-p client)
                                    (setf active-button client)
                                    (arm-gadget client)
                                    (mapc #'disarm-gadget (menu-buttons client))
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
    (when arrow
      (setf (menu-arrow-timer arrow) nil))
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
    (disarm-siblings button)
    (show-menu-button button))
  ;; Show the sub-menu frame
  (:method ((button menu-button-submenu-pane))
    (call-next-method)
    (let ((fm (frame-manager (pane-frame button)))
          (sf (submenu-frame button)))
      (adopt-frame fm sf)
      (when (pane-viewport (submenu-pane button))
        (scroll-extent (submenu-pane button) 0 0))
      (place-submenu button (frame-top-level-sheet sf))
      (enable-frame sf))))

(defun place-submenu (button window)
  "Put the WINDOW of a submenu below BUTTON or right of it, or on its other side if there is no
room, and on the screen. It is not higher than the place that it has there."
  (let* ((graft (graft window))
         (max-x (graft-width graft))
         (max-y (graft-height graft)))
    (with-bounding-rectangle* (x1 y1 x2 y2)
        (transform-region (sheet-delta-transformation button nil) (sheet-region button))
      (multiple-value-bind (width height) (bounding-rectangle-size window)
        (let ((room (if (typep (sheet-parent button) 'hrack-pane)
                        (max (- max-y y2) y1)
                        max-y)))
          (when (< room height)
            (setf height (max (floor room) (* 6 *menu-arrow-height*)))))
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
            (place-menu-window window (on-screen x width max-x) (on-screen y height max-y)
                               width height)))))))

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
    (flet ((menu-context-p (context)
             (presentation-subtypep 'menu-item (input-context-type context))))
      (throw-object-ptype item 'menu-item
                          :input-context (remove-if #'menu-context-p *input-context*))
      (when (and (notany #'menu-context-p *input-context*)
                 (typing-argument-p frame))
        (let ((command (extract-menu-item-command item nil)))
          (when (and command (command-enabled (command-name command) frame))
            (queue-command-after-line frame command)))))))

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
                (border (make-pane 'menu-border-pane :contents (list rack)))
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
