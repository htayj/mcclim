;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998-2000 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2001-2002 by Tim Moore <moore@bricoworks.com>
;;;  (c) copyright 2019 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Implementation of presentation translators as defined in 23.7.
;;;

(in-package #:clim-internals)


;;; 23.7.1 Defining Presentation Translators
(defclass presentation-translator ()
  ((name :reader name :initarg :name)
   (from-type :reader from-type :initarg :from-type)
   (to-type :reader to-type :initarg :to-type)
   (gesture :reader gesture :initarg :gesture)
   (tester :reader tester :initarg :tester)
   (tester-definitive :reader tester-definitive :initarg :tester-definitive)
   (documentation :reader translator-documentation :initarg :documentation)
   (pointer-documentation :reader pointer-documentation
                          :initarg :pointer-documentation)
   (menu :reader menu :initarg :menu)
   (priority :reader priority :initarg :priority :initform 0)
   (translator-function :reader translator-function
                        :initarg :translator-function)))

(defmethod initialize-instance :after
    ((obj presentation-translator) &key from-type to-type &allow-other-keys)
  (unless (slot-boundp obj 'pointer-documentation)
    (setf (slot-value obj 'pointer-documentation)
          (translator-documentation obj)))
  (unless (get-ptype from-type)
    (error "~s is not a presentation type." from-type))
  (unless (get-ptype to-type)
    (error "~s is not a presentation type." to-type)))

(defmethod print-object ((obj presentation-translator) stream)
  (print-unreadable-object (obj stream)
    (format stream "Translator ~s from ~s to ~s"
            (name obj) (from-type obj) (to-type obj))))

(defclass presentation-action (presentation-translator)
  ())

(defmethod initialize-instance :after ((obj presentation-action)
                                       &key &allow-other-keys)
  (setf (slot-value obj 'tester-definitive) t))

(defmethod print-object ((obj presentation-action) stream)
  (print-unreadable-object (obj stream)
    (if-let ((to-type (to-type obj)))
      (format stream "Action ~s on ~s for ~s" (name obj) (from-type obj) to-type)
      (format stream "Action ~s on ~s" (name obj) (from-type obj)))))

;; Wraps the tester function with a test that determines if the
;; command is enabled.
(defclass presentation-command-translator (presentation-translator)
  ())

(defmethod initialize-instance :after ((obj presentation-command-translator)
                                       &key tester command-name)
  (setf (slot-value obj 'tester)
        #'(lambda (&rest args)
            (if (command-enabled command-name *application-frame*)
                (maybe-apply tester args)
                nil))))

(defclass selection-translator (presentation-translator)
  ())

;;; This lives in a command table

(defvar *current-translator-cache-generation* 0
  "This is incremented whenever presentation translators are defined,
and used to ensure that presentation-translators-caches are up to date.")
(defvar *translator-cache-lock* (clim-sys:make-lock "translator cache"))

(defclass translator-table ()
  ((translators
    :accessor translators :initarg :translators
    :initform (make-hash-table :test #'eq)
    :documentation "Translators keyed by name.")
   (places
    :reader translator-places
    :initform (make-hash-table :test #'eq)
    :documentation "Numbers in the order of definition, keyed by name.")
   (definitions :accessor translator-definitions :initform 0)
   (simple-type-translators :accessor simple-type-translators
                            :initarg :simple-type-translators
                            :initform (make-hash-table :test #'eq)
                            :documentation "Holds transators with a simple
  from-type (i.e. doesn't contain \"or\" or \"and\").")
   (cache-generation
    :initform 0
    :accessor translator-table-cache-generation)
   (cache
    :initform (make-hash-table :test #'equal)
    :reader translator-table-cache)))

(defun invalidate-translator-caches ()
  (clim-sys:with-lock-held (*translator-cache-lock*)
    (incf *current-translator-cache-generation*)))

(defun presentation-translators-cache (table)
  (check-type table translator-table)
  (let ((cache (translator-table-cache table))
        (cache-generation (translator-table-cache-generation table)))
    (unless (or (= cache-generation *current-translator-cache-generation*)
                (zerop (hash-table-size cache)))
      (clrhash cache))
    (setf (translator-table-cache-generation table)
          *current-translator-cache-generation*)
    cache))

(defun cached-translators (table key)
  "The translators for KEY, and the generation in which others may be cached."
  (clim-sys:with-lock-held (*translator-cache-lock*)
    (values (gethash key (presentation-translators-cache table))
            *current-translator-cache-generation*)))

(defun cache-translators (table key translators generation)
  "Keep TRANSLATORS, unless a translator was defined or removed since GENERATION."
  (clim-sys:with-lock-held (*translator-cache-lock*)
    (when (= generation *current-translator-cache-generation*)
      (setf (gethash key (presentation-translators-cache table)) translators)))
  translators)

(defun default-translator-tester (object-arg &key &allow-other-keys)
  (declare (ignore object-arg))
  t)

(defun add-translator (table translator)
  "A translator that is defined again keeps its place among the others."
  (let ((name (name translator)))
    (setf (gethash name (translators table)) translator)
    (ensure-gethash name (translator-places table)
                    (incf (translator-definitions table))))
  (note-translator-gesture (gesture translator))
  (invalidate-translator-caches)
  translator)

(defun remove-translator (table translator)
  (let ((presentation-translators
          (if (symbolp table)
              (presentation-translators (find-command-table table))
              table))
        (translator-name
          (if (symbolp translator)
              translator
              (name translator))))
    (remhash translator-name (translators presentation-translators))
    (remhash translator-name (translator-places presentation-translators)))
  (invalidate-translator-caches)
  translator)

(defun make-translator-fun (args body)
  (cond ((null args)
         (warn "OBJECT parameter is obligatory (adding ignored parameter)")
         (let ((object-arg (gensym "OBJECT-ARG")))
           `(lambda (,object-arg &key &allow-other-keys)
              (declare (ignore ,object-arg))
              ,@body)))
        (t
         (flet ((keyword-argument (arg)
                  (if (and (symbolp arg) (some #'lower-case-p (symbol-name arg)))
                      `((,(make-keyword (string-upcase arg)) ,arg))
                      arg)))
           `(lambda (,(first args) &key ,@(mapcar #'keyword-argument (rest args))
                     &allow-other-keys)
              (declare (ignorable ,(first args)))
              ,@body)))))

(defun make-documentation-fun (doc-arg)
  (cond ((and doc-arg (symbolp doc-arg))
         doc-arg)
        ((consp doc-arg)
         (make-translator-fun (car doc-arg) (cdr doc-arg)))
        ((stringp doc-arg)
         `(lambda (object &key stream &allow-other-keys)
            (declare (ignore object))
            (write-string ,doc-arg stream)))
        ((null doc-arg)
         `(lambda (object &key presentation stream &allow-other-keys)
            (present object (presentation-type presentation)
                     :stream stream :sensitive nil)))
        (t (error "Can't handle doc-arg ~S" doc-arg))))

(defun compute-translator-or-action-initargs
    (name from-type to-type gesture tester tester-definitive
     documentation documentationp pointer-documentation pointer-documentation-p
     menu priority arglist body)
  (let* ((real-from-type (expand-presentation-type-abbreviation from-type))
         (real-to-type (expand-presentation-type-abbreviation to-type)))
    `(:name ',name
      :from-type ',real-from-type
      :to-type ',real-to-type
      :gesture ',gesture
      :tester ,(if (symbolp tester)
                   `',tester
                   `(function ,(make-translator-fun (car tester) (cdr tester))))
      :tester-definitive ',tester-definitive
      :documentation (function ,(make-documentation-fun
                                 (if documentationp
                                     documentation
                                     (command-name-from-symbol name))))
      ,@(when pointer-documentation-p
          `(:pointer-documentation
            (function ,(make-documentation-fun pointer-documentation))))
      :menu ',menu
      :priority (or ,priority 0)
      :translator-function (function ,(make-translator-fun arglist body)))))

;; In a macro expansion SBCL compiles a constructor for each literal name.
(defun make-translator (class &rest initargs)
  (apply #'make-instance class initargs))

(defmacro define-presentation-translator
    (name (from-type to-type command-table
           &rest translator-options
           &key (gesture :select)
                (tester 'default-translator-tester testerp)
                (tester-definitive (if testerp nil t))
                (documentation nil documentationp)
                (pointer-documentation nil pointer-documentation-p)
                (menu t)
                (priority 0)
                (translator-class 'presentation-translator)
           &allow-other-keys)
     arglist
     &body body)
  ;; null tester should be the same as no tester
  (unless tester
    (setq tester 'default-translator-tester)
    (setq tester-definitive t))
  (let ((initargs (compute-translator-or-action-initargs
                   name from-type to-type gesture tester tester-definitive
                   documentation documentationp
                   pointer-documentation pointer-documentation-p
                   menu priority arglist body)))
    (with-keywords-removed (translator-options
                            (:gesture :tester :tester-definitive :documentation
                             :pointer-documentation :menu :priority
                             :translator-class))
      `(add-translator
        (presentation-translators (find-command-table ',command-table))
        (make-translator ',translator-class ,@initargs ,@translator-options)))))

(defmacro define-presentation-action
    (name (from-type to-type command-table
           &key (gesture :select)
                (tester 'default-translator-tester)
                (documentation nil documentationp)
                (pointer-documentation nil pointer-documentation-p)
                (menu t)
                (priority 0))
     arglist
     &body body)
  (let ((initargs (compute-translator-or-action-initargs
                   name from-type to-type gesture tester t
                   documentation documentationp
                   pointer-documentation pointer-documentation-p
                   menu priority arglist body)))
    `(add-translator
      (presentation-translators (find-command-table ',command-table))
      (make-translator 'presentation-action ,@initargs))))

(defmacro define-presentation-to-command-translator
    (name (from-type command-name command-table
           &key (gesture :select)
                (tester 'default-translator-tester)
                (documentation nil documentationp)
                (pointer-documentation (command-name-from-symbol command-name))
                (menu t)
                (priority 0)
                (echo t)
                (maintain-history t))
     arglist
     &body body)
  (let ((command-args (gensym "COMMAND-ARGS")))
    `(define-presentation-translator ,name
         (,from-type (command :command-table ,command-table) ,command-table
                     :gesture ,gesture
                     :tester ,tester
                     :tester-definitive t
                     ,@(and documentationp `(:documentation ,documentation))
                     :pointer-documentation ,pointer-documentation
                     :menu ,menu
                     :priority ,priority
                     :translator-class presentation-command-translator
                     :command-name ',command-name)
         ,arglist
       (let ((,command-args (let () ,@body)))
         (values (cons ',command-name ,command-args)
                 '(command :command-table ,command-table)
                 '(:echo ,echo :maintain-history ,maintain-history))))))

(defmacro define-selection-translator
    (name (from-type to-type command-table &rest args &key &allow-other-keys)
     arglist &body body)
  (with-current-source-form (arglist)
    (let* ((forbidden-args '(context-type frame event window x y))
           (intersection (intersection arglist forbidden-args :test #'string=)))
      (unless (null intersection)
        (error "Selection translator ~s arglist can't have args ~a but has ~a."
               name forbidden-args intersection))))
  (with-keywords-removed (args (:translator-class :tester-definitive :gesture))
    `(define-presentation-translator ,name
         (,from-type ,to-type ,command-table
                     :gesture :select
                     :tester-definitive t
                     :translator-class selection-translator
                     ,@args)
         ,arglist
       ,@body)))


;;; 23.7.2 Presentation Translator Functions

(defun find-presentation-translators (from-type to-type command-table)
  (let* ((command-table (find-command-table command-table))
         (from-name     (presentation-type-name from-type))
         (to-name       (presentation-type-name to-type))
         (cache-key     (cons from-name to-name))
         (cache-table   (presentation-translators command-table))
         (generation    nil))
    (multiple-value-bind (translators current) (cached-translators cache-table cache-key)
      (when translators
        (return-from find-presentation-translators translators))
      (setf generation current))
    (let ((translator-vector (make-array 8 :adjustable t :fill-pointer 0))
          (table-counter 0))
      (do-command-table-inheritance (table command-table)
        ;; We need to go over each translator in all tables, because
        ;; the FROM-TYPE may be a subtype of a translator FROM-TYPE
        ;; despite not having the same presentation metaclass, like
        ;; "meta" presentation types OR, AND etc. -- jd 2020-06-24
        (loop with translator-table = (presentation-translators table)
              with places = (translator-places translator-table)
              for tr being the hash-values of (translators translator-table)
                using (hash-key name)
              if (and (stupid-subtypep from-type (from-type tr))
                      (stupid-subtypep (to-type tr) to-type))
                do (vector-push-extend (list tr table-counter (gethash name places))
                                       translator-vector))
        (incf table-counter))
      (let ((from-super-names nil))
        (map-over-ptype-superclasses (lambda (super)
                                         (push (type-name super)
                                               from-super-names))
                                     from-name)
        (setq from-super-names (nreverse from-super-names))
        ;; The Spec mentions "high order priority" and "low order priority"
        ;; without saying what that is!  Fortunately, the Franz CLIM user guide
        ;; says that high order priority is (floor priority 10), low order
        ;; priority is (mod priority 10) That's pretty wacked...
        (flet ((translator-lessp (a b)
                 (nest
                  (destructuring-bind (tr-a table-num-a place-a) a)
                  (destructuring-bind (tr-b table-num-b place-b) b)
                  (multiple-value-bind (hi-a low-a) (floor (priority tr-a) 10))
                  (multiple-value-bind (hi-b low-b) (floor (priority tr-b) 10))
                  (let* ((a-name (presentation-type-name (from-type tr-a)))
                         (b-name (presentation-type-name (from-type tr-b)))
                         ;; FROM-TYPE of a translator may be a "meta"
                         ;; presentation type like OR and AND. in this
                         ;; case POSITION will yield NIL. We give them
                         ;; the lowest precedence because they are not
                         ;; in the presentation class precedence list.
                         ;; -- jd 2020-06-24
                         (a-prec (or (position a-name from-super-names)
                                     (length from-super-names)))
                         (b-prec (or (position b-name from-super-names)
                                     (length from-super-names))))
                    (cond
                      ;; 1. High order priority
                      ((> hi-a hi-b) (return-from translator-lessp t))
                      ((< hi-a hi-b) (return-from translator-lessp nil))
                      ;; 2. More specific "from type"
                      ((< a-prec b-prec) (return-from translator-lessp t))
                      ((> a-prec b-prec) (return-from translator-lessp nil))
                      ;; 3. Low order priority
                      ((> low-a low-b) (return-from translator-lessp t))
                      ((< low-a low-b) (return-from translator-lessp nil))
                      ;; 4. Command table inheritance
                      ((/= table-num-a table-num-b) (< table-num-a table-num-b))
                      ;; 5. The first one defined, as on Genera
                      (t (< place-a place-b)))))))
          ;; Add translators to their caches.
          (let* ((sorted (sort translator-vector #'translator-lessp))
                 (translators (map 'list #'car sorted)))
            (cache-translators cache-table cache-key
                               (remove-duplicates translators :from-end t)
                               generation)))))))

;;; When we test the presentation translator we may do it for various reasons.
;;;
;;; - display the presentation type menu (we ignore all gesture criteria)
;;; - throw the applicable presentation matched with the input event
;;; - display the pointer documentation under the pointer (partial match)
;;; - highlight the applicable presentation under the pointer (ditto)
;;;
;;; To fulfill these requirements the function TEST-PRESENTATION-TRANSLATOR
;;; accepts five keyword parameters:
;;;
;;; - FOR-MENU :: ignore all input criteria and test only for applicability
;;; - GESTURE-TYPE, BUTTON and MODIFIER-STATE :: criteria for a partial match
;;; - EVENT :: verify whether the argument matches the translator's gesture
;;;
;;; It is explicitly unspecified what happens when EVENT and MODIFIER-STATE
;;; are supplied. McCLIM exploits this undefined behvaior as follows:
;;;
;;; 1. When FOR-MENU is not NIL then all matching criteria are :IGNORE.
;;; 2. When any supplied criteria is not NIL then the event is ignored.
;;; 3. Otherwise matching criteria are initialized based on EVENT.
;;;
;;; Matching criteria are:
;;;
;;; - gesture-type   :: the 2nd argument to DEFINE-GESTURE-NAME
;;; - button         :: a bitmask of pressed pointer buttons
;;; - modifier-state :: a bitmask of pressed keyboard modifiers
;;;
;;; -- jd 2023-02-02
(defun context-subtypep (to-type context-type)
  "Return true if a translator to TO-TYPE can apply in CONTEXT-TYPE. Parameters are
ignored, except those of OR and AND, which are types."
  (flet ((compound-p (type)
           (member (presentation-type-name type) '(or and))))
    (if (or (compound-p to-type) (compound-p context-type))
        (values (presentation-subtypep to-type context-type))
        (nominal-subtypep to-type context-type))))

(defun test-presentation-translator
    (translator presentation context-type frame window x y
     &key for-menu event gesture-type button modifier-state)
  (if (or (null event) gesture-type button modifier-state)
      (setf modifier-state (or modifier-state 0)
            button (or button :ignore)
            gesture-type (or gesture-type :ignore))
      (setf modifier-state (typecase event
                             (device-event
                              (event-modifier-state event))
                             (otherwise
                              :ignore))
            button (typecase event
                     (pointer-button-event
                      (pointer-event-button event))
                     (pointer-event
                      (pointer-button-state event))
                     (otherwise
                      :ignore))
            gesture-type (event-type event)))
  (when (and (or (eq (gesture translator) t)
                 (event-data-matches-gesture-p
                  (if for-menu :ignore gesture-type)
                  (if for-menu :ignore button)
                  (if for-menu :ignore modifier-state)
                  `((:indirect ,(gesture translator) t))))
             (or (null *required-gesture-type*)
                 (member *required-gesture-type* (gesture-name-types (gesture translator)))))
    (let ((from-type (from-type translator))
          (to-type (to-type translator))
          (ptype (presentation-type presentation))
          (object (presentation-object presentation)))
      (and ;; We call PRESENTATION-SUBTYPEP because applicable translators are
           ;; matched only by the presentation type's name.
           ;;
           ;; - we ignore the parameters of FROM-TYPE - it is correct because
           ;; when the type has parameters we always call PRESENTATION-TYPEP
           ;;
           ;; - we compare TO-TYPE again, because FIND-PRESENTATION-TRANSLATORS
           ;; also returns translators to unrelated types when OR, AND or
           ;; COMPLETION is involved, and a definitive tester would let them
           ;; through. The parameters of CONTEXT-TYPE are tested on the
           ;; translated object unless the tester is definitive
           ;;
           ;; -- jd 2020-09-01
           (nominal-subtypep ptype from-type)
           (context-subtypep to-type context-type)
           (or (null (decode-parameters from-type))
               (presentation-typep object from-type))
           (or (null (tester translator))
               (funcall (tester translator) object
                        :presentation presentation :context-type context-type
                        :frame frame :window window :x x :y y :event event))
           (or (tester-definitive translator)
               (null (decode-parameters context-type))
               (presentation-typep
                (call-presentation-translator translator presentation context-type
                                              frame event window x y)
                context-type))
           t))))

(defun sensitive-presentations (record x y)
  "The presentations in RECORD at X, Y, inferiors first. Without X and Y, all of them."
  (if (and (presentationp record)
           (presentation-subtypep (presentation-type record) 'blank-area))
      (list record)
      (collect (collect-presentation)
        (labels ((visit (record)
                   (if (and x y)
                       (map-over-output-records-containing-position #'visit record x y)
                       (map-over-output-records #'visit record))
                   (when (and (presentationp record)
                              (or (and (null x) (null y))
                                  (presentation-contains-position record x y)))
                     (collect-presentation record))))
          (visit record))
        (collect-presentation))))

(defun map-applicable-translators (func presentation input-context frame window x y
                                   &key event modifier-state for-menu button)
  (labels ((process-presentation (context presentation)
             (let* ((context-ptype (first context))
                    (maybe-translators
                      (find-presentation-translators (presentation-type presentation)
                                                     context-ptype
                                                     (frame-command-table frame))))
               ;; KLUDGE the function FRAME-PRINT-POINTER-DOCUMENTATION passes
               ;; :MENU :FOR-DOCUMENTATION to match translators that are
               ;; specified with :MENU NIL. This is to hint other modifiers in
               ;; the pointer documentation pane. -- jd 2021-02-25
               (loop for translator in maybe-translators
                     when (and (or (not for-menu)
                                   (eql for-menu :for-documentation)
                                   (eql for-menu (menu translator)))
                               (test-presentation-translator
                                translator presentation context-ptype
                                frame window x y
                                :event event :modifier-state modifier-state
                                :for-menu for-menu :button button))
                       do (funcall func translator presentation context)))))
    (let ((presentations (sensitive-presentations presentation x y)))
      (dolist (context input-context)
        (dolist (presentation presentations)
          (process-presentation context presentation))))))

(defun find-applicable-translators
    (presentation input-context frame window x y
     &key event modifier-state for-menu fastp)
  (when (and (not modifier-state) (not event))
    (setf modifier-state 0))
  (let ((results nil))
    (flet ((fast-func (translator presentation context)
             (declare (ignore translator presentation context))
             (return-from find-applicable-translators t))
           (slow-func (translator presentation context)
             (push (list translator presentation (input-context-type context))
                   results)))
      (map-applicable-translators (if fastp #'fast-func #'slow-func)
                                  presentation input-context frame window x y
                                  :event event
                                  :modifier-state modifier-state
                                  :for-menu for-menu)
      (nreverse results))))

(defun presentation-matches-context-type
    (presentation context-type frame window x y &key event modifier-state)
  (let* ((ptype (expand-presentation-type-abbreviation (presentation-type presentation)))
         (ctype (expand-presentation-type-abbreviation context-type))
         (table (frame-command-table frame)))
    (and (some (lambda (translator)
                 (test-presentation-translator translator presentation ctype
                                               frame window x y
                                               :event event
                                               :modifier-state modifier-state))
               (find-presentation-translators ptype ctype table))
         t)))

(defgeneric call-presentation-translator
    (translator presentation context-type frame event window x y)
  (:method ((translator presentation-translator) presentation context-type
            frame event window x y)
    ;; Let the translator return an explict ptype of nil to, in effect, abort the
    ;; presentation throw.
    (multiple-value-call
        #'(lambda (object &optional (ptype (to-type translator)) options)
            (values object ptype options))
      (funcall (translator-function translator) (presentation-object presentation)
               :presentation presentation :context-type context-type
               :frame frame :event event :window window :x x :y y)))
  (:method ((translator presentation-action) presentation context-type
            frame event window x y)
    (funcall (translator-function translator) (presentation-object presentation)
             :presentation presentation :context-type context-type
             :frame frame :event event :window window :x x :y y)
    (values nil nil nil)))

(defun document-presentation-translator (translator
                                         presentation
                                         context-type
                                         frame
                                         event
                                         window
                                         x y
                                         &key (stream *standard-output*)
                                           (documentation-type :normal))
  (funcall (if (eq documentation-type :normal)
               (translator-documentation translator)
               (pointer-documentation translator))
           (presentation-object presentation)
           :presentation presentation
           :context-type context-type
           :frame frame
           :event event
           :window window
           :x x
           :y y
           :stream stream))

(defstruct presentation-translator-menu-item
  translator
  presentation
  context)

(defun call-presentation-menu (presentation input-context frame window x y
                               &key (for-menu t) label
                               &aux (items nil) (processed nil))
  (multiple-value-bind (item object event)
      (labels ((document-item (item stream)
                 (document-presentation-translator
                  (presentation-translator-menu-item-translator item)
                  (presentation-translator-menu-item-presentation item)
                  (input-context-type (presentation-translator-menu-item-context item))
                  frame nil window x y :stream stream))
               (add-item (translator presentation context)
                 (let ((key (cons translator presentation)))
                   (unless (member key processed :test #'equal)
                     (push key processed)
                     (let* ((item (make-presentation-translator-menu-item
                                   :translator translator :presentation presentation
                                   :context context))
                            (text (with-output-to-string (stream) (document-item item stream))))
                       (push (list item :documentation text) items))))))
        (map-applicable-translators #'add-item presentation input-context frame window x y
                                    :for-menu for-menu)
        (unless items
          (return-from call-presentation-menu))
        (menu-choose (nreverse items) :associated-window window
                     :printer (lambda (item stream) (document-item (first item) stream))
                     :label label :pointer-documentation *pointer-documentation-output*))
    (declare (ignore object))
    (when item
      (multiple-value-bind (object ptype options)
          (call-presentation-translator
           (presentation-translator-menu-item-translator item)
           (presentation-translator-menu-item-presentation item)
           (input-context-type (presentation-translator-menu-item-context item))
           frame event window x y)
        (when ptype
          (funcall (cdr (presentation-translator-menu-item-context item))
                   object ptype event options))))))



;;; 23.7.3 Finding Applicable Presentations

(defun presentation-box (presentation)
  (multiple-value-list (output-record-hit-detection-rectangle* presentation)))

(defun box-size (box)
  (destructuring-bind (min-x min-y max-x max-y) box
    (* (- max-x min-x) (- max-y min-y))))

(defun box-equal (a b)
  (every #'= a b))

(defun find-preferred-translator (presentation context-type frame window x y priority
                                  &key event modifier-state button)
  "The translator that comes first for PRESENTATION in CONTEXT-TYPE, or NIL. With a
PRIORITY, only if its own is higher; most searches then end before any tester runs."
  (let ((translators (find-presentation-translators (presentation-type presentation)
                                                    context-type
                                                    (frame-command-table frame))))
    (flet ((higher-p (translator)
             (or (null priority) (> (priority translator) priority))))
      (when (some #'higher-p translators)
        (when-let ((translator (find-if (lambda (translator)
                                          (test-presentation-translator
                                           translator presentation context-type
                                           frame window x y
                                           :event event :modifier-state modifier-state
                                           :button button))
                                        translators)))
          (and (higher-p translator) translator))))))

(defun find-presentation-match
    (presentations input-context frame window x y event modifier-state button)
  "Returns presentation, translator, and matching input context. The smallest
presentation that matches any context is the first choice, in the innermost context
that it matches. A translator with a higher priority wins instead, for any presentation
with the same box in any context."
  (let ((entries (stable-sort (mapcar (lambda (presentation)
                                        (let ((box (presentation-box presentation)))
                                          (list presentation box (box-size box))))
                                      presentations)
                              #'< :key #'third))
        (result nil)
        (result-translator nil)
        (result-context nil)
        (result-box nil))
    (loop while (and entries (null result))
          do (let* ((size (third (first entries)))
                    (larger (member size entries :key #'third :test #'/=)))
               (dolist (context input-context)
                 (loop for (presentation box) in (ldiff entries larger)
                       when (or (null result) (box-equal box result-box))
                         do (when-let ((translator (find-preferred-translator
                                                    presentation (input-context-type context)
                                                    frame window x y
                                                    (and result (priority result-translator))
                                                    :event event :modifier-state modifier-state
                                                    :button button)))
                              (setf result presentation
                                    result-translator translator
                                    result-context context
                                    result-box box))))
               (setf entries larger)))
    (values result result-translator result-context)))

(defun find-innermost-presentation-match
    (input-context top-record frame window x y event modifier-state button)
  (flet ((find-match (presentations)
           (multiple-value-bind (presentation translator context)
               (find-presentation-match presentations input-context frame window x y
                                        event modifier-state button)
             (when presentation
               (return-from find-innermost-presentation-match
                 (values presentation translator context))))))
    (find-match (sensitive-presentations top-record x y))
    (find-match (list (make-blank-area-presentation window x y event)))
    nil))

(defun find-innermost-applicable-presentation
    (input-context window x y
     &key (frame *application-frame*) modifier-state event)
  (when (and (not modifier-state) (not event))
    (setf modifier-state 0))
  (values (find-innermost-presentation-match input-context
                                             (stream-output-history window)
                                             frame
                                             window
                                             x y
                                             event
                                             modifier-state
                                             nil)))

(defun find-innermost-presentation-context
    (input-context window x y
     &key (top-record (stream-output-history window))
       (frame *application-frame*) event modifier-state button)
  (when (and (not modifier-state) (not event))
    (setf modifier-state 0))
  (find-innermost-presentation-match input-context
                                     top-record
                                     frame
                                     window
                                     x y
                                     event
                                     modifier-state
                                     button))

(defun throw-highlighted-presentation (presentation input-context event)
  (let ((x (pointer-event-x event))
        (y (pointer-event-y event))
        (window (event-sheet event)))
    (multiple-value-bind (p translator context)
        (find-presentation-match (list presentation) input-context
                                 *application-frame* window x y event nil nil)
      (when p
        (multiple-value-bind (object ptype options)
            (call-presentation-translator translator
                                          p
                                          (input-context-type context)
                                          *application-frame*
                                          event
                                          window
                                          x y)
          (when ptype
            (funcall (cdr context) object ptype event options)))))))

(defun throw-object-ptype (object type &key (input-context *input-context*) sheet)
  (throw-highlighted-presentation
   (make-instance 'standard-presentation
                  :object object :type type
                  :single-box t)
   input-context
   (make-instance 'pointer-button-press-event
                  :sheet sheet
                  :x 0 :y 0
                  :modifier-state 0
                  :button +pointer-left-button+)))

(defun throw-object-ptype* (object type)
  (loop with input-context = *input-context*
        for (context-type . handler) in input-context
        when (presentation-subtypep type context-type)
          do (funcall handler object type
                      (first *delimiter-gestures*)
                      nil)))

;;; This functino should be called at draw-time. For record-time changes see
;;; HIGHLIGHT-OUTPUT-RECORD.
(defun highlight-presentation (record type stream state)
  (funcall-presentation-generic-function highlight-presentation
                                         type record stream state))

(defun set-highlighted-presentation
    (stream presentation &optional (prefer-pointer-window t))
  (declare (ignore prefer-pointer-window))
  (let* ((frame (pane-frame stream))
         (highl (frame-highlited-presentation frame))
         (highlighted-presentation (car highl))
         (highlighted-stream (cdr highl))
         (same-presentation-p (eq presentation highlighted-presentation))
         (unhighlight-p (and highlighted-presentation (not same-presentation-p)))
         (rehighlight-p (and presentation (not same-presentation-p))))
    (flet ((highlight (record sheet state)
             (highlight-output-record record sheet state)))
      (when (or unhighlight-p rehighlight-p)
        (when unhighlight-p
          (highlight highlighted-presentation highlighted-stream :unhighlight))
        (when rehighlight-p
          (highlight presentation stream :highlight))
        (setf (frame-highlited-presentation frame)
              (and presentation (cons presentation stream))))))
  presentation)

(defun unhighlight-highlighted-presentation
    (stream &optional (prefer-pointer-window t))
  (declare (ignore stream prefer-pointer-window))
  (when-let* ((frame *application-frame*)
              (highl (frame-highlited-presentation frame)))
    (setf (frame-highlited-presentation frame) nil)
    (destructuring-bind (presentation . stream) highl
      (highlight-output-record presentation stream :unhighlight)))
  nil)

(defun highlight-applicable-presentation (frame stream input-context
                                          &optional (prefer-pointer-window t))
  (when-let* ((port (port frame))
              (event (synthesize-pointer-motion-event port (port-pointer port)))
              (sheet (event-sheet event)))
    (when (or prefer-pointer-window (eq stream sheet))
      (let ((*input-context* input-context))
        (frame-input-context-wait-handler frame sheet event)))))
