;;;;  (c) copyright 2020 Jan Moringen
;;;;  (c) copyright 2020 Daniel Kochmański
;;;;
;;;; This library is free software; you can redistribute it and/or
;;;; modify it under the terms of the GNU Library General Public
;;;; License as published by the Free Software Foundation; either
;;;; version 2 of the License, or (at your option) any later version.
;;;;
;;;; This library is distributed in the hope that it will be useful,
;;;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;;;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
;;;; Library General Public License for more details.
;;;;
;;;; You should have received a copy of the GNU Library General Public
;;;; License along with this library; if not, write to the
;;;; Free Software Foundation, Inc., 59 Temple Place - Suite 330,
;;;; Boston, MA  02111-1307  USA.

(in-package #:clim-tests)

(def-suite* :mcclim.text-styles
  :in :mcclim)

(test parse-text-style.smoke
  "Smoke test for the `parse-text-style' function."

  (mapc (lambda (input-and-expected)
          (destructuring-bind (input &optional (expected t))
              input-and-expected
            (case expected
              ((t :no-op)
               (let ((result (climi::parse-text-style input)))
                 (is-true (text-style-p result))
                 (when (eq expected :no-op)
                   (is (eq input result)))))
              (error
               (signals error (climi::parse-text-style input))))))
        `(;; Invalid text style specifications
          (1                 error)
          ((nil nil)         error)
          ((nil nil nil nil) error)
          ;; Valid ones
          (nil)
          ((nil nil nil))
          ((:fix nil 22))
          ;; Must be returned as-is
          (,(make-text-style nil nil nil) :no-op)
          (,(make-text-style :fix nil nil) :no-op)
          (,(make-text-style :fix :roman :small) :no-op)
          (,(make-text-style nil nil :smaller) :no-op)
          (,(make-text-style nil nil :larger) :no-op)
          (,(make-text-style :fix :roman 10) :no-op))))

(test parse-text-style*.smoke
  "Smoke test for the `parse-text-style*' function."

  (mapc (lambda (input-and-expected)
          (destructuring-bind (input &optional (expected t))
              input-and-expected
            (case expected
              ((t :no-op)
               (let ((result (climi::parse-text-style* input)))
                 (is-true (text-style-p result))
                 (is-true (climi::text-style-fully-specified-p result))
                 (when (eq expected :no-op)
                   (is (eq input result)))))
              (error
               (signals error (climi::parse-text-style* input))))))
        `(;; Invalid text style specifications default to *undefined-text-style*.
          (1                 t)
          ((nil nil)         t)
          ((nil nil nil nil) t)
          ;; Valid ones
          (nil)
          ((nil nil nil))
          (,(make-text-style nil nil nil))
          (,(make-text-style :fix nil nil))
          (,(make-text-style :fix :roman :small))
          (,(make-text-style nil nil :smaller))
          (,(make-text-style nil nil :larger))
          ;; Must be returned as-is
          (,(make-text-style :fix :roman 10) :no-op))))

(test merge-text-styles.relative-sizes
  "A relative size stays as it is until it is merged with a size."
  (flet ((size (size1 size2)
           (text-style-size (merge-text-styles (make-text-style nil nil size1)
                                               (make-text-style nil nil size2)))))
    (is (eq :larger (size :larger nil)))
    (is (eq :smaller (size :smaller nil)))
    (is (eq :normal (size :larger :small)))
    (is (eql 16 (size :larger 12)))
    (is (null (size nil nil)))))

(test merge-text-styles.relative-sizes-keep-their-direction
  "Neither the least nor the greatest size turns :SMALLER into larger or :LARGER into smaller."
  (flet ((size (relative size)
           (text-style-size (merge-text-styles (make-text-style nil nil relative)
                                               (make-text-style nil nil size)))))
    (dolist (size '(1 4 6 7 12 36 40 48 50 72))
      (is (<= (size :smaller size) size))
      (is (<= size (size :larger size))))
    (is (< (size :smaller 72) 72))
    (is (< 4 (size :larger 4)))))

(test normalize-font-size.relative-to-the-default
  "A relative size without another size is relative to that of the default text style."
  (dolist (default '(:tiny :normal :huge 9 14 30))
    (let ((climi::*default-text-style* (make-text-style :sans-serif :roman default)))
      (let ((smaller (climb:normalize-font-size :smaller))
            (same (climb:normalize-font-size nil))
            (larger (climb:normalize-font-size :larger)))
        (is (eql same (climb:normalize-font-size default)))
        (is (if (eq default :tiny) (= smaller same) (< smaller same)))
        (is (if (eq default :huge) (= larger same) (< same larger))))))
  (signals error (climb:normalize-font-size :enormous)))
