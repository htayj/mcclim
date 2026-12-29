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
    (is (clime:design-equalp +blue+ (right-ink :type :ledger :level 2)))
    (is (clime:design-equalp +green+ (right-ink :format :ledger :level 1)))
    (is (eq +white+ (right-ink :type :ledger :level 1
                               :designs (list +black+ +white+ +black+))))))

(defun bitmap-of-text (text)
  (uiop:with-temporary-file (:stream stream :pathname pathname :type "xbm")
    (write-string text stream)
    (finish-output stream)
    (multiple-value-list (read-bitmap-file :bitmap pathname))))

(test ledger.x11-bitmaps
  "A bitmap file of X11 is read with its lowest bit on the left, whatever its name is."
  (is (equalp (list #2A((1 0 0 0 0 0 0 0 1 0) (0 1 1 1 1 0 0 0 0 1))
                    (list +background-ink+ +foreground-ink+))
              (bitmap-of-text (format nil "/* by hand */~%#define arrow_width 10
#define arrow_height 2~%#define arrow_x_hot 3~%#define arrow_y_hot 1
static unsigned char arrow_bits[] = {~%   0x01, 0x01,~%   0x1E, 0xfe};~%"))))
  (signals unsupported-bitmap-format
    (bitmap-of-text (format nil "#define a_width 8~%#define a_height 2~%char a_bits[] = {0x01};")))
  (signals unsupported-bitmap-format
    (bitmap-of-text (format nil "#define a_width 8~%#define a_height 1~%short a_bits[] = {0x0100};"))))

(test ledger.write-bitmap-file
  "The file is the first argument, and what a format cannot hold is an error."
  (uiop:with-temporary-file (:pathname pathname :type "png")
    (is (eq pathname (write-bitmap-file pathname #2A((0 1)) :designs (list +red+ +blue+)
                                                            :format :png)))
    (is (clime:design-equalp +blue+ (design-ink (make-pattern-from-bitmap-file pathname) 1 0)))
    (make-bitmap-file-from-pattern pathname (make-pattern #2A((1 0)) (list +red+ +green+))
                                   :format :png)
    (is (clime:design-equalp +green+ (design-ink (make-pattern-from-bitmap-file pathname) 0 0)))
    (signals unsupported-bitmap-format (write-bitmap-file pathname #2A((0 2))))
    (signals unsupported-bitmap-format
      (write-bitmap-file pathname #2A((0)) :designs (list (compose-in +red+ (make-opacity 1/2)))
                                           :format :pixmap))))

(defun xpm-ink (colors)
  "The ink of the pixel of an XPM file whose only color has the keys COLORS."
  (uiop:with-temporary-file (:stream stream :pathname pathname :type "xpm")
    (format stream "/* XPM */~%static char *one[] = {~%\"1 1 1 1\",~%\"X ~A\",~%\"X\"~%};~%"
            colors)
    (finish-output stream)
    (design-ink (make-pattern-from-bitmap-file pathname :type :xpm) 0 0)))

(test ledger.xpm-color-keys
  "The color for a color display is used wherever it stands, and else a grey or mono one."
  (flet ((rgb (colors) (multiple-value-list (color-rgb (xpm-ink colors)))))
    (dolist (colors '("c #FF0000" "m black c #FF0000" "g gray50 c #FF0000"
                      "g4 #888 m white c #FF0000" "s border c #FF0000"
                      "s border m black c red" "c #FF0000 m black"))
      (is (every #'= '(1 0 0) (rgb colors)) "~S gives ~S" colors (rgb colors)))
    (is (every #'= '(0 0 0) (rgb "m black")))
    (is (every #'= '(1 1 1) (rgb "m black g white")))
    (is (eq +transparent-ink+ (xpm-ink "s None c #FF0000")))
    (is (eq +transparent-ink+ (xpm-ink "m white c None")))))
