;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998,1999,2000 by Michael McDonald (mikemac@mikemac.com)
;;;  (c) copyright 2000 by Iban Hatchondo (hatchond@emi.u-bordeaux.fr)
;;;  (c) copyright 2000 by Julien Boninfante (boninfan@emi.u-bordeaux.fr)
;;;  (c) copyright 2000,2014 by Robert Strandh (robert.strandh@gmail.com)
;;;  (c) copyright 2004 by Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;  (c) copyright 2019,2020 Jan Moringen <jmoringe@techfak.uni-bielefeld.de>
;;;  (c) copyright 2016-2021 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; The DEFINE-APPLICATION-FRAME macro and supporting code.
;;;

(in-package #:clim-internals)

(defun coerce-pane-name (pane name)
  (setf (slot-value pane 'name) name)
  pane)

(defstruct (pane-definition (:copier nil) (:predicate nil))
  "An element of the option :PANES. OPTIONS has the initargs of a pane given by its type, as
lists of the keyword, the form of its value and a function that returns the value."
  name form maker (type nil) (options '()))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defgeneric find-pane-class-constructor (type &rest options)
    (:documentation "Returns the form that makes a pane of TYPE, or NIL when no pane type of
that name is defined with DEFINE-PANE-TYPE.")
    (:method (type &rest options)
      (declare (ignore type options))
      nil)))

(defmacro define-pane-type (type lambda-list &body body)
  (with-gensyms (key)
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       (defmethod find-pane-class-constructor ((,key (eql ',type)) ,@lambda-list)
         ,@body))))

(defun defined-pane-type-p (type)
  (find-method #'find-pane-class-constructor '() `((eql ,type)) nil))

(defun generate-make-pane (name type options)
  (cond
    ((defined-pane-type-p type)
     `(coerce-pane-name
       ,(apply #'find-pane-class-constructor type :name `',name options)
       ',name))
    ;; Single form which is a function call
    ((and (null options) (listp type))
     `(coerce-pane-name ,type ',name))
    ;; Standard panes denoted by a keyword
    ((eq type :application)
     `(make-clim-application-pane :name ',name ,@options))
    ((eq type :interactor)
     `(make-clim-interactor-pane :name ',name ,@options))
    ((eq type :pointer-documentation)
     `(make-clim-pointer-documentation-pane :name ',name ,@options))
    ((eq type :command-menu)
     `(make-clim-command-menu-pane :name ',name ,@options))
    ((eq type :accept-values)
     `(make-clim-accept-values-pane :name ',name ,@options))
    #+ (or) ;; :LABEL conflicts with :PUSH-BUTTON initarg.
    ((keywordp type)
     `(make-clim-pane ',type :name ',name ,@options))
    ;; Non-standard pane designator passed to the `make-pane'
    (t
     `(make-pane ',type :name ',name ,@options))))

(defun generate-pane-definition (spec)
  (with-current-source-form (spec)
    (destructuring-bind (name type &rest options) spec
      (unless (symbolp name)
        (error "~@<~S is not a valid pane name. It must be a symbol.~@:>" name))
      `(make-pane-definition
        :name ',name :form ',(rest spec)
        :maker (lambda () ,(generate-make-pane name type options))
        ,@(when (and (symbolp type) (not (defined-pane-type-p type)))
            `(:type ',type
              :options (list ,@(loop for (key value) on options by #'cddr
                                     collect `(list ',key ',value (lambda () ,value))))))))))

(defun generate-pane-definitions (panes)
  `(list ,@(mapcar #'generate-pane-definition panes)))

(defun make-named-pane (definition)
  (cons (pane-definition-name definition) (funcall (pane-definition-maker definition))))

(defun generate-layout-clause (layout panes)
  "The clause for LAYOUT, a list of its name, the form for its panes and lists of the name of a pane
and the sizes that it has in this layout. A pane gets its own sizes again in the next layout."
  (destructuring-bind (name &optional form &rest sizes) layout
    (if (and sizes
             (every (lambda (element)
                      (and (typep element '(cons symbol (cons keyword)))
                           (assoc (first element) panes)))
                    sizes))
        `(,name ,@(loop for (pane . options) in sizes
                        collect `(change-space-requirements ,pane ,@options))
                ,form)
        layout)))

(defun generate-layout-constructor (panes layouts)
  `(lambda (fm frame)
     (declare (ignore fm))
     (let ((named-panes (frame-panes-for-layout frame)))
       (declare (ignorable named-panes))
       (let ,(loop for (name . nil) in panes
                   collect `(,name (assoc-value named-panes ',name :test #'eq)))
         (declare (ignorable ,@(mapcar #'car panes)))
         (setf (frame-panes frame)
               (ecase (frame-current-layout frame)
                 ,@(mapcar (lambda (layout) (generate-layout-clause layout panes))
                           layouts)))))))

(defun generate-reinitialize-instance (class-name panes layouts)
  ;; what about inherited methods? perhaps this should be a function that is
  ;; called fro mthe method reinitialize-instance defined in frames.lisp?
  `(defmethod reinitialize-panes-and-layouts ((frame ,class-name))
     (redefine-panes-and-layouts frame
                                 ,(generate-pane-definitions panes)
                                 ,(generate-layout-constructor panes layouts)
                                 ',layouts)))

;;; A frame that is shown when its class is defined again

(defparameter *wrapped-pane-types*
  '(:application :interactor :pointer-documentation :command-menu :accept-values)
  "The types of panes that are made with their borders, label and scroll bars.")

(defun changed-pane-options (old new)
  "The options that differ in the definition NEW of a pane from those in OLD, and whether the pane
can take them. It cannot take the default of an option that is gone."
  (let* ((elsewhere (append +space-requirement-initargs+
                            (when (member (pane-definition-type new) *wrapped-pane-types*)
                              (list* :scroll-bar :display-time :display-after-commands
                                     +clim-pane-wrapper-initargs+))))
         (old-options (remove-if (lambda (option) (member (first option) elsewhere))
                                 (pane-definition-options old)))
         (new-options (remove-if (lambda (option) (member (first option) elsewhere))
                                 (pane-definition-options new))))
    (values (loop for (key form value) in new-options
                  for old-option = (assoc key old-options)
                  unless (and old-option (equal form (second old-option)))
                    collect key and collect (funcall value))
            (and (pane-definition-type new)
                 (eq (pane-definition-type old) (pane-definition-type new))
                 (null (set-difference old-options new-options :key #'first))))))

(defun reinitialization-takes-p (pane options)
  "Whether REINITIALIZE-INSTANCE accepts OPTIONS for PANE. Some are only for MAKE-INSTANCE."
  (let ((keywords (loop for slot in (c2mop:class-slots (class-of pane))
                        append (c2mop:slot-definition-initargs slot))))
    (dolist (method (append (compute-applicable-methods #'reinitialize-instance (list pane))
                            (compute-applicable-methods #'shared-initialize (list pane t))))
      (multiple-value-bind (more allp) (function-keywords method)
        (when allp
          (return-from reinitialization-takes-p t))
        (setf keywords (append more keywords))))
    (loop for key in options by #'cddr
          always (member key keywords))))

(defun pane-of-definition (definition pane)
  "The pane inside PANE that has the type of DEFINITION, if that is given by its type."
  (when-let* ((type (pane-definition-type definition))
              (class (find-concrete-pane-class *pane-realizer* type nil)))
    (find-pane-of-type pane class)))

(defun put-in-place-of (pane other)
  "Give PANE the parent of OTHER, and return a function that takes it back."
  (let ((old-parent (sheet-parent pane))
        (new-parent (sheet-parent other)))
    (flet ((move (from to)
             (when from (sheet-disown-child from pane))
             (when to (sheet-adopt-child to pane))))
      (when new-parent
        (sheet-disown-child new-parent other))
      (move old-parent new-parent)
      (lambda () (move (sheet-parent pane) old-parent)))))

(defun take-first-options (pane other)
  "Let PANE have the sizes and the display time that OTHER was made with, and return a function
that takes them back."
  (let ((sizes (pane-first-size-options pane))
        (display-time (and (typep pane 'clim-stream-pane) (pane-display-time pane))))
    (flet ((take (sizes display-time)
             (setf (pane-first-size-options pane) sizes)
             (when (typep pane 'clim-stream-pane)
               (setf (slot-value pane 'display-time) display-time
                     (pane-needs-redisplay pane) display-time))))
      (take (pane-first-size-options other)
            (and (typep other 'clim-stream-pane) (pane-display-time other)))
      (lambda () (take sizes display-time)))))

(defun plan-named-pane (new old pane)
  "Return the pane for the definition NEW in a list with its name, and if it keeps the pane
inside PANE, which was made for the definition OLD, a function that puts that into its place.
Nothing that is shown changes before the function is called. It returns a function that takes
all back and one that gives the pane its new options."
  (if (and old (equal (pane-definition-form old) (pane-definition-form new)))
      (values (cons (pane-definition-name new) pane) nil)
      (let* ((made (make-named-pane new))
             (new-pane (pane-of-definition new (cdr made)))
             (old-pane (and old new-pane (pane-of-definition new pane))))
        (multiple-value-bind (options possiblep)
            (if old-pane (changed-pane-options old new) (values '() nil))
          (if (and possiblep
                   (eq (class-of old-pane) (class-of new-pane))
                   (reinitialization-takes-p old-pane options))
              (values (if (eq new-pane (cdr made))
                          (cons (car made) old-pane)
                          made)
                      (lambda ()
                        (let ((take-back-options (take-first-options old-pane new-pane))
                              (put-back (put-in-place-of old-pane new-pane)))
                          (values (lambda ()
                                    (funcall take-back-options)
                                    (funcall put-back))
                                  (lambda ()
                                    (when options
                                      (apply #'reinitialize-instance old-pane options)))))))
              (values made nil))))))

(defun install-panes-and-layouts (frame definitions constructor layouts)
  (setf (frame-pane-definitions frame) definitions
        (frame-layout-constructor frame) constructor
        (slot-value frame 'layouts) layouts)
  (unless (member (frame-current-layout frame) layouts :key #'car :test #'eq)
    (setf (slot-value frame 'current-layout) (car (first layouts)))))

(defun lay-out-again (frame functions)
  "Build the layout of FRAME, call FUNCTIONS, and put it into the window."
  (with-bounding-rectangle* (:width width :height height) (frame-top-level-sheet frame)
    (let ((*before-panes-are-shown* functions))
      (generate-panes (frame-manager frame) frame))
    (layout-frame frame width height)))

(defun forget-panes (panes kept)
  "Output to the elements of PANES that are not among KEPT is an error from now on."
  (loop for (nil . pane) in panes
        unless (rassoc pane kept)
          do (map-over-sheets (lambda (sheet)
                                (when (and (typep sheet 'basic-pane)
                                           (not (sheet-grafted-p sheet)))
                                  (setf (pane-awaits-layout-p sheet) nil)))
                              pane)))

(defun replace-named-panes (frame definitions constructor layouts)
  "Show the panes of DEFINITIONS in FRAME. After an error it shows the old ones."
  (let ((old-definitions (frame-pane-definitions frame))
        (old-constructor (frame-layout-constructor frame))
        (old-layouts (frame-layouts frame))
        (old-panes (frame-panes-for-layout frame))
        (panes '()) (exchanges '()) (undo '()) (finish '()))
    (dolist (new definitions)
      (let ((name (pane-definition-name new)))
        (multiple-value-bind (pane exchange)
            (plan-named-pane new (find name old-definitions :key #'pane-definition-name)
                             (assoc-value old-panes name :test #'eq))
          (push pane panes)
          (when exchange
            (push exchange exchanges)))))
    (setf panes (nreverse panes))
    (changing-space-requirements ()
      (call-with-way-back
       frame (frame-current-layout frame)
       (lambda ()
         (disown-frame-panes (frame-manager frame) frame)
         (dolist (exchange exchanges)
           (multiple-value-bind (take-back give-options) (funcall exchange)
             (push take-back undo)
             (push give-options finish)))
         (install-panes-and-layouts frame definitions constructor layouts)
         (setf (frame-panes-for-layout frame) panes)
         (lay-out-again frame finish))
       (lambda ()
         (mapc #'funcall undo)
         (install-panes-and-layouts frame old-definitions old-constructor old-layouts)
         (setf (frame-panes-for-layout frame) old-panes)
         (funcall *take-back-frame-options*))))
    (forget-panes old-panes panes)))

;;; An instance stays obsolete if an error leaves UPDATE-INSTANCE-FOR-REDEFINED-CLASS, and the
;;; next access to it calls that again.
(defvar *redefined-frames* nil
  "NIL, or a list of one list of functions, each of which reinitializes a frame.")

(defun note-redefined-frame (function)
  (if *redefined-frames*
      (push function (first *redefined-frames*))
      (funcall function)))

(defun reinitialize-redefined-frames (class-name)
  (let ((functions (let ((*redefined-frames* (list '())))
                     (make-instances-obsolete (find-class class-name))
                     (map-over-ports (lambda (port)
                                       (map-over-frames #'frame-name :port port)))
                     (first *redefined-frames*))))
    (mapc #'funcall (reverse functions))))

(defun redefine-panes-and-layouts (frame definitions constructor layouts)
  (cond ((and (frame-manager frame) (frame-panes-for-layout frame))
         (let ((donep nil))
           (unwind-protect
                (with-look-and-feel-realization ((frame-manager frame) frame)
                  (replace-named-panes frame definitions constructor layouts)
                  (setf donep t))
             (unless donep
               (funcall *take-back-frame-options*))))
         ;; This is to ensure that we start a new iteration of the top-level
         ;; loop with new bindings etc.
         (signal 'frame-layout-changed :frame frame))
        (t
         (install-panes-and-layouts frame definitions constructor layouts))))

(defun geometry-specification-p (thing)
  (and (alexandria:proper-list-p thing)
       (evenp (length thing))
       (loop for (key nil) on thing by #'cddr
             always (member key '(:left :top :right :bottom :width :height)))))

(defun panes-or-layouts-specification-p (thing)
  (and (alexandria:proper-list-p thing)
       (every (alexandria:of-type '(cons symbol)) thing)))

(defun parse-define-application-frame-options (options)
  ;; Note that options are always of the form (KEY . ARGUMENTS).
  ;; Depending on KEY, ARGUMENTS is expected to have one of two
  ;; shapes:
  ;; 1) an arbitrary list, denoted by * in the INFOS table. In this
  ;;    case, the "value" of the option is just ARGUMENTS.
  ;; 2) a singleton list (that is the option is of the form (KEY
  ;;    VALUE)), denoted by 1 in the INFOS table. In this case the
  ;;    "value" of the option is (first arguments). :TYPE in the INFOS
  ;;    table is the expected type of this value, not of ARGUMENTS.
  (let ((infos '(;; CLIM
                 (:pane                  * :conflicts (:panes :layouts))
                 (:panes                 * :type (satisfies panes-or-layouts-specification-p)
                                           :conflicts (:pane))
                 (:layouts               * :type (satisfies panes-or-layouts-specification-p)
                                           :conflicts (:pane))
                 (:command-table         1 :type (or symbol list))
                 (:command-definer       1 :type symbol)
                 (:menu-bar              1 :type (or symbol list))
                 (:disabled-commands     *)
                 (:top-level             1 :type (cons (or symbol cons) list))
                 (:icon                  1)
                 (:geometry              * :type (satisfies geometry-specification-p))
                 (:resize-frame          1)
                 ;; McCLIM extensions
                 (:current-layout        1 :type symbol)
                 (:pointer-documentation 1)
                 (:reinitialize-frames   * :type (or symbol list))
                 ;; Default initargs
                 (:pretty-name           1)
                 ;; Common Lisp
                 (:default-initargs      *)))
        (all-values '()))
    (labels ((definedp (key)
               (not (eq (getf all-values key 'undefined) 'undefined)))
             (maybe-check-type (key arguments expected-type expected-argument-count)
               (flet ((check-value (value)
                        (when (and expected-type (not (typep value expected-type)))
                          (error "~@<The argument ~S for option ~S is ~
                                  not of type ~A.~@:>"
                                 value key expected-type))
                        value))
                 (ecase expected-argument-count
                   (1
                    (unless (typep arguments '(cons t null))
                      (error "~@<The option ~S takes a single ~
                              argument (not ~@[~{~S~^ ~} which are ~]~
                              ~R).~@:>"
                             key arguments (length arguments)))
                    (check-value (first arguments)))
                   (*
                    (check-value arguments)))))
             (check-names (key description value)
               (let* ((unique   (remove-duplicates value :key #'first :from-end t))
                      (repeated (set-difference value unique :test #'eq)))
                 (when-let ((first-repeated (first repeated)))
                   (with-current-source-form (first-repeated)
                     (error "~@<The ~A name ~S occurs ~
                             multiple times in the ~S option.~@:>"
                            description (first first-repeated) key)))
                 value))
             (parse-option (key arguments)
               (when-let ((info (find key infos :key #'first)))
                 (destructuring-bind (name value-count &key conflicts type) info
                   (declare (ignore name))
                   (cond ((when-let ((other (find-if #'definedp conflicts)))
                            (error "~@<The options ~S and ~S are mutually ~
                                    exclusive.~@:>"
                                   key other)))
                         ((definedp key)
                          (error "~@<The option ~S cannot be supplied ~
                                  multiple times.~@:>"
                                 key))
                         ;; Canonicalize `:pane', `:panes' and `:layouts' to
                         ;; just `:panes' and `:layouts'.
                         ((eq key :pane)
                          (setf (getf all-values :pane)
                                t
                                (getf all-values :panes)
                                `((single-pane ,@arguments))
                                (getf all-values :layouts)
                                `((:default single-pane))))
                         ;; Detect duplicate names in `:panes' and `:layouts'.
                         ((member key '(:panes :layouts))
                          (setf (getf all-values key)
                                (check-names key (if (eq key :panes) "pane" "layout")
                                             (maybe-check-type
                                              key arguments type value-count))))
                         ;; Extract `:pretty-name' from `:default-initargs'.
                         ((eq key :default-initargs)
                          (destructuring-bind
                              (&key ((:pretty-name user-pretty-name) nil pretty-name-p)
                               &allow-other-keys)
                              arguments
                            (when pretty-name-p
                              (parse-option :pretty-name (list user-pretty-name))))
                          (setf (getf all-values :user-default-initargs)
                                (alexandria:remove-from-plist arguments :pretty-name)))
                         (t
                          (setf (getf all-values key)
                                (maybe-check-type key arguments type value-count)))))
                 t)))
      (loop :for option :in options
            :for (key . values) = option
            :do (with-current-source-form (option)
                  (when (not (parse-option key values))
                    (push option (getf all-values :other-options)))))
      (alexandria:remove-from-plist all-values :pane))))

(defmacro define-application-frame (name superclasses slots &rest options)
  (when (null superclasses)
    (setq superclasses '(standard-application-frame)))
  (destructuring-bind (&key panes
                            layouts
                            (command-table (list name) command-table-p)
                            (command-definer t)
                            (menu-bar t menu-bar-p)
                            disabled-commands
                            (top-level '(default-frame-top-level))
                            (icon nil icon-supplied-p)
                            geometry
                            resize-frame
                            ;; McCLIM extensions
                            (pointer-documentation nil pdoc-bar-p)
                            reinitialize-frames
                            ;; Default initargs
                            (pretty-name (string-capitalize name) pretty-name-p)
                            ;; Common Lisp
                            user-default-initargs
                            other-options
                            ;; Helpers
                            (current-layout nil current-layout-p)
                            (frame-arg (gensym "FRAME-ARG")))
      (parse-define-application-frame-options options)
    (setf command-table (alexandria:ensure-list command-table))
    (when (eq command-definer t)
      (setf command-definer
            (alexandria:symbolicate '#:define- name '#:-command)))
    (unless (or panes layouts)
      (setf panes `((single-pane :interactor))))
    (unless layouts
      (setf layouts `((:default (vertically () ,@(mapcar #'car panes))))))
    (unless current-layout
      (setf current-layout (first (first layouts))))
    `(progn
       (defclass ,name ,superclasses
         ,slots
         (:default-initargs
          :name ',name
          :pretty-name ,pretty-name
          ,@(when icon-supplied-p `(:icon ,icon))
          :command-table (find-command-table ',(first command-table))
          :disabled-commands ',disabled-commands
          :menu-bar ',menu-bar
          :pointer-documentation ',pointer-documentation
          :current-layout ',current-layout
          :layouts ',layouts
          :resize-frame ',resize-frame
          :top-level-lambda (lambda (,frame-arg)
                              (,(car top-level) ,frame-arg
                               ,@(cdr top-level)))
          :pane-definitions ,(generate-pane-definitions panes)
          :layout-constructor ,(generate-layout-constructor panes layouts)
          ,@geometry
          ,@user-default-initargs)
         ,@other-options)

       ,(generate-reinitialize-instance name panes layouts)

       ,@(if (car reinitialize-frames)
             `((defmethod update-instance-for-redefined-class :after
                   ((frame ,name) as ds pl &rest initargs)
                 (declare (ignore as ds pl initargs))
                 (note-redefined-frame
                  (lambda ()
                    (let ((*application-frame* frame))
                      (reinitialize-instance
                       frame
                       ,@(and (rest reinitialize-frames) reinitialize-frames)
                       ,@(and current-layout-p `(:current-layout ',current-layout))
                       ,@(and pretty-name-p    `(:pretty-name ,pretty-name))
                       ,@(and icon-supplied-p  `(:icon ,icon))
                       ,@(and command-table-p  `(:command-table
                                                 (find-command-table
                                                  ',(first command-table))))
                       ,@(and menu-bar-p       `(:menu-bar ',menu-bar))
                       ,@(and pdoc-bar-p       `(:pointer-documentation
                                                 ,pointer-documentation)))))))
               (reinitialize-redefined-frames ',name))
             `((defmethod update-instance-for-redefined-class :after
                   ((instance ,name) as ds pl &rest initargs)
                 (declare (ignore instance as ds pl initargs)))))

       ,@(when command-table
           `((define-command-table ,@command-table)))

       ,@(when command-definer
           `((defmacro ,command-definer (name-and-options arguments &rest body)
               (destructuring-bind (name &rest options)
                   (alexandria:ensure-list name-and-options)
                 `(define-command (,name :command-table ,',(first command-table)
                                         ,@options)
                      ,arguments ,@body))))))))
