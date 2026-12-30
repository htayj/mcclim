(cl:in-package #:clim-properties)

(define-planted-defect presentations.only-first-parent
    (:suite :mcclim.properties.presentations :function presentation-type-direct-supertypes)
  (lambda (type)
    (let ((parents (call-original type)))
      (when parents (list (elt parents 0))))))

(define-planted-defect presentations.integer-ignores-high-bound
    (:suite :mcclim.properties.presentations :function climi::number-subtypep)
  (lambda (low high super-low super-high integerp)
    (declare (ignore super-high))
    (call-original low high super-low '* integerp)))

(define-planted-defect presentations.numbers-read-in-octal
    (:suite :mcclim.properties.presentations :function climi::accept-using-read)
  (lambda (stream type &rest arguments)
    (let ((*read-base* 8))
      (apply #'call-original stream type arguments))))

(define-planted-defect presentations.sequence-printed-with-semicolons
    (:suite :mcclim.properties.presentations :function climi::present-method)
  (lambda (type-key parameters options object type &rest arguments)
    (apply #'call-original type-key parameters
           (if (typep type '(cons (eql sequence)))
               '(:separator #\;)
               options)
           object type arguments)))

(define-planted-defect presentations.member-tested-with-eq
    (:suite :mcclim.properties.presentations :function climi::presentation-typep-method)
  (lambda (type-key parameters object type)
    (call-original
     type-key
     (if (and (stringp object) (eq (presentation-type-name type) 'completion))
         `(,(first parameters) :test eq ,@(rest parameters))
         parameters)
     object type)))

(define-planted-defect presentations.tester-ignored
    (:suite :mcclim.properties.presentations :function climi::tester)
  (lambda (translator)
    (declare (ignore translator))
    nil))

(define-planted-defect presentations.nil-priority-is-last
    (:suite :mcclim.properties.presentations :function climi::priority)
  (lambda (translator)
    (if (eq (climi::name translator) 'literal-nil) -1 (call-original translator))))

(define-planted-defect presentations.low-order-priority-ignored
    (:suite :mcclim.properties.presentations :function climi::priority)
  (lambda (translator)
    (* 10 (floor (call-original translator) 10))))

(define-planted-defect presentations.translator-cache-kept
    (:suite :mcclim.properties.presentations :function climi::invalidate-translator-caches)
  (lambda ()
    0))

(define-planted-defect presentations.description-drops-the-high-bound
    (:suite :mcclim.properties.presentations :function climi::describe-number-range)
  (lambda (low high base stream)
    (declare (ignore high))
    (call-original low '* base stream)))

(define-planted-defect presentations.menu-documents-the-stack
    (:suite :mcclim.properties.presentations :function document-presentation-translator)
  (lambda (translator presentation type &rest arguments)
    (apply #'call-original translator presentation
           (if (eq (climi::name translator) 'menu-integer) *input-context* type)
           arguments)))

(define-planted-defect presentations.redefined-translator-goes-last
    (:suite :mcclim.properties.presentations :function climi::add-translator)
  (lambda (table translator)
    (climi::remove-translator table translator)
    (call-original table translator)))

(define-planted-defect presentations.identity-comes-first
    (:suite :mcclim.properties.presentations :function climi::priority)
  (lambda (translator)
    (if (eq (climi::name translator) 'climi::default-translator)
        100
        (call-original translator))))

(define-planted-defect presentations.expressions-are-quoted
    (:suite :mcclim.properties.presentations :function climi::form-translator-applicable-p)
  (lambda (object presentation context-type)
    (declare (ignore object presentation context-type))
    t))

(define-planted-defect presentations.tester-loses-context-type
    (:suite :mcclim.properties.presentations :function climi::tester)
  (lambda (translator)
    (let ((tester (call-original translator)))
      (if (eq (climi::name translator) 'mixed-case-arguments)
          (lambda (object &rest arguments)
            (apply tester object :context-type nil arguments))
          tester))))

(define-planted-defect presentations.outer-priority-is-ignored
    (:suite :mcclim.properties.presentations :function climi::find-preferred-translator)
  (lambda (presentation context-type frame window x y priority &rest criteria)
    (and (null priority)
         (apply #'call-original presentation context-type frame window x y priority
                criteria))))

(define-planted-defect presentations.priority-before-order
    (:suite :mcclim.properties.presentations :function climi::find-preferred-translator)
  (lambda (presentation context-type frame window x y priority &rest criteria)
    (let ((found (apply #'call-original presentation context-type frame window x y nil
                        criteria)))
      (if (null priority)
          found
          (loop for (translator) in (apply #'find-applicable-translators
                                           presentation (list (list context-type)) frame
                                           window x y
                                           (alexandria:remove-from-plist criteria :button))
                when (> (climi::priority translator) priority)
                  return translator)))))

(define-planted-defect presentations.documentation-names-the-inner-context
    (:suite :mcclim.properties.presentations
     :function climi::compute-pointer-documentation-state)
  (lambda (frame input-context stream x y)
    (call-original frame (list (first input-context)) stream x y)))

(define-planted-defect presentations.inner-context-before-size
    (:suite :mcclim.properties.presentations :function climi::find-presentation-match)
  (lambda (presentations input-context &rest arguments)
    (dolist (context input-context)
      (let ((found (apply #'call-original presentations (list context) arguments)))
        (when found
          (return (apply #'call-original
                         (remove (climi::presentation-box found) presentations
                                 :key #'climi::presentation-box :test-not #'climi::box-equal)
                         input-context arguments)))))))

(define-planted-defect presentations.alternative-leaves-a-rest
    (:suite :mcclim.properties.presentations :function climi::accept-all-of-string)
  (lambda (type string &rest arguments)
    (apply #'accept-from-string type string arguments)))

(define-planted-defect presentations.empty-text-is-an-empty-sequence
    (:suite :mcclim.properties.presentations :function accept-from-string)
  (lambda (type string &rest arguments)
    (if (and (equal string "") (typep type '(cons (eql sequence))))
        (values '() type 0)
        (apply #'call-original type string arguments))))

(define-planted-defect presentations.empty-text-is-an-empty-subset
    (:suite :mcclim.properties.presentations :function accept-from-string)
  (lambda (type string &rest arguments)
    (if (and (equal string "")
             (typep type '(cons (member subset subset-sequence subset-completion))))
        (values '() type 0)
        (apply #'call-original type string arguments))))

(define-planted-defect presentations.names-with-separators-are-quoted
    (:suite :mcclim.properties.presentations :function present-to-string)
  (lambda (object &rest arguments)
    (let ((string (apply #'call-original object arguments)))
      (if (consp object)
          (prin1-to-string string)
          string))))

(define-planted-defect presentations.bounds-of-integers-are-rounded
    (:suite :mcclim.properties.presentations :function climi::number-subtypep)
  (lambda (low high super-low super-high integerp)
    (call-original low high super-low super-high
                   (or integerp
                       (every (lambda (bound)
                                (or (eq bound '*) (integerp (alexandria:ensure-car bound))))
                              (list low high super-low super-high))))))

(define-planted-defect presentations.exclusive-bounds-are-inclusive
    (:suite :mcclim.properties.presentations :function climi::number-subtypep)
  (lambda (low high super-low super-high integerp)
    (call-original low high (alexandria:ensure-car super-low)
                   (alexandria:ensure-car super-high) integerp)))

(define-planted-defect presentations.type-argument-is-called-type
    (:suite :mcclim.properties.presentations :function climi::bind-parameters-and-options)
  (lambda (gf lambda-list body type-key-arg type-var type-spec type-name)
    (declare (ignore type-var))
    (call-original gf lambda-list body type-key-arg 'type type-spec type-name)))
