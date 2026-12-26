(defpackage #:scigraph.test
  (:use #:cl #:fiveam)
  (:shadowing-import-from #:fiveam #:test)
  (:export #:run-tests))

(in-package #:scigraph.test)

(def-suite :scigraph)

(defun run-tests ()
  (run! :scigraph))
