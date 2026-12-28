(in-package "GUI-DRIVER")

(defun focus-gadget (name)
  (let ((*win* (find name (visible-windows) :test #'equal
                      :key (lambda (id) (first (xd "getwindowname" id))))))
    (assert *win* () "No window named ~A" name)
    (xd "windowraise" *win* "windowfocus" *win*)
    (click 12 10)))

(defun exercise ()
  (assert (wait-until (lambda () (= 2 (length (visible-windows))))))
  (settle)
  (focus-gadget "Copy here")
  (key "ctrl+a" "ctrl+space" "ctrl+e" "ctrl+c")
  (wait-for-log "Copied the field")
  (focus-gadget "Paste here")
  (key "ctrl+y")
  (wait-for-log "Clipboard checks passed"))
