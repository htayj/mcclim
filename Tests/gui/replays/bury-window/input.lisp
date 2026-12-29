(in-package "GUI-DRIVER")

(defun window-under-pointer ()
  (let ((answer (first (xd "getmouselocation"))))
    (princ-to-string (parse-integer answer :start (+ (search "window:" answer) 7)
                                           :junk-allowed t))))

(defun host-on-top-p ()
  "A window manager has a frame of its own under the pointer, but lists the windows."
  (let ((window (if (window-manager)
                    (first (last (root-windows "_NET_CLIENT_LIST_STACKING")))
                    (window-under-pointer))))
    (format t "~&ON TOP ~A, HOST ~A~%" window *win*)
    (equal window *win*)))

(defun expect-on-top (host-p)
  (unless (wait-until (lambda () (eq host-p (host-on-top-p))) :timeout 5)
    (error "The ~:[guest~;host~] is not on top" host-p)))

(defun exercise ()
  (settle)
  (enter "Open")
  (wait-for-log "OPENED")
  (xd "mousemove" 150 100)
  ;; I3 leaves the order of the windows as it is, for floating windows too. Only a window that gets
  ;; the keyboard comes to the front.
  (if (equal "i3" (window-manager))
      (format t "~&NOT RUN: i3 ignores a request to lower a window.~%")
      (loop for (command host-p) in '(("Guest" t) ("Host" nil) ("Guest" t))
            do (xd "windowfocus" *win*)
               (enter command)
               (expect-on-top host-p)))
  (xd "windowfocus" *win*)
  (enter "Leave")
  (wait-for-log "STOPPED"))
