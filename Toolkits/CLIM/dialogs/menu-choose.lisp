;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2002 by Alexey Dejneka (adejneka@comail.ru)
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Implementation of the MENU-CHOOSE function and surrounding
;;; machinery.
;;;

;;; Long time TODO (if someone wants to implement them - you are welcome):
;;;
;;; - Menu item options: :items, :type.
;;;
;;; - VIEW.
;;;
;;; - Caching.

;;; Mid time TODO:
;;;
;;; - Documentation.
;;;
;;; - Empty menu.

(in-package #:clim-internals)

;; Spec function.
(defgeneric menu-choose
    (items
     &key associated-window printer presentation-type default-item
     text-style label cache unique-id id-test cache-value cache-test
     max-width max-height n-rows n-columns x-spacing y-spacing row-wise
     cell-align-x cell-align-y scroll-bars pointer-documentation))

;; Spec function.
(defgeneric frame-manager-menu-choose
    (frame-manager items
     &key associated-window printer presentation-type default-item
     text-style label cache unique-id id-test cache-value cache-test
     max-width max-height n-rows n-columns x-spacing y-spacing row-wise
     cell-align-x cell-align-y scroll-bars pointer-documentation))

;; Spec function.
(defgeneric menu-choose-from-drawer
    (menu presentation-type drawer
     &key x-position y-position cache unique-id id-test cache-value cache-test
     leave-menu-visible default-presentation pointer-documentation menu-type))

(defgeneric adjust-menu-size-and-position (menu &key x-position y-position)
  (:documentation "Adjust the size of the menu so it fits
  properly on the screen with regards to the menu entries. `menu'
  should be the menu pane. This is an internal,
  non-specification-defined function."))

(defun menu-item-value (menu-item)
  (cond ((atom menu-item)
         menu-item)
        ((atom (cdr menu-item))
         (cdr menu-item))
        (t (getf (cdr menu-item) :value (car menu-item)))))

(defun menu-item-display (menu-item)
  (if (atom menu-item)
      menu-item
      (car menu-item)))

(defun menu-item-options (menu-item)
  (if (and (consp menu-item)
           (consp (cdr menu-item)))
      (cdr menu-item) ; XXX Remove :VALUE?
      nil))

(defun menu-item-option (menu-item option &optional default)
  (if (listp menu-item)
      (getf (menu-item-options menu-item) option default)
      default))

(defun print-menu-item (menu-item &optional (stream *standard-output*))
  (let ((style (getf (menu-item-options menu-item) :style '(nil nil nil))))
    (with-text-style (stream style)
      (if (menu-item-option menu-item :active t)
          (princ (menu-item-display menu-item) stream)
          (with-drawing-options (stream :ink (compose-over
                                                (compose-in
                                                  ; XXX it should be (MEDIUM-INK),
                                                  ; but CLX backend is too stupid.
                                                  ; -- APD, 2002-08-07
                                                  (medium-foreground stream)
                                                  (make-opacity 0.5))
                                                (medium-background stream)))
            (princ (menu-item-display menu-item) stream))))))

(defun menu-items-width (items item-printer item-style stream)
  "The width of the widest item that is no divider, and at least 50."
  (reduce #'max items
          :key (lambda (item)
                 (if (eq (menu-item-option item :type) :divider)
                     0
                     (bounding-rectangle-width
                      (with-output-to-output-record (stream)
                        (with-text-style (stream (menu-item-option item :style item-style))
                          (funcall item-printer item stream))))))
          :initial-value 50))

;; Spec function.
(defun draw-standard-menu
    (stream presentation-type items default-item
     &key item-printer (item-style '(:sans-serif nil nil))
     max-width max-height n-rows n-columns x-spacing y-spacing row-wise
     cell-align-x cell-align-y
     &aux default-presentation)
  "Returns the presentation of DEFAULT-ITEM, or NIL."
  (orf item-printer #'print-menu-item)
  (format-items items
                :stream stream
                :printer
                (lambda (item stream)
                  (ecase (menu-item-option item :type :item)
                    (:item
                     ;; This is a normal item, just output.
                     (let ((activep (menu-item-option item :active t)))
                       (with-presentation-type-decoded (name params options)
                           presentation-type
                         (let ((*allow-sensitive-inferiors* activep))
                           (with-text-style
                               (stream (menu-item-option item :style item-style))
                             (let ((presentation
                                     (with-output-as-presentation
                                         (stream
                                          item
                                          `((,name ,@params)
                                            :description ,(getf (menu-item-options item) :documentation)
                                            ,@options)
                                          :single-box t)
                                       (funcall item-printer item stream))))
                               (when (and default-item (eql item default-item))
                                 (setf default-presentation presentation))))))))
                    (:label
                     ;; This is a static label, it should not be
                     ;; mouse-sensitive, but not grayed out either.
                     (with-text-style (stream (menu-item-option item :style item-style))
                       (funcall item-printer item stream)))
                    (:divider
                     (draw-line* stream 0 0
                                 (or (menu-item-option item :width)
                                     (menu-items-width items item-printer item-style stream))
                                 0
                                 :line-thickness (menu-item-option item :thickness 1)
                                 :ink (menu-item-option item :ink *3d-dark-color*)))))
                :presentation-type nil
                :x-spacing x-spacing
                :y-spacing y-spacing
                :n-columns n-columns
                :n-rows n-rows
                :max-width max-width
                :max-height max-height
                :cell-align-x cell-align-x
                :cell-align-y (or cell-align-y :top)
                :row-wise row-wise)
  (force-output stream)
  default-presentation)

(defclass menu-pane (clim-stream-pane)
  ((menu-frame)
   (chain :initform nil :accessor menu-chain
          :documentation "True if the menus of the items open beside this one, :KEY if a key opened
this menu.")
   (key-event :initform nil :accessor menu-key-event
              :documentation "The event of the item that a key chose last.")
   (greatest-size :initform '(nil nil) :accessor menu-greatest-size
                  :documentation "The width and the height that the window must not exceed. Each can
be NIL.")
   (idle-scroll-bars :initform '() :accessor menu-idle-scroll-bars
                     :documentation "The setters and the scroll bars that were taken away, as there
was nothing to scroll.")))

(defmethod pane-default-colors ((pane menu-pane))
  (values +black+ *3d-normal-color*))


;; When the menu frame is created it is disabled.
;; To make the menu visible it is required to call enable-menu.
(defgeneric enable-menu (pane))

(defmethod enable-menu ((pane menu-pane))
  (enable-frame (slot-value pane 'menu-frame)))

(defgeneric disable-menu (pane))

(defmethod disable-menu ((pane menu-pane))
  (disable-frame (slot-value pane 'menu-frame)))

;; Spec macro.
;; The menu is not visible.
(defmacro with-menu ((menu &optional associated-window
                           &key (deexpose t) label scroll-bars)
                     &body body)
  #+sbcl (declare (sb-ext:muffle-conditions sb-kernel:&optional-and-&key-in-lambda-list))
  (check-type menu symbol)
  (with-gensyms (with-menu-cont)
    `(flet ((,with-menu-cont (,menu)
              ,@body))
       (invoke-with-menu #',with-menu-cont
                         ,associated-window
                         ',deexpose
                         ,label
                         ,scroll-bars))))

(defun menu-associated-frame (window)
  "The frame that a menu for WINDOW belongs to, and its manager. No frame has a graft."
  (let ((frame (if (or (null window) (graftp window))
                   *application-frame*
                   (pane-frame window))))
    (values frame
            (if (and (graftp window) (not (eq (port window) (port frame))))
                (find-frame-manager :port (port window))
                (frame-manager frame)))))

(defun menu-label (label container)
  "CONTAINER with LABEL, which can also be a list of the label and its options."
  (destructuring-bind (label &key text-style) (ensure-list label)
    (labelling (:label label
                :name 'label
                :label-alignment :top
                :text-style (merge-text-styles text-style '(:sans-serif nil nil)))
      container)))

(defun invoke-with-menu (continuation associated-window deexpose
                         label scroll-bars)
  (multiple-value-bind (associated-frame fm) (menu-associated-frame associated-window)
    (with-look-and-feel-realization (fm associated-frame) ; hmm... checkme
      (let* ((menu-stream (make-pane-1 fm associated-frame 'menu-pane))
             (container (scrolling (:scroll-bar scroll-bars)
                          menu-stream))
             (frame (make-menu-frame (raising ()
                                       (if label
                                           (menu-label label container)
                                           container))
                                     :left nil
                                     :top nil)))
        (adopt-frame fm frame)
        (setf (slot-value menu-stream 'menu-frame) frame)
        (unwind-protect
             (progn
               (setf (stream-end-of-line-action menu-stream) :allow
                     (stream-end-of-page-action menu-stream) :allow)
               (funcall continuation menu-stream))
          (when (eq menu-stream (cdr (frame-highlited-presentation associated-frame)))
            (set-highlighted-presentation menu-stream nil))
          (when deexpose ; Checkme as well.
            (disown-frame fm frame)))))))

(defmethod menu-choose
    (items &rest args &key associated-window &allow-other-keys)
  (let ((frame-manager (nth-value 1 (menu-associated-frame associated-window))))
    (apply #'frame-manager-menu-choose frame-manager items args)))

(defvar *open-menus* '()
  "The top level sheets of the menus that stay open. The next menu belongs beside the first one.")

(defun submenu-items (item)
  (menu-item-option item :items 'menu-item-no-items))

(defun submenu-p (item)
  (not (eq (submenu-items item) 'menu-item-no-items)))

(defun choose-from-menu
    (frame-manager items hierarchical
     &rest options
     &key associated-window printer presentation-type
     default-item
     text-style label cache unique-id id-test cache-value cache-test
     max-width max-height n-rows n-columns x-spacing y-spacing row-wise
     cell-align-x cell-align-y (scroll-bars :vertical)
     ;; We provide pointer documentation by default.
     (pointer-documentation *pointer-documentation-output*)
     x-position y-position foreground background
     &aux default-presentation)
  "With HIERARCHICAL a menu stays open while the menu of one of its items is, and the values are
the item and the event. The item can be one of a menu that was open before. The event is :BACK if
a key closed this menu only. HIERARCHICAL is :KEY if a key opened this menu."
  (flet ((drawer (stream type)
           (setf (menu-greatest-size stream) (list max-width max-height)
                 default-presentation
                 (draw-standard-menu stream type items default-item
                                     :item-printer
                                     (cond
                                       (presentation-type
                                        (lambda (menu-item stream)
                                          (present menu-item presentation-type :stream stream)))
                                       (printer printer)
                                       (t #'print-menu-item))
                                     :item-style (merge-text-styles text-style
                                                                    '(:sans-serif nil nil))
                                     :max-width (room-after-cursor stream 0)
                                     :max-height (room-after-cursor stream 1)
                                     :n-rows n-rows
                                     :n-columns (if (or n-rows max-height) n-columns (or n-columns 1))
                                     :x-spacing x-spacing
                                     :y-spacing y-spacing
                                     :row-wise row-wise
                                     :cell-align-x cell-align-x
                                     :cell-align-y cell-align-y))))
    (multiple-value-bind (object event)
        (with-menu (menu associated-window
                         :label label
                         :scroll-bars scroll-bars)
          (when text-style
            (setf (medium-text-style menu) (parse-text-style text-style)))
          (when foreground
            (setf (pane-foreground menu) foreground))
          (when background
            (setf (pane-background menu) background))
          (setf (menu-chain menu) hierarchical)
          (multiple-value-bind (object event)
              (letf (((stream-default-view menu) +textual-menu-view+))
                (menu-choose-from-drawer menu (or presentation-type 'menu-item)
                                         #'drawer
                                         :x-position x-position
                                         :y-position y-position
                                         :cache cache
                                         :unique-id unique-id
                                         :id-test id-test
                                         :cache-value cache-value
                                         :cache-test cache-test
                                         :leave-menu-visible hierarchical
                                         :default-presentation (lambda () default-presentation)
                                         :pointer-documentation pointer-documentation))
            (when hierarchical
              (with-keywords-removed (options (:label :default-item :x-position :y-position))
                (loop while (and (eventp event)
                                 (eq (event-sheet event) menu)
                                 (submenu-p object))
                      do (let ((presentation (highlighted-choice menu)))
                           (setf (values object event)
                                 (let ((*open-menus* (cons (get-top-level-sheet menu)
                                                           *open-menus*)))
                                   (apply #'choose-from-menu frame-manager (submenu-items object)
                                          (if (eq event (menu-key-event menu)) :key t)
                                          options)))
                           (when (eq event :back)
                             (set-highlighted-presentation menu presentation)
                             (setf (values object event)
                                   (read-from-menu menu (or presentation-type 'menu-item)
                                                   (menu-pointer-place menu)
                                                   pointer-documentation)))))))
            (values object event)))
      (cond ((null event)               ; Event is NIL if user aborted.
             nil)
            (hierarchical
             (values object event))
            ((submenu-p object)
             (apply #'frame-manager-menu-choose
                    frame-manager (submenu-items object)
                    options))
            (t
             (values (menu-item-value object) object event))))))

(defmethod frame-manager-menu-choose
    (frame-manager items    ; XXX specialize on STANDARD-FRAME-MANAGER
     &rest options &key &allow-other-keys)
  (apply #'choose-from-menu frame-manager items nil options))

(defun hierarchical-menu-choose
    (items &rest args
     &key associated-window text-style foreground background default-item label
          scroll-bars printer presentation-type x-position y-position
          cache unique-id id-test cache-value cache-test
          max-width max-height n-rows n-columns x-spacing y-spacing row-wise
          cell-align-x cell-align-y menu-type)
  (declare (ignore text-style foreground background
                   default-item label scroll-bars printer presentation-type x-position y-position
                   cache unique-id id-test cache-value cache-test
                   max-width max-height n-rows n-columns x-spacing y-spacing
                   row-wise cell-align-x cell-align-y menu-type))
  (with-keywords-removed (args (:menu-type))
    (multiple-value-bind (item event)
        (apply #'choose-from-menu
               (frame-manager (if associated-window
                                  (pane-frame associated-window)
                                  *application-frame*))
               items t args)
      (when event
        (values (menu-item-value item) item event)))))

(defun place-beside-open-menu (width max-left)
  "The place for a menu of WIDTH: right of the first of *OPEN-MENUS*, or left of it if there is no
room or that menu is itself left of the one before, which the new menu would cover."
  (flet ((edges (menu)
           (bounding-rectangle*
            (transform-region (sheet-transformation menu) (sheet-region menu)))))
    (destructuring-bind (menu &optional before &rest others) *open-menus*
      (declare (ignore others))
      (multiple-value-bind (left top right) (edges menu)
        (let ((leftwards (and before (< left (edges before)) (<= width left))))
          (values (if (and (<= right max-left) (not leftwards)) right (- left width))
                  top))))))

(defun size-inside-menu (menu)
  "What the greatest size of the window of MENU leaves for its contents, beside the label, the scroll
bars and the border. The width and the height can be NIL."
  (multiple-value-bind (outer-width outer-height)
      (bounding-rectangle-size (get-top-level-sheet menu))
    (multiple-value-bind (width height)
        (bounding-rectangle-size (or (pane-viewport menu) menu))
      (flet ((inside (greatest outer inner)
               (and greatest (max 1 (- (floor greatest) (ceiling (- outer inner)))))))
        (destructuring-bind (greatest-width greatest-height) (menu-greatest-size menu)
          (list (inside greatest-width outer-width width)
                (inside greatest-height outer-height height)))))))

(defun room-after-cursor (menu axis)
  (when-let ((greatest (nth axis (size-inside-menu menu))))
    (max 1 (- greatest (nth axis (multiple-value-list (stream-cursor-position menu)))))))

(defun max-x-y (frame)
  "Return the maximum X and Y coordinate values for a menu for
`frame' (essentially, the screen resolution with a slight
padding.)"
  ;; FIXME? There may be a better way.
  (let* ((port (port (frame-manager frame)))
         (graft (find-graft :port port)))
    (values (- (graft-width graft) 50)
            (- (graft-height graft) 50))))

(defun menu-size (menu frame)
  "Return two values, the height and width of MENU (adjusted for
maximum size according to `frame')."
  (multiple-value-bind (max-width max-height) (max-x-y frame)
    (with-bounding-rectangle* (:x2 x2 :y2 y2) menu
      (values (min x2 max-width)
              (min y2 max-height)))))

(defun visible-menu-size (menu)
  "The width and the height of the part of the contents of MENU that can show."
  (multiple-value-bind (width height)
      (menu-size (stream-output-history menu) *application-frame*)
    (destructuring-bind (greatest-width greatest-height) (size-inside-menu menu)
      (values (min width (or greatest-width width))
              (min height (or greatest-height height))))))

(defun fit-scroll-bars (menu)
  "Leave MENU the scroll bars that have something to scroll. The others come back when it is needed,
as a program can draw into the same menu again."
  (when-let ((scroller (pane-scroller menu)))
    (loop for (setter bar) in (shiftf (menu-idle-scroll-bars menu) '())
          do (funcall setter bar scroller))
    (with-bounding-rectangle* (:x2 x2 :y2 y2) (stream-output-history menu)
      (flet ((take-away (bar setter)
               (when bar
                 (push (list setter bar) (menu-idle-scroll-bars menu))
                 (funcall setter nil scroller))))
        ;; Without the horizontal scroll bar there is more room for the height.
        (loop repeat 2
              do (when (<= y2 (nth-value 1 (visible-menu-size menu)))
                   (take-away (scroller-pane-vertical-scroll-bar scroller)
                              #'(setf scroller-pane-vertical-scroll-bar)))
                 (when (<= x2 (visible-menu-size menu))
                   (take-away (scroller-pane-horizontal-scroll-bar scroller)
                              #'(setf scroller-pane-horizontal-scroll-bar))))))))

(defmethod adjust-menu-size-and-position ((menu menu-pane)
                                          &key x-position y-position)
  (fit-scroll-bars menu)
  ;; Make sure the menu isn't higher or wider than the screen.
  (multiple-value-bind (menu-width menu-height) (visible-menu-size menu)
    (change-space-requirements menu
                               :width menu-width
                               :height menu-height
                               :resize-frame t)
    ;; If we have scroll-bars, we need to do some calibration of the size of
    ;; the viewport.
    (when-let ((viewport (pane-viewport menu))
               (scroller (pane-scroller menu)))
      (multiple-value-bind (viewport-width viewport-height)
          (menu-size viewport *application-frame*)
        (multiple-value-bind (scroller-width scroller-height)
            (bounding-rectangle-size scroller)
          (let ((width (+ menu-width (- scroller-width viewport-width)))
                (height (+ menu-height (- scroller-height viewport-height))))
            ;; HACK: How are you supposed to change the size of the viewport?
            ;; I could only find this way, where I calculate the size
            ;; difference between the viewport and the scroller pane, and set
            ;; the scroller pane to the desired size of the viewport, plus the
            ;; difference (to make room for scroll bars).
            (change-space-requirements scroller
                                       :width width
                                       :height height
                                       :resize-frame t)))))
    ;; Modify the size and location of the frame as well.
    (let ((top-level-pane (get-top-level-sheet menu)))
      (multiple-value-bind (frame-width frame-height)
          (menu-size top-level-pane *application-frame*)
        (multiple-value-bind (res-max-x res-max-y) (max-x-y *application-frame*)
          ;; Move the menu frame so that no entries are outside the visible
          ;; part of the screen.
          (let ((max-left (- res-max-x frame-width))
                (max-top (- res-max-y frame-height)))
            (multiple-value-bind (left top)
                (if *open-menus*
                    (place-beside-open-menu frame-width max-left)
                    (transform-position (sheet-transformation top-level-pane) 0 0))
              (when x-position
                (setf left x-position))
              (when y-position
                (setf top y-position))
              ;; Adjust for maximum position if the programmer has not
              ;; explicitly provided coordinates.
              (when (and (null x-position) (> left max-left))
                (setf left max-left))
              (when (and (null y-position) (> top max-top))
                (setf top max-top))
              (place-menu-window top-level-pane (max left 0) (max top 0)))))))))

(defmethod adjust-menu-size-and-position (menu &key &allow-other-keys)
  (declare (ignore menu))
  ;; Nothing.
  nil)

(define-gesture-name menu-choose-exit :keyboard :escape)

(defvar *menu-choose-abort-gestures*
  (list 'menu-choose-exit)
  "A list of gesture names that serve as additional abort gestures for
`menu-choose-from-drawer'.")

;;; A press on any sheet of the calling frame closes the menu and does nothing else. The
;;; release that belongs to it comes when the menu is gone.

(defvar *press-beside-menu* nil
  "A function that closes the open menu, or NIL.")

;;; The panes of the menu have the calling frame as their PANE-FRAME, but another window.
(defun beside-menu-p (sheet)
  (and *press-beside-menu*
       *application-frame*
       (eq (get-top-level-sheet sheet) (frame-top-level-sheet *application-frame*))))

(defun close-menu-beside (sheet event)
  (when (beside-menu-p sheet)
    (setf (frame-properties (pane-frame sheet) 'button-beside-menu) (pointer-event-button event))
    (funcall *press-beside-menu*)))

(defmethod handle-event :around ((sheet pane) (event pointer-button-press-event))
  (close-menu-beside sheet event)
  (when-let ((frame (pane-frame sheet)))
    (when (frame-properties frame 'button-beside-menu)
      (setf (frame-properties frame 'button-beside-menu) nil)))
  (call-next-method))

;;; An inactive gadget ignores its events before the method above is called.
(defmethod handle-event :around ((gadget basic-gadget) (event pointer-button-press-event))
  (close-menu-beside gadget event)
  (call-next-method))

(defmethod handle-event :around ((sheet pane) (event pointer-button-release-event))
  (let ((frame (pane-frame sheet)))
    (if (and frame (eql (frame-properties frame 'button-beside-menu)
                        (pointer-event-button event)))
        (setf (frame-properties frame 'button-beside-menu) nil)
        (call-next-method))))

;;; The keys of a menu

(defun menu-choices (menu)
  "The presentations of MENU that can be chosen, in the order in which they were drawn."
  (let ((choices '()))
    (labels ((visit (record)
               (when (presentationp record)
                 (multiple-value-bind (x y) (bounding-rectangle-center* record)
                   (when (eq record (find-innermost-applicable-presentation
                                     *input-context* menu x y :frame (pane-frame menu)))
                     (push record choices))))
               (map-over-output-records #'visit record)))
      (visit (stream-output-history menu)))
    (nreverse choices)))

(defun highlighted-choice (menu)
  "The highlighted presentation of MENU, or NIL if none is or if it is in another menu."
  (destructuring-bind (presentation . stream)
      (or (frame-highlited-presentation (pane-frame menu)) '(nil))
    (when (eq stream menu)
      presentation)))

(defun choice-beside (choice choices direction)
  "The next one of CHOICES in the row or the column of CHOICE. After the last one comes the first,
and the second value is true."
  (let ((verticalp (member direction '(:up :down))))
    (flet ((along (record)
             (with-bounding-rectangle* (x1 y1) record
               (if verticalp y1 x1)))
           (in-line-p (record)
             (with-bounding-rectangle* (x1 y1 x2 y2) record
               (with-bounding-rectangle* (u1 v1 u2 v2) choice
                 (if verticalp
                     (and (< x1 u2) (< u1 x2))
                     (and (< y1 v2) (< v1 y2)))))))
      (let ((line (sort (remove-if-not #'in-line-p choices)
                        (if (member direction '(:down :right)) #'< #'>)
                        :key #'along)))
        (if-let ((next (second (member choice line))))
          (values next nil)
          (values (first line) t))))))

(defun choice-starting-with (character choice choices)
  "The next one of CHOICES after CHOICE whose text starts with CHARACTER, or NIL."
  (labels ((text (record)
             (if (typep record 'draw-text-output-record)
                 (slot-value record 'string)
                 (progn (map-over-output-records (lambda (child)
                                                   (when-let ((text (text child)))
                                                     (return-from text text)))
                                                 record)
                        nil))))
    (let ((rest (rest (member choice choices))))
      (find-if (lambda (record)
                 (when-let ((text (text record)))
                   (and (plusp (length text)) (char-equal character (char text 0)))))
               (append rest (ldiff choices rest))))))

(defun choose-highlighted-item (menu)
  "Do what a click on the highlighted item does. It can be in a menu that was open before MENU."
  (let* ((highlighted (frame-highlited-presentation (pane-frame menu)))
         (presentation (car highlighted))
         (stream (cdr highlighted)))
    (when (typep stream 'menu-pane)
      (multiple-value-bind (x y)
          (multiple-value-call #'transform-position (sheet-native-transformation stream)
            (bounding-rectangle-center* presentation))
        (throw-highlighted-presentation
         presentation *input-context*
         (setf (menu-key-event stream)
               (make-instance 'pointer-button-press-event
                              :sheet stream :pointer (port-pointer (port stream))
                              :button +pointer-left-button+ :x x :y y)))))))

(defun key-along-chain (menu gesture)
  "Whether the key GESTURE leads to another menu of the chain: :OPEN, :CLOSE or NIL. It does if MENU
has no item in that direction."
  (when (menu-chain menu)
    (let ((choice (highlighted-choice menu)))
      (flet ((last-p (direction)
               (or (null choice)
                   (nth-value 1 (choice-beside choice (menu-choices menu) direction)))))
        (gesture-case gesture
          (:menu-right
           (when (and choice (submenu-p (presentation-object choice)) (last-p :right))
             :open))
          (:menu-left
           (when (and *open-menus* (last-p :left))
             :close)))))))

(defun highlight-menu-choice (menu gesture)
  "Highlight the item of MENU that the key GESTURE leads to, and show it."
  (let* ((choices (menu-choices menu))
         (choice (find (highlighted-choice menu) choices)))
    (flet ((beside (direction)
             (cond (choice (choice-beside choice choices direction))
                   ((member direction '(:down :right)) (first choices))
                   (t (first (last choices))))))
      (when-let ((next (gesture-case gesture
                         (:menu-down (beside :down))
                         (:menu-up (beside :up))
                         (:menu-right (beside :right))
                         (:menu-left (beside :left))
                         (:menu-first (first choices))
                         (:menu-last (first (last choices)))
                         (t (when-let ((character (if (characterp gesture)
                                                      gesture
                                                      (and (typep gesture 'key-press-event)
                                                           (event-char gesture)))))
                              (choice-starting-with character choice choices))))))
        (scroll-extent* menu next)
        (set-highlighted-presentation menu next)))))

(defun pointer-place (event)
  "Where the pointer is on the screen, in whole pixels."
  (multiple-value-bind (x y) (do-get-pointer-position (graft (event-sheet event)) event)
    (list (round x) (round y))))

(defun menu-pointer-place (menu)
  "Where the pointer of the port of MENU is on the screen, or NIL."
  (when-let ((event (synthesize-pointer-motion-event (port menu) (port-pointer (port menu)))))
    (pointer-place event)))

(defun read-menu-choice (menu place)
  "Read gestures until one chooses an item, or until a key closes MENU; then the values are NIL and
:BACK. The highlighted item is that of the last key, or that under the pointer after the pointer has
left PLACE, its last place."
  (flet ((follow (stream)
           (input-context-wait-handler stream (lambda (event)
                                                (let ((new (pointer-place event)))
                                                  (unless (equal new place)
                                                    (setf place new))))))
         (handle-pointer (stream event)
           (when (typep event 'pointer-button-press-event)
             (frame-input-context-wait-handler (pane-frame menu) (event-sheet event) event))
           (input-context-button-press-handler stream event)))
    (when (eq :key (shiftf (menu-chain menu) (and (menu-chain menu) t)))
      (when-let ((first (first (menu-choices menu))))
        (set-highlighted-presentation menu first)))
    (loop
      (let ((gesture (read-gesture :stream menu
                                   :input-wait-handler #'follow
                                   :pointer-button-press-handler #'handle-pointer)))
        (when (typep gesture '(or character key-press-event))
          (ecase (if (event-matches-gesture-name-p gesture :menu-enter)
                     :open
                     (key-along-chain menu gesture))
            (:open (choose-highlighted-item menu))
            (:close (return (values nil :back)))
            ((nil) (highlight-menu-choice menu gesture))))))))

(defun read-from-menu (menu presentation-type place pointer-documentation)
  "The values are the object and the event, or NIL if the user left the menu."
  (let ((*pointer-documentation-output* pointer-documentation)
        (*abort-gestures* (append *menu-choose-abort-gestures* *abort-gestures*)))
    (block choice
      (handler-case
          (with-input-focus (menu)
            (let ((*press-beside-menu* (lambda () (return-from choice nil))))
              (with-input-context (presentation-type :override t)
                  (object type event)
                  (read-menu-choice menu place)
                (t (values object event)))))
        (abort-gesture () nil)))))

;;; Spec function.
(defmethod menu-choose-from-drawer
    (menu presentation-type drawer
     &key x-position y-position cache unique-id id-test cache-value cache-test
     leave-menu-visible default-presentation pointer-documentation menu-type
     &aux (place (menu-pointer-place menu)))
  (declare (ignore cache unique-id
                   id-test cache-value cache-test menu-type))
  (with-identity-transformation (menu)
    (funcall drawer menu presentation-type))
  (when (output-recording-stream-p menu)
    (stream-close-text-output-record menu))
  (adjust-menu-size-and-position menu :x-position x-position
                                      :y-position y-position)
  ;; The menu is enabled (make visible) after the size is adjusted.
  (enable-menu menu)
  (when (functionp default-presentation)
    (setf default-presentation (funcall default-presentation)))
  (when default-presentation
    (setf place nil)
    (multiple-value-bind (x y) (bounding-rectangle-center* default-presentation)
      (stream-set-pointer-position menu x y)))
  (unwind-protect
       (read-from-menu menu presentation-type place pointer-documentation)
    (unless leave-menu-visible
      (disable-menu menu))))

;;; Spec function
;;; FIXME write a decent implementation -- this is just to have it done. -- jd
(defun menu-item-disabled-p (item frame)
  "True if FRAME has the command of ITEM and does not allow it now."
  (and (member (command-menu-item-type item) '(:command :function))
       (let ((name (command-name (extract-menu-item-command item nil))))
         (and (command-accessible-in-command-table-p name (frame-command-table frame))
              (not (command-enabled name frame))))))

(defun command-table-menu-choices (command-table frame)
  "What MENU-CHOOSE shows for the menu of COMMAND-TABLE. A divider with a name is a heading."
  (collect (choice)
    (map-over-command-table-menu-items
     (lambda (name keystroke item)
       (declare (ignore keystroke))
       (destructuring-bind (&key documentation text-style &allow-other-keys)
           (command-menu-item-options item)
         (let ((type (command-menu-item-type item)))
           (choice (list* name
                          :value item
                          :type (cond ((not (eq type :divider)) :item)
                                      (name :label)
                                      (t :divider))
                          :active (not (menu-item-disabled-p item frame))
                          :documentation documentation
                          (unless (eq text-style *default-text-style*)
                            (list :style text-style)))))))
     command-table)
    (choice)))

(defun menu-choose-command-from-command-table
    (command-table
     &key associated-window text-style (default-style text-style) label
          cache (unique-id command-table) (id-test #'eql)
          cache-value (cache-test #'eql))
  (let ((menu-args (list :associated-window associated-window
                         :text-style default-style
                         :label label
                         :cache cache
                         :id-test id-test
                         :cache-value cache-value
                         :cache-test cache-test))
        (frame (if associated-window
                   (pane-frame associated-window)
                   *application-frame*)))
    (multiple-value-bind (item choice gesture)
        (apply #'menu-choose (command-table-menu-choices command-table frame)
               :unique-id unique-id
               menu-args)
      (declare (ignore choice))
      (when item
        (case (command-menu-item-type item)
          (:menu (apply #'menu-choose-command-from-command-table
                        (command-menu-item-value item)
                        menu-args))
          (:action (funcall (command-menu-item-value item) item nil)
           nil)
          (t (ensure-list (extract-menu-item-command item gesture))))))))
