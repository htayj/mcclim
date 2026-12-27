(in-package #:fork-scripts)

;; Count installations, not seconds. The same class and initarg names can
;; produce a separate compiled constructor for every literal translator.
(let ((registrations 0)
      (total 0))
  (sb-int:encapsulate 'sb-pcl::install-optimized-constructor 'count
    (lambda (function ctor)
      (incf total)
      (let ((name (sb-pcl::ctor-class-or-name ctor)))
        (when (and (symbolp name)
                   (member (symbol-name name)
                           '("PRESENTATION-TRANSLATOR" "PRESENTATION-ACTION"
                             "PRESENTATION-COMMAND-TRANSLATOR" "DRAG-N-DROP-TRANSLATOR"
                             "PRESENTATION-GF-INFO")
                           :test #'equal))
          (incf registrations)))
      (funcall function ctor)))
  (unwind-protect (asdf:load-system "clim-core")
    (sb-int:unencapsulate 'sb-pcl::install-optimized-constructor 'count))
  (assert-loaded-from-checkout)
  (assert (plusp total))
  (format t "~&Presentation registration installed ~D constructor~:P.~%" registrations)
  (assert (<= registrations 5)))
