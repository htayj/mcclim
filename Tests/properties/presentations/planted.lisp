(cl:in-package #:clim-properties)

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
