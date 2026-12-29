(in-package "SILEX/TESTS")

(defclass screen-port (clim-null:null-port) ())

(defmethod climb:find-port-type ((type (eql :test-screen)))
  (values 'screen-port 'identity))

(defun default-order (&rest types-and-ranks)
  (let ((climi::*server-path-search-order* '()))
    (loop for (type rank) in types-and-ranks
          do (climb:note-default-port-type type rank))
    climi::*server-path-search-order*))

(defun default-port-class ()
  (let ((port (find-port :server-path nil)))
    (unwind-protect (class-name (class-of port))
      (destroy-port port))))

(5am:test ports.default-order
  (let ((backends '((:test-one 10) (:test-two 20) (:test-last 100))))
    (alexandria:map-permutations
     (lambda (types) (5am:is (equal '(:test-one :test-two :test-last) (apply #'default-order types))))
     backends))
  (5am:is (equal '(:test-one :test-two) (default-order '(:test-one 10) '(:test-two 20) '(:test-one 10))))
  (5am:is (equal '(:test-two :test-one) (default-order '(:test-one 10) '(:test-two 20) '(:test-one 30)))))

(5am:test ports.default-port
  (let ((climi::*server-path-search-order* '()))
    (climb:note-default-port-type :null 100)
    (5am:is (eq 'clim-null:null-port (default-port-class)))
    (climb:note-default-port-type :test-not-loaded 1)
    (5am:is (eq 'clim-null:null-port (default-port-class)))
    (climb:note-default-port-type :test-screen)
    (5am:is (eq 'screen-port (default-port-class)))))

(5am:test ports.backends-are-noted
  (5am:is (member :null climi::*server-path-search-order*))
  (when (find-package "CLIM-CLX")
    (5am:is (member (first climi::*server-path-search-order*) '(:clx-ttf :clx-ff :clx-fb :clx)))))
