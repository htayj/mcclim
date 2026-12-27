(cl:in-package #:clim-properties)

;;; Icons

(defparameter *backend-icon-width* 12)
(defparameter *backend-icon-height* 16)

(defun backend-icon-array (type function)
  (let ((array (make-array (list *backend-icon-height* *backend-icon-width*)
                           :element-type type)))
    (dotimes (y *backend-icon-height* array)
      (dotimes (x *backend-icon-width*)
        (setf (aref array y x) (funcall function x y))))))

(defun backend-image-pixel (x y)
  (logior (ash (if (evenp y) #xff #x80) 24) (ash (* 16 x) 16) (ash (* 10 y) 8) 200))

(defun backend-index (x y)
  (mod (+ x (* 2 y)) 4))

(defun backend-opacity (x y)
  (/ (mod (+ x y) 3) 2.0))

(defun backend-icon (kind)
  (flet ((indexed ()
           (make-pattern (backend-icon-array t #'backend-index)
                         (list +red+ +transparent-ink+ +blue+ +foreground-ink+))))
    (ecase kind
      (:none nil)
      (:image (make-instance 'clime:image-pattern
                             :array (backend-icon-array '(unsigned-byte 32)
                                                        #'backend-image-pixel)))
      (:indexed (indexed))
      (:stencil (make-stencil (backend-icon-array 'single-float #'backend-opacity)))
      (:tile (make-rectangular-tile (indexed) 20 20))
      (:moved (transform-region (make-translation-transformation 3 4) (indexed)))
      (:several (list (indexed) (indexed))))))

(defun backend-icon-size (kind)
  (if (eq kind :tile)
      (list 20 20)
      (list *backend-icon-width* *backend-icon-height*)))

(defun backend-icon-pixel (kind x y)
  "What the pixel at X and Y of the icon of KIND has to be, in ARGB."
  (cond ((not (and (< x *backend-icon-width*) (< y *backend-icon-height*))) 0)
        ((eq kind :image) (backend-image-pixel x y))
        ((eq kind :stencil) (ash (round (* 255 (backend-opacity x y))) 24))
        (t (aref #(#xffff0000 0 #xff0000ff #xff000000) (backend-index x y)))))

(defun backend-same-pixel-p (a b)
  "Whether two pixels look the same: any two transparent ones, or a rounding apart."
  (or (= 0 (ldb (byte 8 24) a) (ldb (byte 8 24) b))
      (<= (pixel-distance a b) 1)))

(defun backend-check-port-lives (port)
  "Make a call that needs the event process on a backend where that owns the connection."
  (holds (integerp (port-modifier-state port)))
  (let ((process (climi::port-event-process port)))
    (when process
      (holds (sb-thread:thread-alive-p process)))))

(define-backend-property backend.window.icon
    ((first (gen-member :none :image :indexed :stencil :tile :moved :several))
     (second (gen-member :image :indexed :stencil :tile :moved :several)))
    (:needs (:mirrors :icon) :cost :heavy)
  (with-backend-port (port)
    (let ((errors (backend-call-collecting-errors
                   (lambda ()
                     (with-backend-window (window port :icon (backend-icon first))
                       (setf (climi::sheet-icon window) (backend-icon second))
                       (backend-check-port-lives port))))))
      (holds (null errors)))))

(defproperty backend.image-of-a-pattern
    ((kind (gen-member :image :indexed :stencil :tile :moved)))
    (:suite :mcclim.properties.backend)
  (let* ((image (climb:image-of-pattern (backend-icon kind)))
         (array (clime:pattern-array image)))
    (holds (typep image 'clime:image-pattern))
    (holds (equal (backend-icon-size kind)
                  (list (pattern-width image) (pattern-height image))))
    (dotimes (y (pattern-height image))
      (dotimes (x (pattern-width image))
        (holds (backend-same-pixel-p (backend-icon-pixel kind x y) (aref array y x)))))))

;;; What another client of the X server sees

(defun backend-call-with-x-window (name function)
  "Call FUNCTION with the X window called NAME, seen over a connection of its own."
  (let ((display (xlib:open-default-display)))
    (unwind-protect
         (labels ((find-window (window)
                    (if (equal name (ignore-errors (xlib:wm-name window)))
                        window
                        (some #'find-window (xlib:query-tree window)))))
           (let ((window (find-window (xlib:screen-root (xlib:display-default-screen display)))))
             (holds window "no X window is called ~S" name)
             (funcall function window)))
      (xlib:close-display display))))

(defun backend-check-icon (kind)
  "Compare the first icon that the window manager gets with the one of KIND."
  (backend-call-with-x-window
   "Backend"
   (lambda (window)
     (let ((data (xlib:get-property window :_NET_WM_ICON :result-type 'vector)))
       (holds (equal (backend-icon-size kind) (list (elt data 0) (elt data 1))))
       (destructuring-bind (width height) (backend-icon-size kind)
         (dotimes (y height)
           (dotimes (x width)
             (let ((wanted (backend-icon-pixel kind x y))
                   (found (elt data (+ 2 x (* y width)))))
               (holds (backend-same-pixel-p wanted found)
                      "at ~D ~D: #x~8,'0X instead of #x~8,'0X" x y found wanted)))))))))

(define-backend-property backend.window.icon-keeps-its-colors
    ((first (gen-member :none :image :indexed :stencil :tile :moved :several))
     (second (gen-member :image :indexed :stencil :tile :moved :several)))
    (:needs (:mirrors :icon :x-windows) :cost :heavy)
  (with-backend-port (port)
    (with-backend-window (window port :icon (backend-icon first))
      (backend-check-port-lives port)
      (unless (eq first :none)
        (backend-check-icon first))
      (setf (climi::sheet-icon window) (backend-icon second))
      (backend-check-port-lives port)
      (backend-check-icon second))))

(define-backend-property backend.window.wrong-icon-hurts-only-the-caller
    ((wrong (gen-member :color :number :list)))
    (:needs (:mirrors :icon) :cost :heavy)
  (with-backend-port (port)
    (let ((errors (backend-call-collecting-errors
                   (lambda ()
                     (with-backend-window (window port)
                       (handler-case
                           (setf (climi::sheet-icon window)
                                 (ecase wrong (:color +red+) (:number 5) (:list (list 5))))
                         (error () (classify :signalled)))
                       (backend-check-port-lives port))))))
      (holds (null errors)))))
