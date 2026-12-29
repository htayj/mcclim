(in-package #:climi)

;;;; -------------------------------------------------------------------------
;;;;
;;;;  30.4 Abstract Gadget Classes
;;;;

;;; 30.4.1 The abstract push-button Gadget

(defclass push-button (labelled-gadget-mixin action-gadget)
  ((show-as-default :initarg :show-as-default
                    :initarg :show-as-default-p
                    :initform nil
                    :accessor push-button-show-as-default)))

;;; 30.4.2 The abstract toggle-button Gadget

(defclass toggle-button (labelled-gadget-mixin value-gadget)
  ()
  (:documentation "The value is either t either nil"))

;;; 30.4.3 The abstract menu-button Gadget

(defclass menu-button (labelled-gadget-mixin value-gadget)
  ((indicator-type :type (member :one-of :some-of)
                   :initarg :indicator-type
                   :accessor gadget-indicator-type
                   :initform :some-of))
  (:documentation "The value is a button"))

;;; 30.4.4 The abstract scroll-bar Gadget

(defclass scroll-bar (value-gadget oriented-gadget-mixin range-gadget-mixin)
  ((drag-callback :initarg :drag-callback
                  :initform nil
                  :reader scroll-bar-drag-callback)
   (scroll-to-bottom-callback :initarg :scroll-to-bottom-callback
                              :initform nil
                              :reader scroll-bar-scroll-to-bottom-callback)
   (scroll-to-top-callback :initarg :scroll-to-top-callback
                           :initform nil
                           :reader scroll-bar-scroll-to-top-callback)
   (scroll-down-line-callback :initarg :scroll-down-line-callback
                              :initform nil
                              :reader scroll-bar-scroll-down-line-callback)
   (scroll-up-line-callback :initarg :scroll-up-line-callback
                            :initform nil
                            :reader scroll-bar-scroll-up-line-callback)
   (scroll-down-page-callback :initarg :scroll-down-page-callback
                              :initform nil
                              :reader scroll-bar-scroll-down-page-callback)
   (scroll-up-page-callback :initarg :scroll-up-page-callback
                            :initform nil
                            :reader scroll-bar-scroll-up-page-callback)
   (thumb-size :initarg :thumb-size :initform 1/4
               :accessor scroll-bar-thumb-size
               :documentation "The size of the scroll bar thumb (slug) in the
  units of the gadget value. When the scroll bar is drawn the empty region of
  the scroll bar and the thumb are drawn in proportion  to the values of the
  gadget range and thumb size."))
  (:default-initargs :value 0
                     :min-value 0
                     :max-value 1
                     :orientation :vertical))

(defun scroll-bar-extent (scroll-bar)
  (let ((extent (+ (gadget-range scroll-bar) (scroll-bar-thumb-size scroll-bar))))
    (if (zerop extent) 1 extent)))

(defgeneric scroll-bar-current-value (scroll-bar)
  (:documentation "Returns the part of the contents that is before the visible part, as a
fraction of all the contents.")
  (:method ((pane scroll-bar))
    (/ (- (gadget-value pane) (gadget-min-value pane))
       (scroll-bar-extent pane))))

(defgeneric scroll-bar-current-size (scroll-bar)
  (:documentation "Returns the visible part of the contents, as a fraction of all the
contents.")
  (:method ((pane scroll-bar))
    (/ (scroll-bar-thumb-size pane) (scroll-bar-extent pane))))

(defgeneric (setf scroll-bar-current-value) (fraction scroll-bar)
  (:method (fraction (pane scroll-bar))
    (setf (gadget-value pane)
          (clamp (+ (gadget-min-value pane) (* fraction (scroll-bar-extent pane)))
                 (gadget-min-value pane)
                 (gadget-max-value pane)))
    fraction))

(defgeneric (setf scroll-bar-current-size) (fraction scroll-bar)
  (:method (fraction (pane scroll-bar))
    (let ((value (scroll-bar-current-value pane)))
      (setf (scroll-bar-thumb-size pane)
            (if (< fraction 1)
                (/ (* fraction (gadget-range pane)) (- 1 fraction))
                (gadget-range pane)))
      (setf (scroll-bar-current-value pane) value))
    fraction))

(defmethod drag-callback ((pane scroll-bar) client gadget-id value)
  (declare (ignore client gadget-id))
  (invoke-callback pane (scroll-bar-drag-callback pane) value))

(defmethod scroll-to-top-callback ((pane scroll-bar) client gadget-id)
  (declare (ignore client gadget-id))
  (invoke-callback pane (scroll-bar-scroll-to-top-callback pane)))

(defmethod scroll-to-bottom-callback ((pane scroll-bar) client gadget-id)
  (declare (ignore client gadget-id))
  (invoke-callback pane (scroll-bar-scroll-to-bottom-callback pane)))

(defmethod scroll-up-line-callback ((pane scroll-bar) client gadget-id)
  (declare (ignore client gadget-id))
  (invoke-callback pane (scroll-bar-scroll-up-line-callback pane)))

(defmethod scroll-up-page-callback ((pane scroll-bar) client gadget-id)
  (declare (ignore client gadget-id))
  (invoke-callback pane (scroll-bar-scroll-up-page-callback pane)))

(defmethod scroll-down-line-callback ((pane scroll-bar) client gadget-id)
  (declare (ignore client gadget-id))
  (invoke-callback pane (scroll-bar-scroll-down-line-callback pane)))

(defmethod scroll-down-page-callback ((pane scroll-bar) client gadget-id)
  (declare (ignore client gadget-id))
  (invoke-callback pane (scroll-bar-scroll-down-page-callback pane)))

;;; 30.4.5 The abstract slider Gadget

(defclass slider (labelled-gadget-mixin
                  value-gadget
                  oriented-gadget-mixin
                  range-gadget-mixin)
  ((drag-callback  :initform nil
                   :initarg :drag-callback
                   :reader slider-drag-callback)
   (show-value-p   :type boolean
                   :initform nil
                   :initarg :show-value-p
                   :accessor gadget-show-value-p)
   (decimal-places :initform 0
                   :initarg :decimal-places
                   :reader slider-decimal-places)
   (number-of-quanta :initform nil
                     :initarg :number-of-quanta
                     :reader slider-number-of-quanta)
   (number-of-tick-marks :initform nil
                         :initarg :number-of-tick-marks
                         :reader slider-number-of-tick-marks)
   (min-label :initform nil
              :initarg :min-label
              :reader slider-min-label)
   (max-label :initform nil
              :initarg :max-label
              :reader slider-max-label)
   (range-label-text-style :initform nil
                           :initarg :range-label-text-style
                           :reader slider-range-label-text-style))
  (:documentation "The value is a real number, and default value for orientation is :vertical,
and must never be nil.")
  (:default-initargs :orientation :vertical))

(defmethod initialize-instance :after ((pane slider) &key)
  (with-slots (value) pane
    (unless value
      (setf value (clamp 0 (gadget-min-value pane) (gadget-max-value pane))))))

(defmethod drag-callback ((pane slider) client gadget-id value)
  (declare (ignore client gadget-id))
  (when (slider-drag-callback pane)
    (call-callback (slider-drag-callback pane) pane value)))

;;; 30.4.6 The abstract radio-box and check-box Gadgets

;; The only real difference between a RADIO-BOX and a CHECK-BOX is the
;; number of allowed selections.

(defclass radio-box (value-gadget oriented-gadget-mixin)
  ()
  (:documentation "The value is a button")
  (:default-initargs
   :value nil))

(defun box-buttons (pane)
  "The buttons of PANE in the order of its choices."
  (reverse (remove-if-not (lambda (child) (typep child 'toggle-button)) (sheet-children pane))))

;; RADIO-BOX-CURRENT-SELECTION is just a synonym for GADGET-VALUE:

(defmethod radio-box-current-selection ((radio-box radio-box))
  (gadget-value radio-box))

(defmethod (setf radio-box-current-selection) (new-value (radio-box radio-box))
  (setf (gadget-value radio-box) new-value))

(defmethod radio-box-selections ((pane radio-box))
  (box-buttons pane))

(defmethod value-changed-callback :before (value-gadget (client radio-box) gadget-id value)
  (declare (ignorable value-gadget gadget-id value))
  ;; One button is always on. A press on that button has turned it off, so it is turned on
  ;; again, and the box has not changed.
  (unless (or (and (not value)
                   (not (eq (gadget-value client) value-gadget)))
              (and value
                   (eq (gadget-value client) value-gadget)))
    (setf (gadget-value client :invoke-callback (and value t)) value-gadget)))

;;;; CHECK-BOX

(defclass check-box (value-gadget oriented-gadget-mixin)
  ()
  (:documentation "The value is a list of buttons")
  (:default-initargs
   :value nil
   :orientation :vertical))

;; CHECK-BOX-CURRENT-SELECTION is just a synonym for GADGET-VALUE:
(defmethod check-box-current-selection ((check-box check-box))
  (gadget-value check-box))

(defmethod (setf check-box-current-selection) (new-value (check-box check-box))
  (setf (gadget-value check-box) new-value))

(defmethod check-box-selections ((pane check-box))
  (box-buttons pane))

(defmethod value-changed-callback :before (value-gadget (client check-box) gadget-id value)
  (declare (ignorable gadget-id))
  ;; The box itself has turned the button on or off if its value says so already.
  (unless (eq (and value t) (and (member value-gadget (gadget-value client)) t))
    (setf (gadget-value client :invoke-callback t)
          (if value
              (adjoin value-gadget (gadget-value client))
              (remove value-gadget (gadget-value client))))))

(defmethod (setf gadget-value) :after (buttons (check-box check-box) &key invoke-callback)
  ;; this is silly, but works ...
  (dolist (c (sheet-children check-box))
    (let ((onp (and (member c buttons) t)))
      (unless (eq onp (and (gadget-value c) t))
        (setf (gadget-value c :invoke-callback invoke-callback) onp)))))

(defmacro with-radio-box ((&rest options
                           &key (type :one-of)
                                (orientation :vertical)
                                (background nil)
                           &allow-other-keys)
                          &body body)
  (let ((contents (gensym "CONTENTS-"))
        (selected-p (gensym "SELECTED-P-"))
        (initial-selection (gensym "INITIAL-SELECTION-"))
        (bg-args (and background (list :background background))))
    `(let ((,contents nil)
           (,selected-p nil)
           (,initial-selection nil))
       (flet ((make-pane (type &rest options)
                (check-type type (member toggle-button :toggle-button))
                (let* ((options (append options (list ,@bg-args)))
                       (pane (apply #'make-pane type
                                    :value ,selected-p
                                    :indicator-type ',type
                                    options)))
                  (push pane ,contents)
                  (when ,selected-p
                    (push pane ,initial-selection))
                  pane)))
         (macrolet ((radio-box-current-selection (subform)
                      `(letf ((,',selected-p t))
                         ,(if (stringp subform)
                              `(make-pane 'toggle-button :label ,subform)
                              subform))))
           ,@(mapcar (lambda (form)
                       (if (stringp form)
                           `(make-pane 'toggle-button :label ,form)
                           form))
                     body)))
       (make-pane ',(if (eq type :one-of)
                        'radio-box
                        'check-box)
                  :orientation ',orientation
                  :current-selection ,(if (eq type :one-of)
                                          `(or (first ,initial-selection)
                                               (first ,contents))
                                          `,initial-selection)
                  :choices (reverse ,contents)
                  ,@options))))

;;; 30.4.7 The abstract list-pane and option-pane Gadgets

(defclass meta-list-pane ()
  ((mode        :initarg :mode
                :initform :one-of
                :accessor list-pane-mode
                :type (member :one-of :some-of :exclusive :nonexclusive))
   (items       :initarg :items
                :initform nil
                :accessor set-gadget-items
                :reader list-pane-items
                :type sequence)
   (name-key    :initarg :name-key
                :initform #'princ-to-string
                :accessor set-gadget-name-key
                :reader list-pane-name-key
                :documentation "A function to be applied to items to gain a printable representation")
   (value-key   :initarg :value-key
                :initform #'identity
                :accessor set-gadget-value-key
                :reader list-pane-value-key
                :documentation "A function to be applied to items to gain its value
                                for the purpose of GADGET-VALUE.")
   (presentation-type-key :initarg :presentation-type-key
                          :initform (constantly nil)
                          :reader list-pane-presentation-type-key
                          :documentation "A function to be applied to items to find the presentation types for their values, or NIL.")
   (test        :initarg :test
                :initform #'eql
                :accessor set-gadget-test
                :reader list-pane-test
                :documentation "A function to compare two items for equality.")))

(defclass list-pane (meta-list-pane value-gadget)
  ((visible-items :initarg :visible-items ; Clim 2.2 compatibility
                  :initform nil
                  :reader gadget-visible-items
                  :documentation "Maximum number of visible items in list"))
  (:documentation
   "The instantiable class that implements an abstract list pane, that is, a gadget
    whose semantics are similar to a radio box or check box, but whose visual
    appearance is a list of buttons.")
  (:default-initargs :value nil))

(defun list-pane-selected-item-p (list-pane item)
  "Whether ITEM of LIST-PANE is selected."
  (let ((value (gadget-value list-pane))
        (item-value (funcall (list-pane-value-key list-pane) item))
        (test (list-pane-test list-pane)))
    (and (ecase (list-pane-mode list-pane)
           ((:one-of :exclusive) (funcall test item-value value))
           ((:some-of :nonexclusive) (member item-value value :test test)))
         t)))

(defclass option-pane (meta-list-pane labelled-gadget value-gadget)
  ()
  (:documentation
   "The instantiable class that implements an abstract option pane, that is, a
    gadget whose semantics are identical to a list pane, but whose visual
    appearance is a single push button which, when pressed, pops up a menu of
    selections. Its label is not shown."))

;;; 30.4.8 The abstract text-field Gadget

(defclass text-field (value-gadget focus-gadget action-gadget)
  ((editable-p :accessor editable-p :initarg :editable-p :initform t))
  (:documentation "The value is a string")
  (:default-initargs :value ""))

(defmethod gadget-editable-p ((gadget text-field))
  (editable-p gadget))

(defmethod (setf gadget-editable-p) (value (gadget text-field))
  (setf (editable-p gadget) value))

(defmethod gadget-current-selection ((gadget text-field))
  nil)

;;; 30.4.9 The abstract text-editor Gadget

(deftype text-editor-size ()
  "A number of columns or lines, or NIL for the usual one."
  '(or null (real 0)))

(defclass text-editor (text-field)
  ((ncolumns :reader text-editor-ncolumns
             :initarg :ncolumns
             :initform nil
             :type text-editor-size)
   (nlines :reader text-editor-nlines
           :initarg :nlines
           :initform nil
           :type text-editor-size))
  (:documentation "The value is a string"))

(defmethod shared-initialize :before ((gadget text-editor) slot-names &key ncolumns nlines)
  (declare (ignore slot-names))
  (check-type ncolumns text-editor-size)
  (check-type nlines text-editor-size))

(defmethod gadget-columns ((gadget text-editor))
  (text-editor-ncolumns gadget))

(defmethod gadget-lines ((gadget text-editor))
  (text-editor-nlines gadget))

(defmethod (setf gadget-columns) (columns (gadget text-editor))
  (setf (slot-value gadget 'ncolumns) columns))

(defmethod (setf gadget-lines) (lines (gadget text-editor))
  (setf (slot-value gadget 'nlines) lines))

(defmethod (setf gadget-columns) :around (columns (gadget text-editor))
  (check-type columns text-editor-size)
  (call-changing-gadget gadget (gadget-columns gadget) columns #'call-next-method))

(defmethod (setf gadget-lines) :around (lines (gadget text-editor))
  (check-type lines text-editor-size)
  (call-changing-gadget gadget (gadget-lines gadget) lines #'call-next-method))
