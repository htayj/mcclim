(in-package "CLIM-USER")

(defmacro with-x-client ((window) &body body)
  (let ((display (gensym)))
    `(let ((,display (xlib:open-default-display)))
       (unwind-protect
            (let ((,window (xlib:create-window
                            :parent (xlib:screen-root (first (xlib:display-roots ,display)))
                            :x 0 :y 0 :width 1 :height 1)))
              ,@body)
         (xlib:close-display ,display)))))

(defun request-property (window box target)
  (let ((display (xlib:window-display window)))
    (assert (xlib:selection-owner display box) () "Nobody owns ~S" box)
    (xlib:convert-selection box target window :reply)
    (let ((reply (xlib:event-case (display :timeout 4 :discard-p t)
                   (:selection-notify (property) (or property :refused)))))
      (ecase reply
        (:reply (xlib:get-property window :reply :delete-p t))
        (:refused nil)))))

(defun read-from-application (window box)
  (sb-ext:octets-to-string (coerce (request-property window box :utf8_string)
                                   '(vector (unsigned-byte 8)))
                           :external-format :utf-8))

(defun clipboard-targets (window)
  (mapcar (lambda (atom) (xlib:atom-name (xlib:window-display window) atom))
          (request-property window :clipboard :targets)))

(defun offer-text (window boxes)
  (let ((display (xlib:window-display window)))
    (dolist (box boxes)
      (xlib:set-selection-owner display box window))
    (xlib:display-finish-output display)))

(defun send-text (window property data)
  (loop for start from 0 below (length data) by 65536
        do (xlib:change-property window property data :utf8_string 8
                                  :start start :end (min (+ start 65536) (length data))
                                  :mode (if (zerop start) :replace :append))))

(defun answer-pastes (display clipboard primary stop)
  (loop until (sb-thread:try-semaphore stop)
        do (xlib:event-case (display :timeout 1/20 :discard-p t)
             (:selection-request (requestor selection target property time)
               (case target
                 (:targets
                  (xlib:change-property requestor property
                                        (list (xlib:intern-atom display :utf8_string)) :atom 32))
                 (:utf8_string
                  (send-text requestor property (ecase selection
                                                  (:clipboard clipboard)
                                                  (:primary primary))))
                 (otherwise (setf property :none)))
               (xlib:send-event requestor :selection-notify nil :event-window requestor
                                :selection selection :target target :property property :time time)
               (xlib:display-force-output display)
               t))))

(defun call-with-owner (clipboard primary function)
  (with-x-client (window)
    (offer-text window '(:clipboard :primary))
    (let* ((stop (sb-thread:make-semaphore))
           (thread (sb-thread:make-thread
                    (lambda ()
                      (answer-pastes (xlib:window-display window)
                                     (sb-ext:string-to-octets clipboard :external-format :utf-8)
                                     (sb-ext:string-to-octets primary :external-format :utf-8)
                                     stop)))))
      (unwind-protect (funcall function)
        (sb-thread:signal-semaphore stop)
        (sb-thread:join-thread thread)))))
