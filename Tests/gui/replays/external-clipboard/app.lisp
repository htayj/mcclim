(in-package "CLIM-USER")
(load (merge-pathnames "client.lisp" *load-truename*))

(defparameter *sdl2-p* (equal "sdl2" (uiop:getenv "GUI_BACKEND")))
(defparameter *sample* "café λ")

(define-application-frame copy-from () ()
  (:pretty-name "Copy here")
  (:menu-bar nil)
  (:pane :text-field :value *sample*)
  (:geometry :left 20 :top 30 :width 300 :height 50))

(defmethod clime:publish-selection :after ((sheet text-field-pane) (box (eql :clipboard)) value formats)
  (declare (ignore formats))
  (assert (equal *sample* value))
  (gui-log:note "Copied the field"))

(defun timed-paste (sheet box label)
  (let* ((start (get-internal-real-time))
         (text (clime:request-selection sheet box 'string :timeout 4)))
    (gui-log:note "~A: ~D characters in ~D ms" label (length text)
                  (round (* 1000 (- (get-internal-real-time) start)) internal-time-units-per-second))
    text))

(defun check-owner (sheet)
  (let* ((object (list 17))
         (action (clime:publish-selection sheet :clipboard object '(cons string)))
         (text (make-string (if *sdl2-p* 524288 128) :initial-element #\é))
         (primary (format nil "α~%β🌱")))
    (assert (eq object (clime:request-selection sheet :clipboard 'cons :timeout 4)))
    (call-with-owner
     text primary
     (lambda ()
       (assert (loop repeat 400 thereis (eq :terminated (clime:selection-state action))
                     do (sleep 1/100)) () "The foreign copy did not retire our publication")
       (assert (typep (clime:selection-event action) 'clime:selection-clear-event))
       (assert (null (clime:release-selection sheet :clipboard action)))
       (assert (equal text (timed-paste sheet :clipboard "Foreign clipboard")))
       (assert (equal primary (timed-paste sheet :primary "Foreign primary")))))
    (dolist (box '(:clipboard :primary))
      (assert (null (clime:request-selection sheet box 'string :timeout 4))))))

(defvar *destroyer* nil)
(defvar *failures* nil)

(defun check-copy (name success)
  (gui-log:note "~A: ~:[failed~;passed~]" name success)
  (unless success (push name *failures*)))

(defun check-clx-targets (sheet window)
  (dolist (offers '((:utf8_string :string) (:string :utf8_string)))
    (check-copy (format nil "Prefer UTF-8 among ~S" offers)
                (equal '(:utf8_string :string)
                       (clime:compute-requested-wire-formats (port sheet) :clipboard sheet
                                                              '(string) offers))))
  (let ((targets (clipboard-targets window)))
    (check-copy "Only lossless targets for lambda"
                (and (member :utf8_string targets)
                     (member :|text/plain;charset=utf-8| targets)
                     (not (intersection targets '(:string :|text/plain|))))))
  (check-copy "Refuse a direct STRING request for lambda"
              (null (request-property window :clipboard :string)))
  (clime:publish-selection sheet :clipboard "café" 'string)
  (check-copy "Offer STRING for Latin-1"
              (and (member :string (clipboard-targets window))
                   (equal '(99 97 102 233) (request-property window :clipboard :string))))
  (assert (null *failures*)))

(defun check-local-copies (sheet)
  (let* ((reader (find-symbol "SDL2-PASTE-TEXT" "MCCLIM-SDL2"))
         (text (copy-seq *sample*))
         (action (clime:publish-selection sheet :clipboard text 'string)))
    (fill text #\x)
    (sb-int:encapsulate reader 'no-native-text
      (lambda (function &rest arguments) (declare (ignore function arguments)) nil))
    (unwind-protect
         (check-copy "Own snapshot" (and (equal *sample* (clime:request-selection sheet :clipboard 'string))
                                         (eq :published (clime:selection-state action))))
      (sb-int:unencapsulate reader 'no-native-text)))
  (with-x-client (window)
    (offer-text window '(:primary))
    (clime:publish-selection sheet :primary "" 'string)
    (check-copy "Empty mark" (eq window (xlib:selection-owner (xlib:window-display window) :primary)))
    (let ((line (format nil "left~Cright" #\Nul)))
      (check-copy "Kill containing NUL"
                  (handler-case
                      (progn
                        (climi::edward-kill-object sheet line nil)
                        (and (equal line (climi::history-top-element climi::*kill-ring*))
                             (equal *sample* (read-from-application window :clipboard))))
                    (clime:selection-publish-error () nil))))))

(defun destroy-during-paste (sheet)
  (let ((ready (sb-thread:make-semaphore))
        (port (port sheet)))
    (setf *destroyer*
          (sb-thread:make-thread
           (lambda ()
             (with-x-client (window)
               (offer-text window '(:primary))
               (sb-thread:signal-semaphore ready)
               (let ((display (xlib:window-display window)))
                 (assert (xlib:event-case (display :timeout 4 :discard-p t)
                           (:selection-request (target) (eq target :utf8_string)))))
               (gui-log:note "Destroying the port during paste")
               (destroy-port port)
               :done))))
    (assert (sb-thread:wait-on-semaphore ready :timeout 4))
    (assert (null (timed-paste sheet :primary "Silent owner")))))

(defun check-paste (sheet value)
  (check-copy "Pasted in the other window" (equal value *sample*))
  (with-x-client (window)
    (dolist (box '(:clipboard :primary))
      (assert (equal *sample* (read-from-application window box))))
    (unless *sdl2-p* (check-clx-targets sheet window)))
  (check-owner sheet)
  (if *sdl2-p*
      (progn
        (check-local-copies sheet)
        (destroy-during-paste sheet))
      (frame-exit *application-frame*)))

(define-application-frame paste-into () ()
  (:pretty-name "Paste here")
  (:menu-bar nil)
  (:pane :text-editor :value-changed-callback #'check-paste)
  (:geometry :left 400 :top 30 :width 300 :height 150))

(let* ((source (make-application-frame 'copy-from))
       (thread (sb-thread:make-thread (lambda () (run-frame-top-level source) :done))))
  (run-frame-top-level (make-application-frame 'paste-into))
  (if *sdl2-p*
      (assert (eq :done (sb-thread:join-thread *destroyer* :timeout 6 :default nil)))
      (destroy-port (port source)))
  (assert (eq :done (sb-thread:join-thread thread :timeout 6 :default nil)))
  (assert (null *failures*))
  (gui-log:note "Clipboard checks passed"))
