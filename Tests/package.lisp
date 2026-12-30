(cl:defpackage "CLIM-TESTS"
  (:use "CLIM-LISP" "CLIM" "CLIME" "FIVEAM")
  (:shadowing-import-from "FIVEAM" "TEST")
  (:import-from "CLIMI"
                "COORDINATE="
                "BASIC-OUTPUT-RECORD"
                "NULL-BOUNDING-RECTANGLE-P")
  (:import-from "CLIMI"
                "DSET" "DREF" "DLET"
                "MAKE-DYNAMIC-VARIABLE" "MAKE-THREAD-LOCAL-VARIABLE"
                "DYNAMIC-VARIABLE-BOUND-P" "DYNAMIC-VARIABLE-MAKUNBOUND"
                "CLASS-WITH-DYNAMIC-SLOTS" "SLOT-DLET"
                "DEFINE-CLASS-WITH-DYNAMIC-SLOTS")
  (:import-from "CLIM-TEST-UTIL"
                "FAILS" "COMPILATION-SIGNALS"
                "START-OWN-PROCESS" "JOIN-OWN-PROCESS" "CALL-IN-OWN-PROCESS"
                "COUNT-AFTER-COLLECTION")
  (:export "RUN-TESTS"))

(cl:in-package "CLIM-TESTS")

(def-suite :mcclim)

(defun run-tests ()
  (run! :mcclim))
