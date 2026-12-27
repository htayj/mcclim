(in-package "CLIM-USER")

(defvar *replies* 0)
(defvar *failures* 0)
(defvar *main* (clim-sys:current-process))

(let ((read-reply (and (find-package "XLIB") (find-symbol "READ-REPLY" "XLIB"))))
  (when read-reply
    (sb-int:encapsulate read-reply 'count-replies
                        (lambda (function &rest arguments)
                          (when (eq (clim-sys:current-process) *main*)
                            (incf *replies*))
                          (apply function arguments)))))

(defmacro define-lines-frame (name pane)
  `(define-application-frame ,name () ()
     (:menu-bar nil)
     (:panes (pane ,pane))
     (:layouts (default pane))
     (:geometry :left 0 :top 0 :width 500 :height 300)))

(define-lines-frame application-lines :application)
(define-lines-frame interactor-lines :interactor)

(define-command (com-write-lines :command-table global-command-table) ()
  (flet ((write-lines ()
           (dotimes (i 100)
             (format t "~D~%" i))))
    ;; The first lines ask the server for the glyphs.
    (write-lines)
    (let ((before *replies*))
      (write-lines)
      (let ((waited (- *replies* before)))
        (gui-log:note "~A WAITED ~D TIMES FOR 100 LINES" (type-of *application-frame*) waited)
        (unless (zerop waited)
          (incf *failures*)))))
  (frame-exit *application-frame*))

(dolist (name '(application-lines interactor-lines))
  (let* ((frame (make-application-frame name :frame-manager (find-frame-manager)))
         (sheet (frame-top-level-sheet frame)))
    (schedule-event sheet
                    (make-instance 'climi::execute-command-event
                                   :sheet sheet :frame frame :command '(com-write-lines))
                    1)
    (run-frame-top-level frame)))

(gui-log:note "LINES WRITTEN")
(gui-log:leave :code (if (zerop *failures*) 0 1))
