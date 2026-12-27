(in-package #:fork-scripts)

;; Count installations in our own load actions, not ASDF, prerequisites or
;; COMPILE-FILE. Literal values can cause one compilation per definition.
(defvar *loading-system* nil)

(defmethod asdf:perform :around ((op asdf:load-op) (file asdf:source-file))
  (let ((*loading-system* (asdf:component-name (asdf:component-system file))))
    (call-next-method)))

(let ((silex 0) (core 0) (registrations 0))
  (sb-int:encapsulate 'sb-pcl::install-optimized-constructor 'count
    (lambda (function ctor)
      (when *loading-system*
        (cond ((uiop:string-prefix-p "silex/" *loading-system*)
               (incf silex))
              ((uiop:string-prefix-p "clim-core/" *loading-system*)
               (incf core)
               (let ((name (sb-pcl::ctor-class-or-name ctor)))
                 (when (and (symbolp name)
                            (member (symbol-name name)
                                    '("PRESENTATION-TRANSLATOR" "PRESENTATION-ACTION"
                                      "PRESENTATION-COMMAND-TRANSLATOR" "DRAG-N-DROP-TRANSLATOR"
                                      "PRESENTATION-GF-INFO")
                                    :test #'equal))
                   (incf registrations))))))
      (funcall function ctor)))
  (unwind-protect (asdf:load-system "clim-core")
    (sb-int:unencapsulate 'sb-pcl::install-optimized-constructor 'count))
  (assert-loaded-from-checkout)
  (format t "~&Constructors: ~D in Silex, ~D in the core, including ~D for presentations.~%"
          silex core registrations)
  (assert (plusp (+ silex core)))
  (assert (<= registrations 1))
  (assert (<= core 12))
  (assert (<= silex 18)))
