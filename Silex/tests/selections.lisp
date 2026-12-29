(in-package "SILEX/TESTS")

(5am:in-suite :silex)

;;; Constructors
(5am:def-test construct ()
  "Construct a few tests, verify that constructors return correct data types."
  (with-test-port (port sheet)
    (ist (typep ^it 'selection-publish)
      (make-selection-publish sheet 13 '(:object :string)))
    (ist (typep ^it 'selection-publish)
      (make-selection-publish sheet 42 '(:object :string)))
    (ist (typep ^it 'selection-request)
      (make-selection-request sheet '(:object)))
    (ist (typep ^it 'selection-request)
      (make-selection-request sheet '(:string)))
    (ist (typep ^it 'selection-request)
      (make-selection-request sheet '(:object)))
    (ist (typep ^it 'selection-request)
      (make-selection-request sheet '(:string)))))

;;; Publication

(5am:def-test publish+reuse ()
  "Publish, replace publication, try reusing same actions (error)."
  (with-test-port (port sheet)
    (let ((p1 (make-selection-publish sheet "xy" '(:object :string)))
          (p2 (make-selection-publish sheet 1337 '(:object :string))))
      (5am:finishes
        (port-publish-selection port :local-selection p1))
      (5am:finishes
        (port-publish-selection port :local-selection p2))
      (5am:signals selection-publish-error
        (port-publish-selection port :local-selection p1))
      (5am:signals selection-publish-error
        (port-publish-selection port :local-selection p2)))))

;;; Requests

(5am:def-test request+reuse ()
  "Two requests, try reusing same actions (error)."
  (with-test-port (port sheet)
    (let ((r1 (make-selection-request sheet '(:string)))
          (r2 (make-selection-request sheet '(:object))))
      (5am:finishes
        (port-request-selection port :local-selection r1))
      (5am:finishes
        (port-request-selection port :local-selection r2))
      (5am:signals selection-request-error
        (port-request-selection port :local-selection r2))
      (5am:signals selection-request-error
        (port-request-selection port :local-selection r2)))))

;;; Releases

(5am:def-test publish+release ()
  (with-test-port (port sheet)
    (let ((p1 (make-selection-publish sheet "xy" '(:object :string)))
          (p2 (make-selection-publish sheet 1337 '(:object :string))))
      (port-publish-selection port :local-selection p1)
      (port-publish-selection port :local-selection p2)
      ;; Returns NULL, because P2 replaces P1.
      (ist (null ^it)
        (port-release-selection port :local-selection p1))
      (ist (true ^it)
        (port-release-selection port :local-selection p2))
      (ist (null ^it)
        (port-release-selection port :local-selection p2)))))

(5am:def-test request+cancel ()
  (with-test-port (port sheet)
    (let ((r1 (make-selection-request sheet '(:string)))
          (r2 (make-selection-request sheet '(:object))))
      (port-request-selection port :local-selection r1)
      (port-request-selection port :local-selection r2)
      ;; Request for local selection, when nothing is present, returns
      ;; immediately, so there is nothing to cancel.
      (ist (null ^it)
        (port-cancel-selection-request port :local-selection r1))
      (ist (null ^it)
        (port-cancel-selection-request port :local-selection r2)))))

;;; Formats

(defclass translating-sheet (test-sheet) ())

(defmethod port-internalize-selection
    ((port basic-port) (box symbol) (sheet translating-sheet)
     wire-object wire-format (lisp-format (eql 'real)))
  (if (eql wire-format 'string)
      (values (parse-integer wire-object) 'integer)
      (values nil nil)))

(5am:def-test request+formats ()
  (with-test-port (port sheet)
    (let ((translating (make-instance 'translating-sheet)))
      (sheet-adopt-child (graft sheet) translating)
      (publish-selection sheet :local-selection "42" 'string)
      (5am:is (null (request-selection sheet :local-selection 'real)))
      (5am:is (equal '("42" string)
                     (multiple-value-list
                      (request-selection sheet :local-selection '(real string)))))
      (5am:is (equal '(42 integer)
                     (multiple-value-list
                      (request-selection translating :local-selection 'real)))))))

;;; Requests that get nothing

(defvar *unanswered-request* nil)

(defmethod port-request-selection ((port basic-port) (box (eql :silent-selection)) request)
  (setf *unanswered-request* request)
  (climi::%request-selection port box request))

(defun failure-of-request (sheet box &rest arguments)
  (handler-case (progn (apply #'request-selection sheet box 'string :errorp t arguments)
                       :no-error)
    (selection-request-error (condition) (selection-error-failure condition))))

(5am:def-test request+unavailable ()
  (with-test-port (port sheet)
    (5am:is (null (request-selection sheet :local-selection 'string)))
    (5am:is (eql :unavailable (failure-of-request sheet :local-selection)))
    (publish-selection sheet :local-selection "text" 'string)
    (5am:is (eql :no-error (failure-of-request sheet :local-selection)))))

(5am:def-test request+timeout ()
  "The owner of the selection does not answer."
  (with-test-port (port sheet)
    (5am:is (null (request-selection sheet :silent-selection 'string :timeout 0.1)))
    (5am:is (eql :timeout (failure-of-request sheet :silent-selection :timeout 0.1)))
    (5am:is (eql :timeout (failure-of-request sheet :silent-selection :timeout 0)))))

(5am:def-test request+left-early ()
  "A program that leaves the request takes it back."
  (with-test-port (port sheet)
    (handler-case (sb-ext:with-timeout 0.2
                    (request-selection sheet :silent-selection 'string))
      (sb-ext:timeout () nil))
    (5am:is (eql :aborted (climi::selection-event-failure
                           (climi::selection-event *unanswered-request*))))))
