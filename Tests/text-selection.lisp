(cl:in-package #:clim-tests)

(def-suite* :mcclim.text-selection
  :in :mcclim)

(defclass text-selection-sheet (standard-sheet-input-mixin basic-sheet)
  ((port :initarg :port :reader port)))

(test text-selection.smoke
  "Smoke test for the text selection protocol."
  (let* ((port (make-instance 'clim:basic-port))
         (sheet-1 (make-instance 'text-selection-sheet :port port))
         (sheet-2 (make-instance 'text-selection-sheet :port port))
         (box-1 :testing-selection-1)
         (box-2 :testing-selection-2))
    (publish-selection sheet-1 box-1 42 'integer)
    ;; all sheets with same port should have access to same content
    (is (eql 42 (request-selection sheet-1 box-1 'integer)))
    (is (eql 42 (request-selection sheet-2 box-1 'integer)))
    ;; types are gracefully matched (but not really verified)
    (is (equal '(42 integer) (multiple-value-list (request-selection sheet-2 box-1 't))))
    (is (equal '(42 integer) (multiple-value-list (request-selection sheet-2 box-1 'integer))))
    (is (null (request-selection sheet-2 box-1 'fixnum)))
    (is (null (request-selection sheet-2 box-1 'sequence)))
    (is (null (request-selection sheet-2 box-1 'bit)))
    ;; it is possible to overwrite box
    (let ((publish (publish-selection sheet-2 box-1 64.2 'float)))
      (is (eql 64.2 (request-selection sheet-1 box-1 'float)))
      (is (eql 64.2 (request-selection sheet-2 box-1 't)))
      ;; only the current publication can be released
      (is (null (release-selection sheet-1 box-1 nil)))
      (is (eql 64.2 (request-selection sheet-1 box-1 'float)))
      (is (not (null (release-selection sheet-1 box-1 publish)))))
    (is (null (request-selection sheet-1 box-1 't)))
    (is (null (request-selection sheet-1 box-1 'null)))
    ;; not cross-box contignency
    (publish-selection sheet-1 box-2 "daniel" 'string)
    (is (stringp (request-selection sheet-1 box-2 'string)))
    (is (null (request-selection sheet-1 box-1 'string)))))
