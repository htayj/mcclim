;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998-2000 Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2001-2002 Tim Moore <moore@bricoworks.com>
;;;  (c) copyright 2020 Daniel Kochmański <daniel@turtleware.eu>
;;;  (c) copyright 2021 Jan Moringen <jmoringe@techfak.uni-bielefe.de>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Standard presentations types.
;;;

(in-package #:clim-internals)

;;; The presentation type for T is the built-in type T. The correspondence is
;;; established by hand in presentations.lisp.
#+ (or) (define-presentation-type t ())
(define-presentation-type nil ())

;;; AUTO-ACTIVATE is described in the Franz user guide; it controls whether an
;;; accepting an expression returns immediately after typing the closing
;;; delimiter -- a la Genera et Mac Lisp -- or if an activation gesture is
;;; required.
;;; PRESERVE-WHITESPACE controls whether the accept method uses READ or
;;; READ-PRESERVING-WHITESPACE. This is used in our redefinitions of read and
;;; READ-PRESERVING-WHITESPACE that accept forms.

;;; All the EXPRESSION and FORM reading stuff is in the file
;;; builtin-commands.lisp

(define-presentation-type expression ()
  :options ((preserve-whitespace t))
  :inherit-from t)

(define-presentation-type form ()
  :options ((preserve-whitespace t))
  :inherit-from `((expression) :preserve-whitespace ,preserve-whitespace))

;;; Standard presentation type `null'

(define-presentation-type null ()
  :inherit-from t)

(define-presentation-method presentation-typep (object (type null))
  (eq object nil))

(define-presentation-method describe-presentation-type
    ((type null) stream plural-count)
  (declare (ignore plural-count))
  (write-string "None" stream))

(define-presentation-method present (object (type null)
                                     stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore object acceptably for-context-type))
  (write-string "None" stream))

(define-presentation-method accept ((type null) stream (view textual-view)
                                    &key &allow-other-keys)
  (accept-using-completion
   type stream (lambda (input-string mode)
                 (complete-from-possibilities
                  input-string '(("None" nil)) *partial-completion-gestures*
                  :action mode))))

;;; Standard presentation type `boolean'

(define-presentation-type boolean ()
  :inherit-from t)

(define-presentation-method presentation-typep (object (type boolean))
  (or (eq object t) (eq object nil)))

(define-presentation-method present (object (type boolean) stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore acceptably for-context-type))
  (write-string (if object "Yes" "No") stream))

(define-presentation-method accept ((type boolean) stream (view textual-view)
                                    &key &allow-other-keys)
  (accept-using-completion
   type stream (lambda (input-string mode)
                 (complete-from-possibilities
                  input-string '(("yes" t) ("no" nil)) nil :action mode))))

;;; Standard presentation type `symbol'

(define-presentation-type symbol ()
  :inherit-from 't)

(define-presentation-method presentation-typep (object (type symbol))
  (symbolp object))

(define-presentation-method present (object (type symbol) stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore for-context-type))
  (if acceptably
      (prin1 object stream)
      (princ object stream)))

(define-presentation-method accept
    ((type symbol) stream (view textual-view) &rest args &key &allow-other-keys)
  (apply #'accept-using-read stream type args))

;;; Standard presentation type `keyword'

(define-presentation-type keyword () :inherit-from 'symbol)

(define-presentation-method presentation-typep (object (type keyword))
  (keywordp object))

(define-presentation-method present (object (type keyword) stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore for-context-type))
  (let ((name (make-symbol (symbol-name object)))
        (*print-gensym* nil)
        (*print-readably* nil))
    (if acceptably
        (prin1 name stream)
        (princ name stream))))

(define-presentation-method accept
    ((type keyword) stream (view textual-view) &rest args &key &allow-other-keys)
  (let ((*package* (find-package '#:keyword)))
    (apply #'accept-using-read stream type args)))

;;; The BLANK-AREA accepts POINTER-EVENTs as presented object and can
;;; optionally encode the sheet containing the blank area and a region
;;; within the sheet region as presentation type parameters.
;;;
;;; The presented POINTER-EVENT instance corresponds to the sheet for
;;; which the blank area presentation is constructed and the pointer
;;; position on that sheet. The event instance is only accepted by a
;;; BLANK-AREA presentation type that has unspecified SHEET and REGION
;;; parameters or the same sheet as the event and a region containing
;;; the position respectively.
;;;
;;; Correspondingly, sub-typing between BLANK-AREA presentation types
;;; with parameters is based on matching sheets and region
;;; containment. Specifically the region of the subtype has to be
;;; contained in the region of the supertype.

(define-presentation-type blank-area (&key sheet region))

(define-presentation-method presentation-typep (object (type blank-area))
  (if (null object)
      (and (eq sheet '*)
           (eq region '*))
      (and (typep object 'pointer-event)
           (or (eq sheet '*) (eq (event-sheet object) sheet))
           (or (eq region '*) (region-contains-position-p
                               region
                               (pointer-event-x object)
                               (pointer-event-y object))))))

(define-presentation-method presentation-subtypep ((type blank-area)
                                                   putative-supertype)
  (destructuring-bind (&key ((:sheet sub-sheet) '*)
                            ((:region sub-region) '*))
      (decode-parameters type)
    (destructuring-bind (&key ((:sheet super-sheet) '*)
                              ((:region super-region) '*))
        (decode-parameters putative-supertype)
      (values (and (or (eq super-sheet '*) (eq sub-sheet super-sheet))
                   (or (eq super-region '*) (region-contains-region-p
                                             super-region sub-region)))
              t))))

(define-presentation-method highlight-presentation ((type blank-area)
                                                    record
                                                    stream
                                                    state)
  (declare (ignore record stream state))
  nil)


;;; *NULL-PRESENTATION* is provided as something what the user may
;;; want to return (or pass somewhere else), clicking on the area
;;; without a presentation in a context involving blank-area will
;;; create a distinct presentation instance with more information, in
;;; particular the event sheet and pointer position of the click.
;;;
;;; The object may not be fully initialized as a presentation. Do
;;; other slots have to be bound in order for it to be useful?  Guess
;;; we'll see.

(defvar *null-presentation*
  (make-instance 'standard-presentation :object nil
                                        :type 'blank-area
                                        :view +textual-view+))

(defun make-blank-area-presentation (sheet x y event)
  (if (null sheet)
      *null-presentation*
      (let ((event (or event
                       (make-instance 'pointer-event :modifier-state +no-key+ :sheet sheet :x x :y y))))
        (multiple-value-bind (x1 y1 x2 y2) (bounding-rectangle* sheet)
          (make-instance 'standard-presentation
                         :object event
                         :type `((blank-area :sheet ,sheet :region ,(make-point x y))
                                 :description "Blank Area")
                         :view +textual-view+
                         :x1 x1 :y1 y1 :x2 x2 :y2 y2)))))

;;; Standard presentation type `number'

(define-presentation-type number ()
  :inherit-from 't)

(define-presentation-method presentation-typep (object (type number))
  (numberp object))

;;; Standard presentation type `complex'

(define-presentation-type complex (&optional (part-type 'real))
  :description "complex number"
  :inherit-from 'number)

(define-presentation-method presentation-typep (object (type complex))
  (and (complexp object)
       (typep (realpart object) part-type)
       (typep (imagpart object) part-type)))

(define-presentation-method describe-presentation-type :after
    ((type complex) stream plural-count)
  (declare (ignore plural-count))
  (when parameters
    (write-string " whose components are " stream)
    (describe-presentation-type part-type stream t)))

(define-presentation-method presentation-subtypep ((type complex)
                                                   maybe-supertype)
  (with-presentation-type-parameters (complex type)
    (let ((sub-part-type part-type))
      (with-presentation-type-parameters (complex maybe-supertype)
        (let ((super-part-type part-type))
          (presentation-subtypep sub-part-type super-part-type))))))

(define-presentation-method present (object (type complex) stream (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore acceptably for-context-type))
  (let ((realpart (realpart object)))
    (present realpart (presentation-type-of realpart)
             :stream stream :view view :sensitive nil))
  (write-char #\Space stream)
  (let ((imagpart (imagpart object)))
    (present imagpart (presentation-type-of imagpart)
             :stream stream :view view :sensitive nil)))

(define-presentation-method accept ((type complex) stream (view textual-view)
                                    &key (default-type type) default)
  (let ((part-default-type (if (consp default-type)
                               (second default-type)
                               part-type)))
    (flet ((accept-part (prompt default &optional skip-whitespace)
             (when skip-whitespace
               (loop :for timeout = nil :then 0
                     :for gesture = (stream-read-gesture
                                     stream :peek-p t :timeout timeout)
                     :while (eql gesture #\Space)
                     :do (stream-read-gesture stream)))
             (accept part-type :stream stream :view view :prompt prompt
                               :default-type part-default-type
                               :default default
                               :additional-delimiter-gestures '(#\Space))))
      (let* ((realpart (accept-part "real part"
                                    (when default (realpart default))))
             (imagpart (accept-part "imaginary part"
                                    (when default (imagpart default))
                                    t)))
        (if (and realpart imagpart)
            (values (complex realpart imagpart) type)
            (values default default-type))))))

;;; Standard presentation types `real', `rational', etc

;;; Define a method that will do the comparision for all real types.  It's
;;; already determined that that the numeric class of type is a subtype of
;;; supertype.

(defun number-subtypep (low high super-low super-high integerp)
  (macrolet ((compare-bound (sub sup inclusive-comparator exclusive-comparator fix)
               `(let ((sup-exclusive (not (atom ,sup)))
                      (sup-bound (alexandria:ensure-car ,sup))
                      (sub-exclusive (not (atom ,sub)))
                      (sub-bound (alexandria:ensure-car ,sub)))
                  (when integerp
                    (when sup-exclusive
                      (setf sup-exclusive nil)
                      (,fix sup-bound))
                    (when sub-exclusive
                      (setf sub-exclusive nil)
                      (,fix sub-bound)))
                  (if (or (not sup-exclusive) sub-exclusive)
                      (,inclusive-comparator sub-bound sup-bound)
                      (,exclusive-comparator sub-bound sup-bound)))))
    (unless (eq super-low '*)
      (if (eq low '*)
          (return-from number-subtypep nil)
          (unless (compare-bound low super-low >= > incf)
            (return-from number-subtypep nil))))
    (unless (eq super-high '*)
      (if (eq high '*)
          (return-from number-subtypep nil)
          (unless (compare-bound high super-high <= < decf)
            (return-from number-subtypep nil)))))
  t)

(macrolet
    ((define (type predicate supertype description)
       `(progn
          (define-presentation-type ,type (&optional low high)
            :description ,description
            :options ((base 10) radix)
            :inherit-from ,(if (eq supertype 'number)
                               `',supertype
                               ``((,',supertype ,low ,high) :base ,base :radix ,radix)))

          (define-presentation-method presentation-typep (object (type ,type))
            (and ,(if (eq type 'ratio)
                      `(and (not (integerp object))
                            (rationalp object))
                      `(,predicate object))
                 (cond ((eq low '*) t)
                       ((consp low) (< (first low) object))
                       (t (<= low object)))
                 (cond ((eq high '*) t)
                       ((consp high) (< object (first high)))
                       (t (<= object high)))))

          (define-presentation-method presentation-subtypep
              ((type ,type) maybe-supertype)
            (with-presentation-type-parameters (,type maybe-supertype)
              (let ((super-low low)
                    (super-high high))
                (with-presentation-type-parameters (,type type)
                  (values (number-subtypep low high super-low super-high
                                           ,(eq type 'integer))
                          t))))))))
  (define real     realp     number   "real number")
  (define rational rationalp real     "rational number")
  (define integer  integerp  rational "integer")
  (define ratio    nil       rational "ratio")
  (define float    floatp    real     "floating-point number"))

(defun describe-number-range (low high base stream)
  (let ((low-number (alexandria:ensure-car low))
        (high-number (alexandria:ensure-car high))
        (*print-base* base))
    (cond ((and (eq low '*) (eq high '*)))
          ((eq low '*)
           (format stream " less than ~:[~;or equal to ~]~S" (atom high) high-number))
          ((eq high '*)
           (format stream " greater than ~:[~;or equal to ~]~S" (atom low) low-number))
          ((eq (atom low) (atom high))
           (format stream " between ~S and ~S~:[ (exclusive)~;~]"
                   low-number high-number (atom low)))
          (t
           (format stream " ~:[>~;>=~] ~S and ~:[<~;<=~] ~S"
                   (atom low) low-number (atom high) high-number)))))

(define-presentation-method describe-presentation-type :after
    ((type real) stream plural-count)
  (declare (ignore plural-count))
  (describe-number-range low high base stream)
  (unless (= base 10)
    (format stream " in base ~D" base)))

(define-presentation-method present (object (type real) stream (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore for-context-type))
  (let ((*print-base* base)
        (*print-radix* radix))
    (write-token (princ-to-string object) stream :acceptably acceptably)))

(defun accept-number (type stream &optional (convert #'identity))
  (let ((token (read-token stream))
        (*read-base* (getf (decode-options type) :base 10))
        (*read-eval* nil))
    (when (emptyp token)
      (empty-input-for-type type))
    (multiple-value-bind (object end)
        (handler-case (multiple-value-bind (object end) (read-from-string token)
                        (values (funcall convert object) end))
          (error (condition)
            (simple-parse-error "~a" (princ-to-string condition))))
      (cond ((find-if-not (lambda (character)
                            (member character '(#\Space #\Tab #\Newline #\Return)))
                          token :start end)
             (simple-parse-error "Extra text ~S after ~S." (subseq token end) object))
            ((presentation-typep object type)
             (values object type))
            (t
             (input-not-of-required-type object type))))))

(define-presentation-method accept
    ((type number) stream (view textual-view) &key &allow-other-keys)
  (accept-number type stream))

(define-presentation-method accept
    ((type float) stream (view textual-view) &key &allow-other-keys)
  (accept-number type stream
                 (lambda (object)
                   (if (rationalp object)
                       (coerce object *read-default-float-format*)
                       object))))

;;; Standard presentation type `character'

(define-presentation-type character ()
  :inherit-from 't)

(define-presentation-method presentation-typep (object (type character))
  (characterp object))

(define-presentation-method present (object (type character) stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore acceptably for-context-type))
  (princ object stream))

(define-presentation-method accept
    ((type character) stream (view textual-view) &key &allow-other-keys)
  (let ((gesture (read-gesture :stream stream)))
    (cond ((and (characterp gesture)
                (not (activation-gesture-p gesture))
                (not (delimiter-gesture-p gesture)))
           (values gesture type))
          (t
           (when gesture
             (unread-gesture gesture :stream stream))
           (empty-input-for-type type)))))

;;; Standard presentation type `string'

(define-presentation-type string (&optional length)
  :inherit-from 't)

(define-presentation-method presentation-typep (object (type string))
  (and (stringp object)
       (or (eq length '*) (eql (length object) length))))

(define-presentation-method describe-presentation-type
    ((type string) stream plural-count)
  (default-describe-presentation-type "string" stream plural-count)
  (unless (eq length '*)
    (format stream " of length ~D" length)))

(define-presentation-method presentation-subtypep ((type string)
                                                   maybe-supertype)
  (with-presentation-type-parameters (string maybe-supertype)
    (let ((super-length length))
      (with-presentation-type-parameters (string type)
        (values (or (eq super-length '*)
                    (eql length super-length))
                t)))))

(define-presentation-method present (object (type string) stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore for-context-type))
  (if acceptably
      (prin1 object stream)
      (princ object stream)))

(define-presentation-method accept ((type string) stream (view textual-view)
                                    &key (default nil defaultp)
                                         (default-type type))
  (let* ((result (read-token stream))
         (result-length (length result)))
    (cond ((numberp length)
           (if (= length result-length)
               (values result type)
               (if (and (zerop result-length) defaultp)
                   (values default default-type)
                   (input-not-of-required-type result type))))
          ((and (zerop result-length) defaultp)
           (values default default-type))
          (t (values result type)))))

;;; Standard presentation type `pathname'

(define-presentation-type pathname ()
  :options ((default-version :newest) default-type (merge-default t))
  :inherit-from 't)

(define-presentation-method presentation-typep (object (type pathname))
  (pathnamep object))

(define-presentation-method present ((object pathname) (type pathname)
                                     stream (view textual-view) &key)
  (princ object stream))

(define-presentation-method present ((object string) (type pathname)
                                     stream (view textual-view)
                                     &rest args &key)
  (apply-presentation-generic-function
   present (pathname object) type stream view args))

(defun filename-completer-get-directory (string)
  (let* ((raw-pathname (pathname string))
         (original-pathname raw-pathname)
         ;; Complete logical pathnames as well as regular pathnames
         ;; strategy is to keep track of both original string provided and translated string
         ;; but to return pathname built from original components except for the name.
         (logical-pathname-p (typep original-pathname 'logical-pathname))
         (actual-pathname (if logical-pathname-p
                              (translate-logical-pathname original-pathname)
                              original-pathname))
         ;; merge in *default-pathname-defaults*
         (merged-pathname (merge-pathnames actual-pathname))
         (search-pathname  (make-pathname :host (pathname-host merged-pathname)
                                          :device (pathname-device merged-pathname)
                                          :directory (pathname-directory merged-pathname)
                                          :version :unspecific
                                          :type :wild
                                          :name :wild)))
    (values search-pathname original-pathname)))

(defun filename-completer-get-candidates (search-pathname original-pathname)
  (let ((orginal-is-logical-pathname (typep original-pathname 'logical-pathname))
        (completions (directory search-pathname #+sbcl :resolve-symlinks #+sbcl nil)))
    ;; Now prune out all completions that don't start with the string
    (flet ((legitimate-logical-pathname (name)
             (let ((word (string name)))
               (loop for i below (length word)
                     for ch = (schar word i)
                     always (and (standard-char-p ch)
                                 (or (alphanumericp ch) (char= ch #\-)))))))
      (let ((new-completions nil))
        (loop for pathname in completions
              for pathname-name = (pathname-name pathname)
              for pathname-type = (pathname-type pathname)
              for pathname-directory = (pathname-directory pathname)
              for pathname-host = (pathname-host original-pathname)
              for pathname-device = (pathname-device original-pathname)
              do (cond
                   ;; meaning this is actually a directory
                   ((and (null pathname-name)
                         (null pathname-type))
                    (when (and (loop for word in  (butlast pathname-directory)
                                     always (legitimate-logical-pathname word))
                               (legitimate-logical-pathname (first (last pathname-directory))))
                      (pushnew (if orginal-is-logical-pathname
                                   (make-pathname :host pathname-host
                                                  :device pathname-device
                                                  :directory (first (last pathname-directory))
                                                  :name nil
                                                  :type nil)
                                   (make-pathname :host pathname-host
                                                  :device pathname-device
                                                  :directory (butlast pathname-directory)
                                                  :name (first (last pathname-directory))
                                                  :type nil))
                               new-completions)))
                   (t
                    (when (or (not orginal-is-logical-pathname)
                              (and (legitimate-logical-pathname pathname-name)
                                   (legitimate-logical-pathname pathname-type)))
                      (pushnew (make-pathname :host pathname-host
                                              :device pathname-device
                                              :directory (pathname-directory original-pathname)
                                              :name pathname-name
                                              :type pathname-type)
                               new-completions)))))
        (nreverse new-completions)))))

(defun filename-completer (string action)
  (multiple-value-bind (search-pathname original-pathname)
      (filename-completer-get-directory string)
    (let ((candidates (filename-completer-get-candidates search-pathname original-pathname)))
      (complete-from-possibilities (namestring original-pathname) candidates '(#\Space)
                                   :action action
                                   :name-key #'namestring
                                   :value-key #'identity))))

(define-presentation-method presentation-default-preprocessor
    (default (type pathname) &key ((:default-type type-of-default) type))
  (let ((default (if default (pathname default) *default-pathname-defaults*))
        (type (translate-specifier-for-type (presentation-type-name type) 'pathname type)))
    (values (with-presentation-type-options (pathname type)
              (if merge-default
                  (make-pathname :type (or default-type (pathname-type default))
                                 :version default-version
                                 :defaults default)
                  default))
            type-of-default)))

(define-presentation-method accept ((type pathname) stream (view textual-view)
                                    &key (default *default-pathname-defaults*)
                                         ((:default-type accept-default-type) type))
  (orf default *default-pathname-defaults*)
  (multiple-value-bind (pathname success string)
      (complete-input stream #'filename-completer :allow-any-input t)
    (when (and (not success) (zerop (length string)))
      (return-from accept
        (values default accept-default-type)))
    (unless pathname
      (setf pathname (parse-namestring string)))
    (values (if merge-default
                (progn
                  (unless (or (pathname-type pathname)
                              (null default-type))
                    (setf pathname (make-pathname :defaults pathname
                                                  :type default-type)))
                  (merge-pathnames pathname default default-version))
                pathname)
            type)))

;;; Standard presentation type `completion'

(defgeneric default-completion-name-key (item))

(defmethod default-completion-name-key ((item string))
  item)

(defmethod default-completion-name-key ((item null))
  "NIL")

(defmethod default-completion-name-key ((item cons))
  (string (car item)))

(defmethod default-completion-name-key ((item symbol))
  (string-capitalize (symbol-name item)))

(defmethod default-completion-name-key (item)
  (princ-to-string item))

(eval-when (:compile-toplevel :load-toplevel :execute)
  ;; This function is copied from CLIM Franz code
  (defun highlight-completion-choice (continuation object stream)
    (with-text-face (stream :bold)
      (funcall continuation object stream)))

  (defconstant +completion-options+
    '((name-key 'default-completion-name-key)
      documentation-key
      (partial-completers '(#\Space))
      (printer #'write-token)
      (highlighter #'highlight-completion-choice))))

(define-presentation-type completion (sequence
                                      &key (test 'eql) (value-key 'identity))
  :options #.+completion-options+
  :inherit-from t)

(define-presentation-method presentation-typep (object (type completion))
  (some (lambda (element)
          (funcall test object (funcall value-key element)))
        sequence))

(define-presentation-method describe-presentation-type
    ((type completion) stream plural-count)
  (flet ((name (element)
           (funcall name-key element)))
    (if (= (length sequence) 1)
        (default-describe-presentation-type
         (name (elt sequence 0)) stream (if (eql plural-count 1) nil plural-count))
        (progn
          (case plural-count
            ((nil 1)   (write-string "one of " stream))
            ((t)       (write-string "one or more of " stream))
            (otherwise (format stream "~R of " plural-count)))
          (write-enumeration sequence "or" stream
                             (lambda (element)
                               (write-string (name element) stream)))))))

;;; Useful for subtype comparisons for several of the "member" style types

(defun sequence-subset-p (seq1 test1 value-key1 seq2 test2 value-key2)
  (let ((test-fun (if (eq test1 test2)
                      test1
                      ;; The object has to pass both type's equality test
                      (lambda (obj1 obj2)
                        (and (funcall test1 obj1 obj2)
                             (funcall test2 obj1 obj2))))))
    (map nil (lambda (type-obj)
               (unless (find (funcall value-key1 type-obj) seq2
                             :test test-fun :key value-key2)
                 (return-from sequence-subset-p nil)))
         seq1)
    t))

(define-presentation-method presentation-subtypep ((type completion)
                                                   maybe-supertype)
  (when (and (eql (presentation-type-name maybe-supertype) 'completion)
             (null (decode-parameters maybe-supertype)))
    (return-from presentation-subtypep (values t t)))
  (with-presentation-type-parameters (completion maybe-supertype)
    (let ((super-sequence sequence)
          (super-test test)
          (super-value-key value-key))
      (with-presentation-type-parameters (completion type)
        (values (sequence-subset-p sequence test value-key
                                   super-sequence super-test super-value-key)
                t)))))

(defun choice-name (object sequence test value-key name-key type)
  (if-let ((position (position object sequence :test test :key value-key)))
    (funcall name-key (elt sequence position))
    ;; Should define a condition type here.
    (error "~S is not of presentation type ~S" object type)))

(define-presentation-method present (object (type completion) stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore for-context-type))
  (funcall printer (choice-name object sequence test value-key name-key type)
           stream :acceptably acceptably))

(define-presentation-method accept ((type completion)
                                    stream
                                    (view textual-view)
                                    &key &allow-other-keys)
  (let ((type (apply #'make-presentation-type-specifier
                     `(completion ,@parameters)
                     options)))
    (accept-using-completion
     type stream (lambda (input-string mode)
                   (complete-from-possibilities
                    input-string sequence partial-completers
                    :action mode :name-key name-key :value-key value-key))
     :partial-completers partial-completers)))

(define-presentation-type-abbreviation member (&rest elements)
  (make-presentation-type-specifier `(completion ,elements)
                                    :name-key name-key
                                    :documentation-key documentation-key
                                    :partial-completers partial-completers
                                    :printer printer
                                    :highlighter highlighter)
  :options #.+completion-options+)

(define-presentation-type-abbreviation member-sequence (sequence
                                                        &key (test 'eql testp))
  (make-presentation-type-specifier
   `(completion ,sequence ,@(and testp `(:test ,test)))
   :name-key name-key
   :documentation-key documentation-key
   :partial-completers partial-completers
   :printer printer
   :highlighter highlighter)
  :options #.+completion-options+)

(defun member-alist-value-key (element)
  (cond ((atom element)
         element)
        ((atom (cdr element))
         (cdr element))
        ((null (cddr element))
         (cadr element))
        (t (getf (cdr element) :value))))

(defun member-alist-doc-key (element)
  (when (and (consp element) (consp (cdr element)) (consp (cddr element)))
    (getf (cdr element) :documentation)))

(define-presentation-type-abbreviation member-alist (alist
                                                     &key (test 'eql testp))
  (make-presentation-type-specifier
   `(completion ,alist ,@(and testp `(:test ,test))
                :value-key member-alist-value-key)
   :name-key name-key
   :documentation-key documentation-key
   :partial-completers partial-completers
   :printer printer
   :highlighter highlighter)
  :options ((name-key 'default-completion-name-key)
            (documentation-key 'member-alist-doc-key)
            (partial-completers '(#\Space))
            (printer #'write-token)
            (highlighter #'highlight-completion-choice)))

;;; Separators of the elements of `subset-completion', `sequence' and
;;; `sequence-enumerated'

(defun write-separator (separator echo-space stream)
  (write-char separator stream)
  (when (and echo-space (not (eql separator #\Space)))
    (write-char #\Space stream)))

(defun accept-separator (separator echo-space stream)
  "Return true after reading SEPARATOR, and false at any other gesture."
  (when (eql (stream-read-gesture stream :peek-p t) separator)
    (stream-read-gesture stream)
    (when echo-space
      (cond ((input-editing-stream-p stream)
             ;; Make the space a noise string
             (input-editor-format stream " "))
            ((and (not (eql separator #\Space))
                  (eql (stream-read-gesture stream :peek-p t) #\Space))
             (stream-read-gesture stream))))
    t))

;;; Standard presentation type `subset-completion'

(define-presentation-type subset-completion (sequence
                                             &key (test 'eql)
                                                  (value-key 'identity))
  :options ((name-key 'default-completion-name-key)
            documentation-key
            (partial-completers '(#\Space))
            (separator #\,)
            (echo-space t)
            (printer #'write-token)
            (highlighter #'highlight-completion-choice))
  :inherit-from t)

(define-presentation-method presentation-typep (object
                                                (type subset-completion))
  (and (typep object 'sequence)
       (every (lambda (element)
                (find element sequence :test test :key value-key))
              object)))

(define-presentation-method describe-presentation-type
    ((type subset-completion) stream plural-count)
  (default-describe-presentation-type "subset" stream plural-count)
  (write-string " of " stream)
  (write-enumeration sequence "and" stream
                     (lambda (element)
                       (write-string (funcall name-key element) stream))))

(define-presentation-method presentation-subtypep ((type subset-completion)
                                                   maybe-supertype)
  (when (and (eql (presentation-type-name maybe-supertype) 'subset-completion)
             (null (decode-parameters maybe-supertype)))
    (return-from presentation-subtypep (values t t)))
  (with-presentation-type-parameters (subset-completion maybe-supertype)
    (let ((super-sequence sequence)
          (super-test test)
          (super-value-key value-key))
      (with-presentation-type-parameters (subset-completion type)
        (values (sequence-subset-p sequence test value-key
                                   super-sequence super-test super-value-key)
                t)))))

(define-presentation-method present ((object sequence) (type subset-completion)
                                     stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore for-context-type))
  (let ((length (length object))
        (index  0))
    (do-sequence (element object)
      (let ((name (choice-name element sequence test value-key name-key type)))
        (with-output-as-presentation
            (stream element (presentation-type-of element) :view view)
          (funcall printer name stream :acceptably acceptably)))
      (when (< (incf index) length)
        (write-separator separator echo-space stream)))))

(define-presentation-method accept ((type subset-completion) stream (view textual-view)
                                    &key (default nil defaultp)
                                    &allow-other-keys)
  (declare (ignore default))
  (when defaultp
    (check-for-empty-input type stream))
  (let ((element-type `((completion ,sequence :test ,test :value-key ,value-key)
                        :name-key ,name-key
                        :partial-completers ,partial-completers)))
    (loop
      with separators = (list separator)
      for element = (accept element-type ; i.e., the type parameter
                            :stream stream
                            :view view
                            :prompt nil
                            :additional-delimiter-gestures separators)
      collect element
      while (accept-separator separator echo-space stream))))


;;; XXX is it a typo in the spec that subset, subset-sequence and subset-alist
;;; have the same options as completion, and not subset-completion?

(define-presentation-type-abbreviation subset (&rest elements)
  (make-presentation-type-specifier `(subset-completion ,elements)
                                    :name-key name-key
                                    :documentation-key documentation-key
                                    :partial-completers partial-completers
                                    :printer printer
                                    :highlighter highlighter)
  :options #.+completion-options+)

(define-presentation-type-abbreviation subset-sequence (sequence
                                                        &key (test 'eql testp))
  (make-presentation-type-specifier
   `(subset-completion ,sequence ,@(and testp `(:test ,test)))
   :name-key name-key
   :documentation-key documentation-key
   :partial-completers partial-completers
   :printer printer
   :highlighter highlighter)
  :options #.+completion-options+)

(define-presentation-type-abbreviation subset-alist (alist
                                                     &key (test 'eql testp))
  (make-presentation-type-specifier
   `(subset-completion ,alist ,@(and testp `(:test ,test))
                       :value-key member-alist-value-key)
   :name-key name-key
   :documentation-key documentation-key
   :partial-completers partial-completers
   :printer printer
   :highlighter highlighter)
  :options ((name-key 'default-completion-name-key)
            (documentation-key 'member-alist-doc-key)
            (partial-completers '(#\Space))
            (printer #'write-token)
            (highlighter #'highlight-completion-choice)))

;;; Standard presentation type `sequence'

(define-presentation-type sequence (element-type)
  :options ((separator #\,) (echo-space t))
  :inherit-from 't
  :parameters-are-types t)

(define-presentation-method presentation-type-specifier-p ((type sequence))
  (and (listp type)
       (consp (rest type))
       (presentation-type-specifier-p (second type))))

(define-presentation-method describe-presentation-type :after
    ((type sequence) stream plural-count)
  (declare (ignore plural-count))
  (write-string " of " stream)
  (describe-presentation-type element-type stream t))

(define-presentation-method presentation-typep (object (type sequence))
  (and (typep object 'sequence)
       (let ((element-type (expand-presentation-type-abbreviation element-type)))
         (every (lambda (element)
                  (presentation-typep element element-type))
                object))))

(define-presentation-method presentation-subtypep ((type sequence)
                                                   maybe-supertype)
  (with-presentation-type-parameters (sequence type)
    (let ((sub-element-type (expand-presentation-type-abbreviation element-type)))
      (with-presentation-type-parameters (sequence maybe-supertype)
        (let ((super-element-type (expand-presentation-type-abbreviation element-type)))
          (presentation-subtypep sub-element-type super-element-type))))))

(define-presentation-method present ((object sequence) (type sequence)
                                     stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore for-context-type))
  (let ((length (length object))
        (index  0))
    (do-sequence (element object)
      (present element element-type :stream stream :view view
                                    :acceptably acceptably)
      (when (< (incf index) length)
        (write-separator separator echo-space stream)))))

;;; The default may also be a single element.
(define-presentation-method presentation-default-preprocessor
    (default (type sequence) &key (default-type type))
  (cond ((or (presentation-typep default type)
             (not (presentation-typep
                   default (expand-presentation-type-abbreviation element-type))))
         (values default default-type))
        ((equal default-type type)
         (values (list default) type))
        (t
         (values (list default) `(sequence ,default-type)))))

(define-presentation-method accept ((type sequence) stream (view textual-view)
                                    &key (default nil defaultp)
                                    &allow-other-keys)
  (declare (ignore default))
  (when defaultp
    (check-for-empty-input type stream))
  (loop with separators = (list separator)
        for element = (accept element-type
                              :stream stream
                              :view view
                              :prompt nil
                              :additional-delimiter-gestures separators)
        collect element
        while (accept-separator separator echo-space stream)))

;;; Standard presentation type `sequence-enumerated'

(define-presentation-type sequence-enumerated (&rest types)
  :options ((separator #\,) (echo-space t))
  :inherit-from 't
  :parameters-are-types t)

(define-presentation-method presentation-typep (object
                                                (type sequence-enumerated))
  (and (typep object 'sequence)
       (= (length object) (length types))
       (every (lambda (obj type)
                (let ((real-type (expand-presentation-type-abbreviation type)))
                  (presentation-typep obj real-type)))
              object types)))

(define-presentation-method describe-presentation-type
    ((type sequence-enumerated) stream plural-count)
  (declare (ignore plural-count))
  (if (and types (every (alexandria:curry #'equal (first types)) (rest types)))
      (describe-presentation-type (first types) stream (length types))
      (write-enumeration types "and" stream
                         (lambda (type)
                           (describe-presentation-type type stream 1)))))

(define-presentation-method presentation-subtypep ((type sequence-enumerated)
                                                   maybe-supertype)
  (with-presentation-type-parameters (sequence-enumerated maybe-supertype)
    (let ((supertypes types))
      (with-presentation-type-parameters (sequence-enumerated type)
        (unless (eql (length supertypes) (length types))
          (return-from presentation-subtypep (values nil t)))
        (map nil (lambda (element-type element-supertype)
                   (let ((real-type (expand-presentation-type-abbreviation
                                     element-type))
                         (real-supertype (expand-presentation-type-abbreviation
                                          element-supertype)))
                     (multiple-value-bind (subtypep determined)
                         (presentation-subtypep real-type real-supertype)
                       (cond ((not determined)
                              (return-from presentation-subtypep
                                (values nil nil)))
                             ((not subtypep)
                              (return-from presentation-subtypep
                                (values nil t)))))))
             types supertypes)
        (values t t)))))

(define-presentation-method present ((object sequence) (type sequence-enumerated)
                                     stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore for-context-type))
  (let ((remaining-types types)
        (length          (length object))
        (index           0))
    (do-sequence (element object)
      (let ((type (pop remaining-types)))
        (present element type :stream stream :view view
                              :acceptably acceptably :sensitive nil))
      (when (< (incf index) length)
        (write-separator separator echo-space stream)))))

(define-presentation-method accept ((type sequence-enumerated)
                                    stream
                                    (view textual-view)
                                    &key (default nil defaultp)
                                    &allow-other-keys)
  (declare (ignore default))
  (when defaultp
    (check-for-empty-input type stream))
  (loop with separators = (list separator)
        for (first-type . rest-types) on types
        for (element nil)
           = (multiple-value-list
              (accept first-type :stream stream :view view
                                 :prompt t :display-default nil
                                 :additional-delimiter-gestures separators))
        collect element into sequence-val
        while (accept-separator separator echo-space stream)
        finally (if rest-types
                    (simple-parse-error "Input ~S too short for ~S."
                                        sequence-val types)
                    (return sequence-val))))

;;; Standard presentation type `or'

(define-presentation-type or (&rest types)
  :inherit-from t
  :parameters-are-types t)

(define-presentation-method presentation-typep (object (type or))
  (loop for type in types
        for real-type = (expand-presentation-type-abbreviation type)
        do (when (presentation-typep object real-type)
             (return-from presentation-typep t)))
  nil)

(define-presentation-method describe-presentation-type
    ((type or) stream plural-count)
  (write-enumeration types "or" stream
                     (lambda (type)
                       (describe-presentation-type type stream plural-count))))

(define-presentation-method present (object (type or) stream (view textual-view)
                                     &key acceptably for-context-type)
  (loop for or-type in types
        for expanded-type = (expand-presentation-type-abbreviation or-type)
        do (when (presentation-typep object expanded-type)
             (present object expanded-type
                      :stream stream :view view
                      :acceptably acceptably
                      :for-context-type for-context-type)
             (loop-finish))))

(define-presentation-method accept ((type or)
                                    stream
                                    (view textual-view)
                                    &key &allow-other-keys)
  (loop with string = (read-token stream)
        for or-type in types
        do (handler-case
               (return (accept-from-string or-type string :view view))
             (parse-error ()))
        finally
           (if (emptyp string)
               (empty-input-for-type type)
               (simple-parse-error "Can't parse ~S as one of ~S." string types))))

;;; Standard presentation type `and'
;;;
;;; What does and inherit from?  Maybe we'll punt on that for the moment.
;;; Unless it inherits from its arguments...

(define-presentation-type and (&rest types)
  :parameters-are-types t)

(defun and-element-typep (object type)
  (with-presentation-type-decoded (name parameters) type
    (case name
      (satisfies (funcall (first parameters) object))
      (not (not (and-element-typep object (first parameters))))
      (otherwise
       (presentation-typep object (expand-presentation-type-abbreviation type))))))

(define-presentation-method presentation-typep (object (type and))
  (every (lambda (type) (and-element-typep object type)) types))

(define-presentation-method describe-presentation-type
    ((type and) stream plural-count)
  (labels ((describe-condition (type negatedp)
             (with-presentation-type-decoded (name parameters) type
               (case name
                 (not
                  (describe-condition (first parameters) (not negatedp)))
                 (satisfies
                  (format stream " that ~:[satisfies~;doesn't satisfy~] ~S"
                          negatedp (first parameters)))
                 (otherwise
                  (format stream " that is~:[~; not~] " negatedp)
                  (describe-presentation-type type stream 1))))))
    (describe-presentation-type (first types) stream plural-count)
    (loop for (type . more) on (rest types)
          do (describe-condition type nil)
             (when more
               (write-string " and" stream)))))

(define-presentation-method present (object (type and)
                                     stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (present object (expand-presentation-type-abbreviation (first types))
           :stream stream :view view
           :acceptably acceptably :for-context-type for-context-type))

(define-presentation-method accept
    ((type and) stream (view textual-view) &rest args &key &allow-other-keys)
  (let ((subtype (first types)))
    (multiple-value-bind (obj ptype)
        (apply-presentation-generic-function accept subtype stream view args)
      (unless (presentation-typep obj type)
        (simple-parse-error "Input object ~S is not of type ~S" obj type))
      (values obj (or ptype subtype)))))

(define-presentation-type-abbreviation token-or-type (tokens type)
  `(or (member-alist ,tokens) ,type))

(define-presentation-type-abbreviation null-or-type (type)
  `(or (member-alist (("None" nil))) ,type))

(define-presentation-type-abbreviation type-or-string (type)
  `(or ,type string))

(define-presentation-method present (object (type expression)
                                     stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore for-context-type))
  (let ((*print-readably* acceptably))
    (prin1 object stream)))

;;; An input editor waits for more text at the end of its buffer, and ACCEPT-1
;;; handles its END-OF-FILE. Text on any other stream is incomplete for good.
(define-presentation-method accept :around
    ((type expression) stream (view textual-view) &key &allow-other-keys)
  (check-for-empty-input type stream)
  (if (input-editing-stream-p stream)
      (call-next-method)
      (handler-case (call-next-method)
        (end-of-file ()
          (simple-parse-error "The input is not a complete Lisp expression.")))))
