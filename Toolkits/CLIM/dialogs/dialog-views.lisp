;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2005 by Tim Moore <moore@bricoworks.com>
;;;  (c) Copyright 2025 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Classes and presentation methods for the gadget dialog views.

(in-package #:clim-internals)

;;; Views described in the Franz User manual (CLIM 2.2). Sec. 8.6.13

;;; These two functions are used to initialize gadgets and compare views.
(defgeneric view-gadget-name (gadget)
  (:method ((gadget gadget-view))
    (class-name (class-of gadget))))

(defgeneric view-gadget-initargs (gadget)
  (:method ((gadget gadget-view))
    '()))

(macrolet
    ((define-gadget-view (name)
       ;; The view class stores the information required to make an
       ;; instance of its corresponding gadget class: the name of the
       ;; gadget class and a list of initargs. They are not checked, as
       ;; the frame manager chooses the class of the gadget later.
       (let ((class-name (alexandria:symbolicate name '-view))
             (variable-name (alexandria:symbolicate '+ name '-view+)))
         `(progn
            (defclass ,class-name (gadget-view)
              ((gadget-name :allocation :class :reader view-gadget-name
                            :initform ',name)
               (gadget-initargs :accessor view-gadget-initargs)))
            (defmethod initialize-instance :after
                ((instance ,class-name)
                 &rest initargs &key &allow-other-keys)
              (setf (view-gadget-initargs instance) initargs))
            (defvar ,variable-name (make-default-view ',class-name))
            ',name))))

  (define-gadget-view toggle-button)
  (define-gadget-view push-button)
  (define-gadget-view radio-box)
  (define-gadget-view check-box)
  (define-gadget-view slider)
  (define-gadget-view text-field)
  (define-gadget-view text-editor)
  (define-gadget-view list-pane)
  (define-gadget-view option-pane))

(defmethod slider-decimal-places ((view slider-view))
  (getf (view-gadget-initargs view) :decimal-places 1))

(defmethod gadget-show-value-p ((view slider-view))
  (getf (view-gadget-initargs view) :show-value-p t))

(defun slider-orientation (view)
  (getf (view-gadget-initargs view) :orientation :horizontal))

(defmethod make-gadget-pane-from-view ((view gadget-view) stream &rest initargs)
  (declare (ignore stream))
  (let ((frame *application-frame*)
        (initargs (append initargs (view-gadget-initargs view))))
    (with-look-and-feel-realization ((frame-manager frame) frame)
      (apply #'make-pane (view-gadget-name view) initargs))))

(defmethod make-output-record-from-view ((view gadget-view) stream query-identifier &rest initargs)
  (declare (ignore query-identifier))
  (let ((gadget (apply #'make-gadget-pane-from-view view stream initargs)))
    (with-output-as-gadget (stream)
      gadget)))

(defun %standard-value-changed-callback (query &optional value-transform)
  ;; Return a function to be used as value-changed-callback of a
  ;; gadget.  The returned function changes the value of the query
  ;; associated with the gadget inside a dialog. The query is
  ;; identified by QUERY-IDENTIFIER.  If VALUE-TRANSFORM is NIL the
  ;; new value of the query will be the value of the gadget, otherwise
  ;; the VALUE-TRANSFORM function will be called with the value of the
  ;; gadget as argument and the returned value will be the new value
  ;; of the query.
  (lambda (pane value)
    (declare (ignore pane))
    (let ((new-value (if value-transform
                         (funcall value-transform value)
                         value)))
      (av-change-query query new-value))))

(defmethod equals ((view1 gadget-view) (view2 gadget-view))
  (and (equal (view-gadget-name view1)
              (view-gadget-name view2))
       (tree-equal (view-gadget-initargs view1)
                   (view-gadget-initargs view2)
                   :test (lambda (value1 value2)
                           (or (equal value1 value2)
                               (design-equalp value1 value2))))))

(defun dialog-gadget-cache-test (value1 value2)
  (destructuring-bind (type1 view1) value1
    (destructuring-bind (type2 view2) value2
      (and (equals type1 type2)
           (equals view1 view2)))))

(defmacro define-dialog-accept-methods
    ((type view &key (gadget-default nil gadget-default-p)) &body body)
  `(progn
     (define-presentation-method accept-present-default
         ((type ,type) stream (view ,view) default default-supplied-p
          present-p query-identifier)
       (declare (ignorable default-supplied-p query-identifier))
       ,(when gadget-default-p
          `(unless default-supplied-p
             (setf default ,gadget-default)
             (av-change-query present-p default)))
       (let* ((redisplayed-p nil)
              (record (updating-output (stream :unique-id :dialog-gadget
                                               :cache-value (list type view)
                                               :cache-test #'dialog-gadget-cache-test)
                        (setf redisplayed-p t)
                        ,@body)))
         (unless redisplayed-p
           (let* ((record-1 (find-child-output-record
                            record nil 'gadget-output-record))
                  (gadget (gadget record-1))
                  ;; KLUDGE
                  (value
                   ,(cond
                      ((and (eql type 'completion) (eql view 'radio-box-view))
                       `(let ((buttons (radio-box-selections gadget)))
                          (find default buttons :test test :key #'gadget-id)))
                      ((and (eql type 'subset-completion) (eql view 'check-box-view))
                       `(let ((buttons (check-box-selections gadget)))
                          (remove-if-not (lambda (x)
                                           (find (gadget-id x) default :test test))
                                         buttons)))
                      (t 'default))))
             ;; A text gadget would lose its cursor and its selection.
             (unless (equal value (gadget-value gadget))
               (setf (gadget-value gadget :invoke-callback nil) value))))))
     (define-presentation-method accept
         ((type ,type) stream (view ,view) &key default query-identifier &allow-other-keys)
       (if (typep stream 'accept-values-mixin)
           (let* ((query (find-av-query query-identifier stream))
                  (record (query-record query))
                  (record-1 (find-child-output-record record nil 'gadget-output-record))
                  (gadget (gadget record-1)))
             (when (gadget-active-p gadget)
               (activate-callback gadget (gadget-client gadget) (gadget-id gadget))))
           (accepting-values (stream)
             (accept type :stream stream :view view :default default
                          :query-identifier query-identifier :prompt nil))))))

;;; Here we add trampolines so that user passing their own view to ACCEPT,
;;; inside ACCEPTING-VALUES, doesn't end up in a debugger. -- jd 2026-02-12
(define-default-presentation-method accept-present-default
    (type stream view default default-supplied-p
     present-p query-identifier &rest args)
  (declare (ignore view))
  (apply-presentation-generic-function accept-present-default
                                       type stream +textual-dialog-view+
                                       default default-supplied-p
                                       present-p query-identifier args))

(define-default-presentation-method accept-present-default
    (type stream (view textual-view) default default-supplied-p
     present-p query-identifier &rest args)
  (apply-presentation-generic-function accept-present-default
                                       type stream +textual-dialog-view+
                                       default default-supplied-p
                                       present-p query-identifier args))

(define-default-presentation-method accept-present-default
    (type stream (view gadget-view) default default-supplied-p
     present-p query-identifier &rest args)
  (apply-presentation-generic-function accept-present-default
                                       type stream +gadget-dialog-view+
                                       default default-supplied-p
                                       present-p query-identifier args))

;;; This is the default TEXTUAL-DIALOG-VIEW implementation.
;;; The parameter present-p is not described in the specification. We use it
;;; internally to pass the query object that contains the current value, the
;;; record etc. Less sophisticated methods may ignore it.
;;;
;;; When user edits the query, then we pass its presentation type and value as
;;; the presentation-type and default parameters. This method may be ignorant
;;; whether it is really the "default" value.
(define-default-presentation-method accept-present-default
    (type stream (view textual-dialog-view)
     default default-supplied-p present-p query-identifier)
  (declare (ignore query-identifier))
  (when (consp present-p)
    (return-from accept-present-default
      (present-instead-of-accept type stream view default default-supplied-p present-p)))
  (labels ((ensure-min (ie-stream)
             ;; Ensure a minimal size of the editor.
             (multiple-value-bind (cx cy) (stream-cursor-position ie-stream)
               (let ((min-hs 24)
                     (min-ws 48))
                 (with-translation (stream cx cy)
                   (draw-rectangle* stream 0 0 min-ws min-hs :ink +transparent-ink+)))))
           (sensitizer (ie-stream cont)
             (ensure-min ie-stream)
             (cond
               ((open-stream-p ie-stream)
                (funcall cont ie-stream))
               ((av-query-ok-p present-p)
                (let ((value (query-current-value present-p))
                      (ptype (query-current-ptype present-p)))
                  (present value ptype :stream stream :view view :sensitive nil)))
               (t
                (let ((string (stream-input-buffer ie-stream)))
                  (with-drawing-options (stream :ink (av-query-ink present-p))
                    (if (emptyp string)
                        (with-text-face (stream :italic)
                          (describe-presentation-type type stream 1))
                        (format stream "~a" string))))))))
    (let ((redisplayed-p nil))
      (updating-output (stream :unique-id :dialog-gadget
                               :cache-value (list type view)
                               :cache-test #'equal)
        (setf redisplayed-p t)
        (let ((contents (cond (default-supplied-p
                               (present-to-string default type :view view))
                              ((stringp default)
                               default))))
          (make-instance 'standard-input-editing-stream
                         :stream stream :open-p nil
                         :initial-contents contents
                         :input-sensitizer #'sensitizer)))
      (unless redisplayed-p
        (when-let ((stream (av-query-prompt present-p)))
          (redisplay-output-record (%stream-editor-record stream) stream))))))

(define-default-presentation-method accept
    (type stream (view textual-dialog-view) &key default query-identifier &allow-other-keys)
  (if (typep stream 'accept-values-mixin)
      (let* ((object (find-av-query query-identifier stream))
             (prompt (av-query-prompt object)))
        (av-focus-stream prompt object *av-query-event*))
      (accepting-values (stream)
        (accept type :stream stream :view view :default default
                     :query-identifier query-identifier :prompt nil))))

(defun decode-indirect-view (type view frame-manager &key query-identifier read-only)
  (declare (ignore query-identifier))
  (let ((type (expand-presentation-type-abbreviation type)))
    (cond ((not (and frame-manager (typep view 'gadget-dialog-view)))
           view)
          ((and read-only (not (presentation-subtypep type 'string)))
           view)
          (t
           (let ((gadget-view (compute-default-gadget-view type view)))
             (if (eq gadget-view +textual-dialog-view+)
                 view
                 gadget-view))))))

;;; Use TEXTUAL-DIALOG-VIEW as default for views that not implemented, but first
;;; try to find a matching view (currently hardcoded). -- jd 2025-12-29

(defun compute-default-gadget-view (type view)
  (declare (ignore view))
  (cond
    ((presentation-subtypep type 'boolean)
     +toggle-button-view+)
    ((presentation-subtypep type 'completion)
     +option-pane-view+)
    ((presentation-subtypep type 'subset-completion)
     +check-box-view+)
    ((and (presentation-subtypep type 'real)
          (destructuring-bind (&optional low high)
              (decode-parameters type)
            (and (realp low) (realp high))))
     +slider-view+)
    ((presentation-subtypep type 'string)
     +text-field-view+)
    (t
     +textual-dialog-view+)))

(define-default-presentation-method accept-present-default
    (type stream (view gadget-dialog-view) default default-supplied-p
          present-p query-identifier &rest args)
  (apply-presentation-generic-function accept-present-default
                                       type stream (compute-default-gadget-view type view)
                                       default default-supplied-p
                                       present-p query-identifier args))

(define-default-presentation-method accept
    (type stream (view gadget-dialog-view) &key default default-type query-identifier)
  (funcall-presentation-generic-function accept
                                         type
                                         stream
                                         (compute-default-gadget-view type view)
                                         :default default
                                         :default-type default-type
                                         :query-identifier query-identifier))

(define-dialog-accept-methods (boolean toggle-button-view)
  (make-output-record-from-view view stream query-identifier
   :value default
   :value-changed-callback (%standard-value-changed-callback present-p)))

(defun choice-label (stream name printer text-style)
  "NAME, or a record of what the PRINTER of the program draws for it."
  (if (member printer (list 'write-token #'write-token))
      name
      (with-output-to-output-record (stream)
        (with-drawing-options (stream :ink +foreground-ink+
                                      :text-style (or text-style
                                                      (make-text-style :sans-serif nil nil)))
          (funcall printer name stream)
          (stream-close-text-output-record stream)))))

(defun make-choice-button (stream view indicator-type id name printer)
  (let ((options (loop for (option value) on (view-gadget-initargs view) by #'cddr
                       when (member option '(:background :foreground :text-style))
                         append (list option value))))
    (apply #'make-pane 'toggle-button
           :indicator-type indicator-type :id id
           :label (choice-label stream name printer (getf options :text-style))
           options)))

(define-dialog-accept-methods (completion radio-box-view)
  (let* ((buttons (loop for choice in sequence
                        collect (make-choice-button stream view :one-of
                                                    (funcall value-key choice)
                                                    (funcall name-key choice) printer)))
         (selection (find default buttons :test test :key #'gadget-id)))
    (make-output-record-from-view view stream query-identifier
     :choices buttons
     :current-selection selection
     :value-changed-callback (%standard-value-changed-callback
                              present-p #'gadget-id))))

(define-dialog-accept-methods (subset-completion check-box-view)
  (let* ((buttons (loop for choice in sequence
                        collect (make-choice-button stream view :some-of
                                                    (funcall value-key choice)
                                                    (funcall name-key choice) printer)))
         (selection (remove-if-not (lambda (x)
                                     (find (gadget-id x) default :test test))
                                   buttons)))
    (make-output-record-from-view view stream query-identifier
     :choices buttons
     :current-selection selection
     :value-changed-callback (%standard-value-changed-callback
                              present-p (lambda (item)
                                          (map 'list #'gadget-id item))))))

(defun choice-name-key (stream view choices name-key printer)
  "NAME-KEY, or a function to a record of what the PRINTER of the program draws for a choice. The
records are made at once, as the gadget asks for them when no dialog is displayed."
  (if (member printer (list 'write-token #'write-token))
      name-key
      (let ((labels (make-hash-table))
            (text-style (getf (view-gadget-initargs view) :text-style)))
        (map nil (lambda (choice)
                   (setf (gethash choice labels)
                         (choice-label stream (funcall name-key choice) printer text-style)))
             choices)
        (lambda (choice)
          (or (gethash choice labels) (funcall name-key choice))))))

(define-dialog-accept-methods (completion option-pane-view)
  (flet ((generate-callback (query)
           (lambda (pane item)
             (declare (ignore pane))
             (av-change-query query item))))
    (make-output-record-from-view view stream query-identifier
     :mode :exclusive
     :test test
     :value default
     :name-key (choice-name-key stream view sequence name-key printer)
     :value-key value-key
     :items sequence
     :value-changed-callback (generate-callback present-p))))

(define-dialog-accept-methods (completion list-pane-view)
  (make-output-record-from-view view stream query-identifier
   :mode :exclusive
   :test test
   :value default
   :name-key (choice-name-key stream view sequence name-key printer)
   :value-key value-key
   :items sequence
   :value-changed-callback (%standard-value-changed-callback present-p)))

(define-dialog-accept-methods (subset-completion list-pane-view)
  (make-output-record-from-view view stream query-identifier
   :mode :nonexclusive
   :test test
   :value default
   :name-key (choice-name-key stream view sequence name-key printer)
   :value-key value-key
   :items sequence
   :value-changed-callback (%standard-value-changed-callback present-p)))

(define-dialog-accept-methods (real slider-view :gadget-default low)
  (make-output-record-from-view view stream query-identifier
   :value default
   :max-value high ; presentation parameter
   :min-value low  ; presentation parameter
   :show-value-p (gadget-show-value-p view)
   :decimal-places (slider-decimal-places view)
   :orientation (slider-orientation view)
   :value-changed-callback (%standard-value-changed-callback present-p)))

(define-dialog-accept-methods (integer slider-view :gadget-default low)
  (make-output-record-from-view view stream query-identifier
   :value default
   :max-value high ; presentation parameter
   :min-value low  ; presentation parameter
   :show-value-p (gadget-show-value-p view)
   :number-of-quanta (1+ (- high low))
   :orientation (slider-orientation view)
   :value-changed-callback (%standard-value-changed-callback present-p #'round)))

;;; The border is an object on a line of text, whose height is forgotten when the
;;; record that contains the line is closed. The cursor is left on the last line that
;;; the gadget covers, so that the next line is below it.
(defun output-bordered-gadget (stream gadget)
  (let ((border (surrounding-output-with-border (stream :shape :rounded
                                                        :radius 3
                                                        :background +background-ink+
                                                        :foreground +foreground-ink+
                                                        :move-cursor t)
                  (with-output-as-gadget (stream)
                    gadget))))
    (stream-close-text-output-record stream)
    (with-bounding-rectangle* (nil nil right bottom) border
      (setf (stream-cursor-position stream)
            (values right (- bottom (stream-line-height stream)))))))

(defun output-text-field (stream view &rest initargs)
  (let* ((width (getf (view-gadget-initargs view) :width))
         (columns (and width (getf (view-gadget-initargs view) :ncolumns 1))))
    (output-bordered-gadget
     stream
     (apply #'make-gadget-pane-from-view view stream
            :width (or width 200)
            (append initargs (and columns (list :ncolumns columns)))))))

(define-dialog-accept-methods (string text-field-view :gadget-default "")
  (output-text-field stream view
                     :value default
                     :value-changed-callback (%standard-value-changed-callback present-p)))

(defun query-text-line (query)
  "What a text field shows for QUERY, or NIL if its value has no text on one line that can be read."
  (let ((value (query-current-value query))
        (type (query-current-ptype query)))
    (cond (type
           (multiple-value-bind (text acceptable-p)
               (try-present-acceptably-to-string value type +textual-view+)
             (and acceptable-p
                  (not (find #\Newline text))
                  text)))
          ((stringp value) value)
          (t ""))))

(defun output-field-of-query (query type stream view text displayed)
  "Display TEXT in a field that QUERY reads when the user leaves or finishes it. Call DISPLAYED if
the field is made and not kept."
  (flet ((read-field (gadget)
           (declare (ignore gadget))
           (av-read-field query)))
    (updating-output (stream :unique-id :dialog-gadget
                             :cache-value (list type view)
                             :cache-test #'dialog-gadget-cache-test)
      (funcall displayed)
      (output-text-field stream view
                         :value text
                         :value-changed-callback (lambda (gadget new-text)
                                                   (declare (ignore gadget))
                                                   (setf (query-unread-text query) new-text))
                         :activate-callback #'read-field
                         :focus-out-callback #'read-field))))

;;; Unlike the text of a string, the text of another type is no value after each key.
(define-default-presentation-method accept-present-default
    (type stream (view text-field-view) default default-supplied-p
     present-p query-identifier &rest args)
  (let ((text (and (typep present-p 'accept-values-query) (query-text-line present-p)))
        (redisplayed-p nil))
    (cond (text
           (let ((record (output-field-of-query present-p type stream view text
                                                (lambda () (setf redisplayed-p t)))))
             (unless (or redisplayed-p (query-unread-text present-p))
               (let ((gadget (gadget (find-child-output-record record nil
                                                               'gadget-output-record))))
                 (unless (equal text (gadget-value gadget))
                   (setf (gadget-value gadget :invoke-callback nil) text))))))
          (t
           (apply-presentation-generic-function accept-present-default
                                                type stream +textual-dialog-view+
                                                default default-supplied-p
                                                present-p query-identifier args)))))

(define-default-presentation-method accept
    (type stream (view text-field-view) &key default query-identifier &allow-other-keys)
  (if (typep stream 'accept-values-mixin)
      (let ((gadget (query-text-gadget (find-av-query query-identifier stream))))
        (if gadget
            (when (gadget-active-p gadget)
              (activate-callback gadget (gadget-client gadget) (gadget-id gadget)))
            (funcall-presentation-generic-function accept type stream +textual-dialog-view+
                                                   :default default
                                                   :query-identifier query-identifier)))
      (accepting-values (stream)
        (accept type :stream stream :view view :default default
                     :query-identifier query-identifier :prompt nil))))

(define-dialog-accept-methods (string text-editor-view :gadget-default "")
  (let* ((callback (%standard-value-changed-callback present-p))
         (gadget (make-gadget-pane-from-view view stream
                  :value default
                  :value-changed-callback callback)))
    (output-bordered-gadget stream gadget)))

;;; A gadget that's not in the spec but which would be useful. While rather
;;; similar to OPTION-PANE dialog view, it may be used inline. Also it tests if
;;; we can activate dialogs that are not streams nor gadgets. -- jd 2025-12-19

(defclass pop-up-menu-view (gadget-dialog-view)
  ()
  (:documentation "A dialog view that presents the elements of a
COMPLETION presentation type as a pop-up menu."))

(defun pop-up-menu-text (value value-p sequence test value-key name-key)
  "The name of the choice that VALUE is, or blanks in the length of the longest name."
  (if-let ((position (and value-p (position value sequence :test test :key value-key))))
    (funcall name-key (elt sequence position))
    (make-string (reduce #'max sequence :key (lambda (item) (length (funcall name-key item)))
                                        :initial-value 1)
                 :initial-element #\space)))

(define-presentation-method accept-present-default
    ((type completion) stream (view pop-up-menu-view)
     default default-supplied-p present-p query-identifier)
  (declare (ignore present-p query-identifier))
  ;; The record is always redisplayed to account for styles (i.e 'selected') and
  ;; default values. We still provice CACHE-VALUE for the test compatibility
  ;; with other dialog gadgets. -- jd 2025-12-19
  (let ((record (updating-output (stream :unique-id :dialog-gadget
                                         :cache-value (list type view)
                                         :cache-test (constantly nil))
                  (surrounding-output-with-border
                      (stream :shape :inset :move-cursor t
                              :padding 0 :padding-left 2)
                    (write-string (pop-up-menu-text default default-supplied-p sequence
                                                    test value-key name-key)
                                  stream)))))
    record))

(define-presentation-method accept
    ((type completion) stream (view pop-up-menu-view) &key query-identifier &allow-other-keys)
  (multiple-value-bind (new-value item event)
      (menu-choose (map 'list
                        #'(lambda (item)
                            `(,(funcall name-key item)
                              :value ,(funcall value-key item)))
                        sequence)
                   :associated-window stream)
    (declare (ignore item))
    (cond ((typep stream 'accept-values-mixin)
           (when-let ((query (and event (find-av-query query-identifier stream))))
             (av-change-query query new-value)))
          (event
           (throw-object-ptype new-value type))
          (t
           (abort)))))
