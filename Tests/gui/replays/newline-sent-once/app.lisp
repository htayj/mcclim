(in-package "CLIM-USER")

(defvar *sent* 0)

(defun count-sendings (function name changed-p)
  (sb-int:encapsulate function 'count-sendings
                      (lambda (function &rest arguments)
                        (when (funcall changed-p (first arguments))
                          (incf *sent*))
                        (apply function arguments)))
  (gui-log:note "COUNTING ~A" name))

(defun symbol-of (package name)
  (find-symbol name package))

(defun server-kind ()
  (first (alexandria:ensure-list climi::*default-server-path*)))

(if (eq (server-kind) :sdl2)
    (count-sendings (symbol-of "MCCLIM-SDL2" "UPDATE-SURFACE") "SURFACES" (constantly t))
    (dolist (function '(xlib:display-force-output xlib:display-finish-output))
      (count-sendings function "REQUESTS"
                      (let ((writer (clim-sys:current-process)))
                        ;; CLX sends too, whenever its process that reads events has none left.
                        (lambda (display)
                          (and (eq (clim-sys:current-process) writer)
                               (plusp (xlib::buffer-boffset display))))))))

(defun unsent-p (sheet)
  (if (eq (server-kind) :sdl2)
      (funcall (symbol-of "MCCLIM-RENDER" "IMAGE-CHANGED-P") (sheet-mirror sheet))
      (plusp (xlib::buffer-boffset (clim-clx::clx-port-display (port sheet))))))

(defvar *stops* 0)

(defun stop (control &rest arguments)
  "Wait for the driver without reading events, which would send the output."
  (let ((file (format nil "~A/go-~D.txt" (uiop:getenv "GUI_OUTPUT") (incf *stops*))))
    (gui-log:note "~?" control arguments)
    (loop repeat 6000 until (probe-file file) do (sleep 1/100))))

(define-application-frame newlines () ()
  (:menu-bar nil)
  (:panes (out :application :scroll-bars :vertical))
  (:layouts (default out))
  (:geometry :left 0 :top 0 :width 400 :height 160)
  (:top-level (write-lines)))

(defun write-lines (frame)
  (let ((out (find-pane-named frame 'out))
        (sent 0))
    (dotimes (line 14)
      (setf *sent* 0)
      (format out "line ~D~%" line)
      (stop "WRITTEN ~D" line)
      (incf sent *sent*)
      (dispatch-repaint (frame-top-level-sheet frame) +everywhere+)
      (finish-output out)
      (stop "REPAINTED ~D" line))
    (gui-log:note "14 LINES: ~D SENDINGS" sent)
    (assert (<= 14 sent 16))
    (sb-int:encapsulate 'climi::seos-update-scroll 'fail
                        (lambda (function stream)
                          (funcall function stream)
                          (error "Planned")))
    (assert (nth-value 1 (ignore-errors (format out "left early~%"))))
    (sb-int:unencapsulate 'climi::seos-update-scroll 'fail)
    (loop repeat 500 while (unsent-p (frame-top-level-sheet frame)) do (sleep 1/100))
    (assert (not (unsent-p (frame-top-level-sheet frame))))
    (gui-log:note "NOTHING UNSENT")))

(run-frame-top-level (make-application-frame 'newlines))
