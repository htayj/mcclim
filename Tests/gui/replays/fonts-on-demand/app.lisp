(in-package #:clim-user)

(defvar *looking-up-name* nil)
(defvar *lock-violations* nil)

(defmethod climi::invoke-with-port-locked :before
    ((port mcclim-truetype:ttf-port-mixin) continuation)
  (declare (ignore continuation))
  (when *looking-up-name*
    (sb-ext:atomic-push :port-lock *lock-violations*)))

(defmethod slot-unbound :before
    (class (port mcclim-truetype:ttf-port-mixin) (slot (eql 'mcclim-truetype::font-dpi)))
  (declare (ignore class))
  (when (sb-thread:holding-mutex-p mcclim-truetype:*zpb-font-lock*)
    (sb-ext:atomic-push :dpi-under-font-lock *lock-violations*)))

(defvar *arrivals* nil)
(defvar *release* nil)

(defmethod climb:make-graft :before ((port climi::basic-port) &key &allow-other-keys)
  (when *arrivals*
    (sb-thread:signal-semaphore *arrivals*)
    (assert (sb-thread:wait-on-semaphore *release* :timeout 10))))

(defun race-grafts (port units &optional display-thread)
  (let ((before (length (climi::port-grafts port))))
    (setf *arrivals* (sb-thread:make-semaphore)
          *release* (sb-thread:make-semaphore))
    (flet ((ask () (find-graft :port port :units units)))
      (let* ((first (clim-test-util:start-own-process
                     (if display-thread
                         (lambda () (funcall display-thread port units :synchronize t))
                         #'ask)))
             (rest (progn
                     (assert (sb-thread:wait-on-semaphore *arrivals* :timeout 10))
                     (loop repeat 7 collect (clim-test-util:start-own-process #'ask)))))
        (dotimes (i 7) (assert (sb-thread:wait-on-semaphore *arrivals* :timeout 10)))
        (sb-thread:signal-semaphore *release* 8)
        (let ((graft (clim-test-util:join-own-process first))
              (others (mapcar #'clim-test-util:join-own-process rest)))
          (setf *arrivals* nil *release* nil)
          (assert (every (lambda (other) (eq other graft)) others))
          (assert (eq (ask) graft))
          (assert (= (1+ before) (length (climi::port-grafts port))))
          (assert (not (eq graft (climb:make-graft port :orientation :default :units units)))))))))

(defun simultaneous-fonts (port style &key named)
  (let* ((gate (sb-thread:make-semaphore))
         (readers (loop repeat 8 collect
                        (clim-test-util:start-own-process
                         (lambda ()
                           (sb-thread:wait-on-semaphore gate)
                           (let ((*looking-up-name* named))
                             (climb:text-style-mapping port style)))))))
    (sb-thread:signal-semaphore gate 8)
    (mapcar #'clim-test-util:join-own-process readers)))

(defun check-fonts (port)
  (let* ((loaders (slot-value port 'mcclim-truetype::font-loader-cache))
         (plain (make-text-style :fix :roman 12))
         (named (make-text-style "DejaVu Sans" "Book" 12)))
    (assert (zerop (hash-table-count loaders)))
    (let* ((plain-fonts (simultaneous-fonts port plain))
           (first (first plain-fonts)))
      (assert (every (lambda (font) (eq font first)) plain-fonts))
      (assert (= 1 (length (climi::port-grafts port))))
      (assert (= 1 (hash-table-count loaders)))
      (let* ((fonts (simultaneous-fonts port named :named t))
             (sans (climb:text-style-mapping port (make-text-style :sans-serif :roman 12)))
             (families (clime:port-all-font-families port)))
        (assert (null *lock-violations*))
        (assert (every (lambda (font) (eq font sans)) fonts))
        (assert (eq first (climb:text-style-mapping port plain)))
        (assert (find "DejaVu Serif" families :key #'clime:font-family-name :test #'equal))
        (assert (handler-case
                    (progn (climb:text-style-mapping port (make-text-style "No such font" "Book" 12))
                           nil)
                  (simple-error (condition)
                    (search "can't map the text style" (princ-to-string condition)))))
        (let* ((loader (mcclim-truetype::zpb-ttf-font-loader (clime:font-face first)))
               (file (zpb-ttf::input-stream loader)))
          (assert (typep file 'file-stream))
          (clim-test-util:call-in-own-process
           (lambda () (clime:port-all-font-families port :invalidate-cache t)))
          (assert (not (eq first (climb:text-style-mapping port plain))))
          (assert (not (open-stream-p file)))
          (assert (open-stream-p (zpb-ttf::input-stream loader)))
          (assert (mcclim-truetype:font-glyph-info
                   first (mcclim-truetype:char-glyph-code #\Q nil) :left-to-right)))))))

(defun check-failed-copy ()
  (let* ((port (make-instance 'mcclim-render:render-port-mixin :server-path '(:test) :dpi 96))
         (font (climb:text-style-mapping port (make-text-style :fix :roman 12)))
         (loader (mcclim-truetype::zpb-ttf-font-loader (clime:font-face font)))
         (file (zpb-ttf::input-stream loader)))
    (unwind-protect
         (progn
           (sb-int:encapsulate 'mcclim-truetype::copy-font-stream 'failed-copy
                               (constantly nil))
           (mcclim-truetype::invalidate-port-font-cache port)
           (assert (open-stream-p file))
           (assert (mcclim-truetype:font-glyph-info
                    font (mcclim-truetype:char-glyph-code #\Q nil) :left-to-right)))
      (sb-int:unencapsulate 'mcclim-truetype::copy-font-stream 'failed-copy)
      (destroy-port port))
    (assert (not (open-stream-p (zpb-ttf::input-stream loader))))))

(define-application-frame fonts-on-demand () ()
  (:menu-bar nil)
  (:pane :push-button :label "Done"
         :activate-callback (lambda (button) (frame-exit (gadget-client button))))
  (:geometry :width 200 :height 80))

(check-failed-copy)
(let ((port (find-port :server-path '(:null))))
  (unwind-protect (race-grafts port :device) (destroy-port port)))
(check-fonts (find-port))
(if (string= (uiop:getenv "GUI_BACKEND") "sdl2")
    (progn
      (load (merge-pathnames "sdl-thread.lisp" *load-truename*))
      (let ((port (find-port :server-path '(:sdl2 :version :grafts))))
        (unwind-protect
             (race-grafts port :device (symbol-function 'find-on-display-thread))
          (destroy-port port))))
    (race-grafts (find-port) :inches))
(run-frame-top-level (make-application-frame 'fonts-on-demand))
(gui-log:note "DONE")
