(in-package "CLIM-USER")
(load (merge-pathnames "../external-clipboard/client.lisp" *load-truename*))

(defparameter *clx-p* (equal "clx" (uiop:getenv "GUI_BACKEND")))
(defvar *failures* '())

(define-application-frame large-clipboard () ()
  (:menu-bar nil)
  (:panes (one :application :scroll-bars nil) (other :application :scroll-bars nil))
  (:layouts (default (vertically () one other)))
  (:geometry :left 20 :top 30 :width 300 :height 200))

(defun check (name success)
  (gui-log:note "~A: ~:[failed~;passed~]" name success)
  (unless success (push name *failures*)))

(defmacro checking ((name) &body body)
  `(let ((start (get-internal-real-time)))
     (check ,name (handler-case (progn ,@body)
                    (error (condition)
                      (gui-log:note "~A" (substitute #\Space #\Newline (princ-to-string condition)))
                      nil)))
     (gui-log:note "~D ms" (round (* 1000 (- (get-internal-real-time) start))
                                  internal-time-units-per-second))))

(defun large-text (bytes)
  "Characters of one, two and three bytes, so that a piece can end inside of one."
  (let ((text (make-string (floor bytes 2))))
    (dotimes (index (length text) text)
      (setf (char text index) (char "aé€" (mod index 3))))))

(defun paste (sheet &rest arguments)
  (apply #'clime:request-selection sheet :clipboard 'string arguments))

(defun failure-of-paste (sheet &rest arguments)
  "Why there is no text, or the text that came."
  (handler-case (apply #'paste sheet :errorp t arguments)
    (clime:selection-request-error (condition) (clime:selection-error-failure condition))))

(defun call-with-xclip-text (text function)
  (uiop:with-temporary-file (:pathname file)
    (with-open-file (stream file :direction :output :if-exists :supersede :external-format :utf-8)
      (write-string text stream))
    (let ((process (uiop:launch-program (list "xclip" "-quiet" "-selection" "clipboard" "-in"
                                              (uiop:native-namestring file)))))
      (unwind-protect
           (progn (sleep 1) (funcall function))
        (uiop:terminate-process process)
        (uiop:wait-process process)))))

(defun xclip-paste ()
  (uiop:with-temporary-file (:pathname file)
    (uiop:run-program (list "timeout" "60" "xclip" "-selection" "clipboard" "-out" "-target" "UTF8_STRING")
                      :output file)
    (uiop:read-file-string file :external-format :utf-8)))

;;; Partners that stop

(defun send-notify (requestor selection target property time)
  (xlib:send-event requestor :selection-notify nil :event-window requestor
                   :selection selection :target target :property property :time time)
  (xlib:display-force-output (xlib:window-display requestor)))

(defun offer-in-pieces (window pieces function)
  "Answer one paste with PIECES pieces and call FUNCTION in place of the next one."
  (let ((display (xlib:window-display window)) (asker nil) (reply nil))
    (loop
      (xlib:event-case (display :timeout 10 :discard-p t)
        (:selection-request (requestor selection target property time)
          (cond ((eq target :targets)
                 (xlib:change-property requestor property
                                       (list (xlib:intern-atom display :utf8_string)) :atom 32))
                (t
                 (setf asker requestor reply property
                       (xlib:window-event-mask requestor) (xlib:make-event-mask :property-change))
                 (xlib:change-property requestor property '(10000000) :incr 32)))
          (send-notify requestor selection target property time)
          t)
        (:property-notify (atom state)
          (when (and asker (eq atom reply) (eq state :deleted))
            (when (minusp (decf pieces))
              (return-from offer-in-pieces (funcall function)))
            (xlib:change-property asker reply (make-array 1000 :initial-element 97) :utf8_string 8)
            (xlib:display-force-output display))
          t)))))

(defun call-with-stopping-owner (pieces dies function)
  (let* ((ready (sb-thread:make-semaphore))
         (stop (sb-thread:make-semaphore))
         (thread (sb-thread:make-thread
                  (lambda ()
                    (with-x-client (window)
                      (offer-text window '(:clipboard))
                      (sb-thread:signal-semaphore ready)
                      (when pieces
                        (offer-in-pieces window pieces (constantly nil)))
                      (unless dies
                        (sb-thread:wait-on-semaphore stop :timeout 60)))))))
    (sb-thread:wait-on-semaphore ready :timeout 10)
    (sleep 1/2)
    (unwind-protect (funcall function)
      (sb-thread:signal-semaphore stop)
      (sb-thread:join-thread thread))))

(defun stop-asking ()
  "Ask for the text, take one piece and close the connection."
  (with-x-client (window)
    (let ((display (xlib:window-display window)))
      (setf (xlib:window-event-mask window) (xlib:make-event-mask :property-change))
      (xlib:convert-selection :clipboard :utf8_string window :reply)
      (xlib:event-case (display :timeout 10 :discard-p t)
        (:selection-notify () t))
      (multiple-value-bind (data type) (xlib:get-property window :reply :delete-p t)
        (declare (ignore data))
        (xlib:event-case (display :timeout 10 :discard-p t)
          (:property-notify (atom state)
            (and (eq atom :reply) (eq state :new-value))))
        type))))

(defun transfers (frame)
  (length (climi::get-property (port frame) (find-symbol "OUTGOING-TRANSFERS" "CLIM-CLX"))))

(defun check-partners (frame sheet)
  (setf (symbol-value (find-symbol "*SELECTION-PATIENCE*" "CLIM-CLX")) 2)
  (dolist (pieces '(nil 0 1 3))
    (dolist (dies '(t nil))
      (call-with-stopping-owner
       pieces dies
       (lambda ()
         (let ((failure (failure-of-paste sheet)))
           (gui-log:note "~S" (if (stringp failure) (length failure) failure))
           (check (format nil "Owner ~:[is silent~;dies~] after ~A pieces" dies pieces)
                  (member failure (if pieces '(:timeout) '(:timeout :unavailable)))))))))
  (call-with-stopping-owner
   1 nil (lambda () (check "The time of the asker" (eq :timeout (failure-of-paste sheet :timeout 1/2)))))
  (let ((text (large-text 1000000)))
    (clime:publish-selection sheet :clipboard text 'string)
    (checking ("A large text is announced as pieces") (eq :incr (stop-asking)))
    (checking ("The next one gets all") (equal text (xclip-paste)))
    (sleep 3)
    (check "Nothing is kept for the dead one" (zerop (transfers frame)))))

(defun check-large (frame)
  (let ((one (find-pane-named frame 'one)) (other (find-pane-named frame 'other)))
    (dolist (bytes '(1000000 10000000))
      (let ((text (large-text bytes)))
        (call-with-xclip-text
         text (lambda ()
                (checking ((format nil "~D bytes from another program" bytes))
                  (equal text (paste one)))))
        (clime:publish-selection one :clipboard text 'string)
        (checking ((format nil "~D bytes to another program" bytes))
          (equal text (xclip-paste)))
        (checking ((format nil "~D bytes to another pane" bytes))
          (equal text (paste other)))))
    (when *clx-p*
      (check-partners frame one))))

(define-large-clipboard-command (com-check) ()
  (check-large *application-frame*)
  (frame-exit *application-frame*))

(defmethod read-frame-command ((frame large-clipboard) &key stream)
  (declare (ignore stream))
  '(com-check))

(run-frame-top-level (make-application-frame 'large-clipboard))
(gui-log:note "FAILED ~S" *failures*)
(gui-log:leave :code (if *failures* 1 0))
