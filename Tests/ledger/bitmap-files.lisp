(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.bitmap-files
  :in :mcclim.ledger)

(defmethod read-bitmap-file ((type (eql :ledger)) pathname &key (level 0))
  (declare (ignore pathname))
  (values (make-array '(1 2) :initial-contents `((0 ,level)))
          (list +red+ +green+ +blue+)))

(defun ledger-icon ()
  (asdf:system-relative-pathname "mcclim" "Applications/Listener/icons/folder.xpm"))

(test ledger.read-bitmap-file
  "The format is the first argument, and applications may add methods for it."
  (is (typep #'read-bitmap-file 'generic-function))
  (is (equalp #2A((0 2)) (read-bitmap-file :ledger "none" :level 2)))
  (is (equalp #2A((0 0)) (read-bitmap-file :ledger "none"))))

(test ledger.read-bitmap-file.readers
  "Readers from DEFINE-BITMAP-FILE-READER are still used, and :X11 is :BITMAP."
  (let ((climi::*bitmap-file-readers* (make-hash-table :test 'equalp)))
    (signals unsupported-bitmap-format (read-bitmap-file :x11 (ledger-icon)))
    (define-bitmap-file-reader :bitmap (pathname) (values :bitmap (pathname-name pathname)))
    (is (equal '(:bitmap "folder")
               (multiple-value-list (read-bitmap-file :x11 (ledger-icon)))))
    (define-bitmap-file-reader :fallback (pathname) (pathname-type pathname))
    (is (equal "xpm" (read-bitmap-file :unheard-of (ledger-icon))))))

(test ledger.make-pattern-from-bitmap-file
  "The pattern is read by :TYPE, or :FORMAT, with the other arguments passed on."
  (flet ((right-ink (&rest args)
           (design-ink (apply #'make-pattern-from-bitmap-file "none" args) 1 0)))
    (is (eq +blue+ (right-ink :type :ledger :level 2)))
    (is (eq +green+ (right-ink :format :ledger :level 1)))
    (is (eq +white+ (right-ink :type :ledger :level 1
                               :designs (list +black+ +white+ +black+))))))
