(in-package "CLIM-USER")
(load (merge-pathnames "../external-clipboard/client.lisp" *load-truename*))

(defparameter *sdl2-p* (equal "sdl2" (uiop:getenv "GUI_BACKEND")))
(defvar *failures* '())

(define-application-frame many-pastes () ()
  (:menu-bar nil)
  (:panes (one :application :scroll-bars nil) (other :application :scroll-bars nil))
  (:layouts (default (vertically () one other)))
  (:geometry :left 20 :top 30 :width 300 :height 200))

(defun wrong-pastes (sheet box format expected count)
  (loop for i below count
        for start = (get-internal-real-time)
        for value = (clime:request-selection sheet box format :timeout 4)
        for end = (get-internal-real-time)
        unless (equal expected value)
          count t
          and do (gui-log:note "WRONG ~A ~D: ~S from ~,3F to ~,3F s" box i value
                               (/ start internal-time-units-per-second)
                               (/ end internal-time-units-per-second))))

(defun check (name wrong)
  (gui-log:note "~A: ~D wrong" name wrong)
  (unless (eql wrong 0) (push name *failures*)))

(defun check-pastes (sheet name box expected &key (format 'string))
  (check name (wrong-pastes sheet box format expected 20)))

(defun check-two-processes (name count one clipboard other primary)
  (let ((process (sb-thread:make-thread
                  (lambda () (wrong-pastes other :primary 'string primary count)))))
    (check (format nil "~A, clipboard" name) (wrong-pastes one :clipboard 'string clipboard count))
    (check (format nil "~A, primary" name)
           (sb-thread:join-thread process :timeout 60 :default :hangs))))

(defun call-with-slow-requests (function)
  "Keep each request for a moment where it is known and not complete yet."
  (sb-int:encapsulate 'climi::port-add-selection-action 'many-pastes
                      (lambda (add &rest arguments)
                        (multiple-value-prog1 (apply add arguments)
                          (sleep 1/100))))
  (unwind-protect (funcall function)
    (sb-int:unencapsulate 'climi::port-add-selection-action 'many-pastes)))

(defun check-replaced-text (sheet box)
  (let ((object (list 17)))
    (clime:publish-selection sheet box "replaced" 'string)
    (clime:publish-selection sheet box object '(cons))
    (check-pastes sheet (format nil "~A, own object" box) box object :format 'cons)
    (check-pastes sheet (format nil "~A, replaced text" box) box nil)
    (clime:release-selection sheet box (clime:publish-selection sheet box "released" 'string))
    (clime:publish-selection sheet box (list 18) '(cons))
    (check-pastes sheet (format nil "~A, released and replaced text" box) box nil)
    (when *sdl2-p*
      (with-x-client (window)
        (check (format nil "~A, for other programs" box)
               (if (xlib:selection-owner (xlib:window-display window) box) 1 0))
        (offer-text window (list box))
        (clime:publish-selection sheet box (list 19) '(cons))
        (check (format nil "~A, of another program" box)
               (if (eq window (xlib:selection-owner (xlib:window-display window) box)) 0 1))))))

(defun check-all (one other)
  (check-pastes one "Nobody" :clipboard nil)
  (clime:publish-selection one :clipboard "own text" 'string)
  (check-pastes one "Own pane" :clipboard "own text")
  (check-pastes other "Another pane" :clipboard "own text")
  (dolist (box '(:clipboard :primary))
    (check-replaced-text one box))
  (clime:publish-selection one :clipboard "clipboard" 'string)
  (clime:publish-selection other :primary "primary" 'string)
  (check-two-processes "Two processes, own text" 100 other "clipboard" one "primary")
  (call-with-owner
   "foreign clipboard" "foreign primary"
   (lambda ()
     (sleep 1/2)
     (check-pastes one "Another program" :clipboard "foreign clipboard")
     (check-two-processes "Two processes, another program" 100
                          one "foreign clipboard" other "foreign primary")
     (call-with-slow-requests
      (lambda ()
        (check-two-processes "Two slow processes" 20
                             one "foreign clipboard" other "foreign primary")))))
  (sleep 1/2)
  (check-pastes one "The other program is gone" :clipboard nil))

(define-many-pastes-command (com-check) ()
  (check-all (find-pane-named *application-frame* 'one)
             (find-pane-named *application-frame* 'other))
  (frame-exit *application-frame*))

(defmethod read-frame-command ((frame many-pastes) &key stream)
  (declare (ignore stream))
  '(com-check))

(let ((process (clim-sys:make-process
                (lambda () (run-frame-top-level (make-application-frame 'many-pastes))))))
  (when (eq :hangs (sb-thread:join-thread process :timeout 120 :default :hangs))
    (push "The frame has not ended" *failures*)))
(gui-log:note "FAILED ~S" *failures*)
(gui-log:leave :code (if *failures* 1 0))
