(in-package #:clim-tests)

(def-suite* :mcclim.design
  :in :mcclim)

(defvar *mcclim.design/foo*)

(test opacity-value.standard-color
  "Test that the standard-color is a solid design."
  (is (= 1 (opacity-value +red+))))

(test color-rgb.standard-color
  "Smoke test for color-rgb."
  (is (equalp '(1.0 1.0 1.0) (multiple-value-list (color-rgb +white+)))))

(test color-rgba.standard-color
  "Smoke test for color-rgba."
  (is (equalp '(1.0 1.0 1.0 1.0) (multiple-value-list (color-rgba +white+)))))

(test color-rgba.indirect-ink
  "Test that color-rgba works on indirect inks."
  (let ((ink (make-instance 'climi::indirect-ink
                            :default clim:+white+
                            :symbol '*mcclim.design/foo*)))
    (is (equalp '(1.0 1.0 1.0 1.0) (multiple-value-list (color-rgba ink))))
    (let ((*mcclim.design/foo* +brown+))
      (is (equalp (multiple-value-list (color-rgba ink))
                  (multiple-value-list (color-rgba +brown+)))))
    (let ((*mcclim.design/foo* +flipping-ink+))
      (signals error (color-rgba ink)))))

(test design-ink.standard-color
  "Smoke test for design-ink."
  (is (eql +red+ (design-ink +red+ 0 0))))

(test design-ink.region
  "Test that regions can be treated as inks."
  (let ((region (make-rectangle* 10 10 20 20)))
    (is (= 0 (opacity-value (design-ink region 0 0))))
    (is (= 1 (opacity-value (design-ink region 15 15))))))

(defun color-components (color)
  (multiple-value-list (color-rgb color)))

(test make-rgb-color.close-colors
  "A color has its own components, whatever colors were made before it."
  (let ((half (make-gray-color 1/2)) (close (make-gray-color 128/255)))
    (is (equal '(1/2 1/2 1/2) (color-components half)))
    (is (equal '(128/255 128/255 128/255) (color-components close)))
    (is (not (climi::design-equalp half close)))
    (is (climi::design-equalp half (make-gray-color 0.5)))))

(test make-named-color.names
  "A color keeps the name that it was made with."
  (let* ((first (climi::make-named-color "close-first" 1/2 1/4 3/4))
         (second (climi::make-named-color "close-second" 1/2 1/4 3/4)))
    (is (search "\"close-first\"" (prin1-to-string first)))
    (is (search "\"close-second\"" (prin1-to-string second)))
    (is (climi::design-equalp first second))
    (is (eq first (climi::make-named-color "close-first" 1/2 1/4 3/4)))))

(defvar *color-literals*)

(test color-literals
  "Colors that are literals in compiled files are the same colors when they are loaded."
  (flet ((load-literals ()
           (uiop:with-temporary-file (:stream stream :pathname source :type "lisp")
             (format stream "(cl:in-package #:clim-tests)~@
                             (setf *color-literals*
                                   '(#.(make-rgb-color 1/2 0.25 3/4) #.+red+ #.+ghost-white+))")
             (finish-output stream)
             (uiop:with-temporary-file (:pathname fasl :type "fasl")
               (compile-file source :output-file fasl :verbose nil :print nil)
               (load fasl)
               *color-literals*))))
    (destructuring-bind (color red white) (load-literals)
      (is (equal '(1/2 0.25 3/4) (color-components color)))
      (is (string= (princ-to-string (make-rgb-color 1/2 0.25 3/4)) (princ-to-string color)
                   :end1 30 :end2 30))
      (is (eq +red+ red))
      (is (eq +ghost-white+ white))
      (is (eq red (second (load-literals)))))))

(test argb32-from-ink.rounds
  "A pixel has the nearest levels to the components of an ink."
  (is (= #xFF804000 (climi::argb32-from-ink (make-rgb-color 1/2 1/4 0))))
  (is (= #x80FF0000 (climi::argb32-from-ink (compose-in +red+ (make-opacity 1/2)))))
  (loop for octet from 0 to 255
        do (is (= octet (ldb (byte 8 0) (climi::argb32-from-ink
                                         (make-gray-color (/ octet 255.0))))))))
