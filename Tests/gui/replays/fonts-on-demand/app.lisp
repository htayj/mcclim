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

(defun check-fonts (port)
  (let* ((loaders (slot-value port 'mcclim-truetype::font-loader-cache))
         (plain (make-text-style :fix :roman 12))
         (named (make-text-style "DejaVu Sans" "Book" 12)))
    (assert (zerop (hash-table-count loaders)))
    (let ((first (climb:text-style-mapping port plain)))
      (assert (= 1 (hash-table-count loaders)))
      (let* ((gate (sb-thread:make-semaphore))
             (readers (loop repeat 4 collect
                            (clim-test-util:start-own-process
                             (lambda ()
                               (sb-thread:wait-on-semaphore gate)
                               (let ((*looking-up-name* t))
                                 (climb:text-style-mapping port named))))))
             (fonts (progn (sb-thread:signal-semaphore gate 4)
                           (mapcar #'clim-test-util:join-own-process readers)))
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
        (clime:port-all-font-families port :invalidate-cache t)
        (assert (not (eq first (climb:text-style-mapping port plain))))))))

(define-application-frame fonts-on-demand () ()
  (:menu-bar nil)
  (:pane :push-button :label "Done"
         :activate-callback (lambda (button) (frame-exit (gadget-client button))))
  (:geometry :width 200 :height 80))

(check-fonts (find-port))
(run-frame-top-level (make-application-frame 'fonts-on-demand))
(gui-log:note "DONE")
